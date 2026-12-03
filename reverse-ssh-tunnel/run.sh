#!/usr/bin/with-contenv bashio

username=$(bashio::config 'username')
host=$(bashio::config 'server.host')
port=$(bashio::config 'server.port')

new_key=false
if bashio::config.true 'generate_key'; then
  key_file=/data/tunnel_key
  key_origin=generated
  # The key pair lives in /data, so it survives restarts and updates.
  # This is the only place a key is ever created or deleted.
  if [ ! -f "$key_file" ] || bashio::config.true 'regenerate_key'; then
    rm -f "$key_file" "$key_file.pub"
    ssh-keygen -q -t ed25519 -N '' -f "$key_file" -C ha-tunnel
    new_key=true
  fi
else
  key_file=/private.key
  key_origin=pasted
  private_key=$(bashio::config 'private_key')
  if ! bashio::config.has_value 'private_key'; then
    bashio::log.error "No private key: paste one, or enable Generate key"
    exit 1
  fi
  printf "%b\n" "$private_key" > "$key_file"
  chmod 600 "$key_file"
  if bashio::config.true 'regenerate_key'; then
    bashio::log.warning "Regenerate key applies only when Generate key is enabled"
  fi
fi

if ! public_key=$(ssh-keygen -y -P '' -f "$key_file"); then
  bashio::log.error "The private key could not be read; encrypted keys are not supported"
  exit 1
fi
fingerprint=$(ssh-keygen -lf "$key_file")
if [ "$new_key" = true ]; then
  bashio::log.info "New tunnel key generated: $fingerprint — install it on the server with the Setup script"
fi

bashio::log.info "Tunnel starting: $username@$host, remote port $port -> homeassistant.local:8123, key $fingerprint, $key_origin"

# Setup script for the server, run through sudo so it can be pasted into a normal
# user shell: create the user (no shell, no password) and install the key so it
# can only open the tunnel port. Single-quoted for the user's shell, so nothing in
# it may contain a single quote: KEY is just the key type and base64 body (no
# comment), and inside the inner printf's double quotes \" is a literal quote
# while \n stays backslash-n for printf to interpret.
read -r key_type key_data _ <<< "$public_key"
bootstrap_command=$(printf "sudo sh -c 'KEY=\"%s %s\"; %s && %s && %s | %s'" "$key_type" "$key_data" \
  "(id $username >/dev/null 2>&1 || useradd --system --create-home --shell /usr/sbin/nologin -p \"*\" $username)" \
  "install -d -m 700 -o $username -g $username /home/$username/.ssh" \
  "printf \"restrict,port-forwarding,permitlisten=\\\"$port\\\" %s\\n\" \"\$KEY\"" \
  "install -m 600 -o $username -g $username /dev/stdin /home/$username/.ssh/authorized_keys")

# Write public key and setup script back into this add-on's own options.
# The POST replaces the whole options dict, so GET → merge → POST keeps the
# user's settings intact. Fails without a Supervisor; the caller only warns.
# The body goes to curl on stdin: it round-trips a pasted private key, which
# must not sit in a process argv. curl's output stays out of the log except
# as the reason in that warning.
publish_options() {
  local auth="Authorization: Bearer ${SUPERVISOR_TOKEN:-}" current
  publish_error=$(curl -fsS -H "$auth" http://supervisor/addons/self/options/config 2>&1) || return 1
  current=$publish_error
  publish_error=$(printf '%s' "$current" | jq -c \
    --arg public_key "$public_key" \
    --arg bootstrap_command "$bootstrap_command" \
    '{options: (.data + {public_key: $public_key, bootstrap_command: $bootstrap_command, regenerate_key: false})}' 2>&1 |
    curl -fsS -X POST -H "$auth" -H "Content-Type: application/json" --data-binary @- \
      http://supervisor/addons/self/options 2>&1) || return 1
}

if publish_options; then
  bashio::log.info "Public key and setup script written to the add-on options"
else
  bashio::log.warning "Could not write the public key and setup script to the add-on options (continuing): $publish_error"
fi

if bashio::config.true 'strict_trust'; then
  host_key_opts=(-o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/data/known_hosts)
else
  host_key_opts=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR)
fi

# autossh logs to syslog (which the container lacks) unless AUTOSSH_LOGFILE is
# set; /dev/stdout is safe on the Docker pipe. -M 0: no monitor port; ssh's own
# keepalives detect a dead connection (the restricted key could not open the
# monitor's port anyway). It runs in the background with its output still teed
# to /tmp/tunnel.log and to stdout; the process substitution keeps $! equal to
# autossh's pid, so wait returns autossh's own status.
: > /tmp/tunnel.log
status=0
AUTOSSH_LOGFILE=/dev/stdout autossh -M 0 -o ServerAliveInterval=30 -o ServerAliveCountMax=3 "${host_key_opts[@]}" \
  -o PubkeyAuthentication=yes \
  -o PasswordAuthentication=no \
  -o ExitOnForwardFailure=yes \
  -o ConnectTimeout=10 \
  -i $key_file \
  -R $port:homeassistant.local:8123 \
  -N \
  $username@$host > >(tee /tmp/tunnel.log) 2>&1 &
pid=$!

# Positive confirmation that the tunnel is up. The remote listener lives on
# the server's loopback, so it cannot be probed from here; but with
# ExitOnForwardFailure=yes ssh exits unless the server granted the forward, and
# autossh exits if an attempt dies within AUTOSSH_GATETIME (30 s by default).
# So "autossh still alive 35 s after it last started ssh, and no newer start"
# means authenticated and forward granted. ConnectTimeout=10 above bounds an
# attempt that is still in progress at the check. The pattern is anchored on
# "starting ssh (count" so autossh's "restarting ssh" line is not counted as a start.
up_wait=35
poll=5
connections=0
while kill -0 "$pid" 2>/dev/null; do
  current=$(grep -c 'starting ssh (count' /tmp/tunnel.log || true)
  if [ "$current" -gt "$connections" ]; then
    connections=$current
    sleep "$up_wait"
    kill -0 "$pid" 2>/dev/null || break
    if [ "$(grep -c 'starting ssh (count' /tmp/tunnel.log || true)" -eq "$connections" ]; then
      bashio::log.info "Tunnel up: $username@$host is listening on remote port $port (connection $connections)"
    fi
  else
    sleep "$poll"
  fi
done
# wait's non-zero status must not trip the loader's errexit: it is the diagnosis input.
wait "$pid" || status=$?

if [ "$status" != 0 ]; then
  bashio::log.error "Tunnel process exited with status $status ($username@$host, remote port $port)."
  if grep -q 'Permission denied' /tmp/tunnel.log; then
    bashio::log.error "The server does not accept this key ($username, key $fingerprint, $key_origin). Fix: run the current Setup script on the server (add-on Configuration tab; it uses sudo), or check User name."
  elif grep -q 'Host key verification failed' /tmp/tunnel.log; then
    bashio::log.error "The server's host key differs from the saved one (Strict trust is on). If the server was rebuilt, forget the saved key and restart: ssh-keygen -R $host -f /data/known_hosts (with the SSH add-on: /mnt/data/supervisor/addons/data/reverse-ssh-tunnel/known_hosts)."
  elif grep -Eq "remote port forwarding failed for listen port $port([^0-9]|\$)" /tmp/tunnel.log; then
    bashio::log.error "Port $port is already in use on the server. Fix: free it or change Port, then restart."
  elif grep -q 'Connection refused' /tmp/tunnel.log || grep -q 'Connection timed out' /tmp/tunnel.log ||
    grep -q 'Could not resolve hostname' /tmp/tunnel.log || grep -q 'No route to host' /tmp/tunnel.log; then
    bashio::log.error "Could not reach $host on port 22. Fix: check Hostname, the server and your network, then restart."
  else
    bashio::log.error "Last output:"$'\n'"$(tail -n 10 /tmp/tunnel.log)"
  fi
  bashio::log.error "The add-on is stopping. Turn on its Watchdog toggle (app page) to have Home Assistant restart it automatically."
fi

exit "$status"