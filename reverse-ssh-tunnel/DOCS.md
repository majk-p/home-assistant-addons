# Home Assistant Add-on: Reverse SSH tunnel

## Installation

Follow these steps to get the add-on installed on your system:

1. This add-on is only visible to "Advanced Mode" users. To enable advanced mode, go to **Profile** -> and turn on **Advanced Mode**.
2. Navigate in your Home Assistant frontend to **Supervisor** -> **Add-on Store**.
3. Find the "Reverse SSH Tunnel" add-on and click it.
4. Click on the "INSTALL" button.

## How to use

This addon has one purpose - initialize reverse ssh tunnel connection to remote server to externalize it using reverse proxy.  

### SSH Server Connection

Reverse tunel details

## Configuration

Add-on configuration:

```yaml
options:
  username: "tuneluser"
  generate_key: true
  regenerate_key: false
  server:
    host: "myserver.com"
    port: 9090
```

- **User name** (`username`): the SSH user on the server. The Setup script creates it if it is missing, and it replaces that user's `authorized_keys` with exactly one key. Use a dedicated tunnel user, never an account you log in with or whose keys another tool manages; in that case append the **Public key** yourself instead.
- **Private key** (`private_key`, optional): your own private key in OpenSSH format, not encrypted, used when **Generate key** is off. Until you fill it in, the field is hidden behind the "Show unused optional configuration options" link.
- **Generate key** (`generate_key`): the add-on creates and keeps its own key pair in its data folder; **Private key** is ignored. Recommended.
- **Hostname** (`server.host`): the server the tunnel goes through.
- **Port** (`server.port`): the port the tunnel opens on the server, 9090 by default. SSH itself always uses port 22.
- **Public key** and **Setup script**: managed by the add-on in both modes; do not edit them.
- **Regenerate key** (`regenerate_key`): only with **Generate key**; see "Rotating the key" below.
- **Strict trust** (`strict_trust`, default off): on, the server's host key is saved in the add-on data folder at first contact and a changed key is refused; after a server rebuild, forget the saved key (see Troubleshooting). Off, any server key is accepted.

Options set with `!secret` are written back resolved: the add-on rewrites its own options on every start.

## Setting up the tunnel

The add-on can generate its own SSH key (recommended), or use one you paste.

1. Fill in **User name**, **Hostname** and **Port**. Tick **Generate key** (recommended) or paste a **Private key**. Start the add-on.
2. It fills two managed fields: **Public key** (reference only) and **Setup script** (a ready-to-run command).
3. Copy the **Setup script** and run it on the server (it uses sudo). It is safe to repeat: it creates the user if it is missing and installs the key with the smallest rights (no shell, no password login, and the key can only open the one tunnel port). It replaces that user's `authorized_keys` with exactly one key, so use a dedicated tunnel user, never an account you log in with or whose keys another tool manages; in that case append the **Public key** yourself instead.
4. If the server does not accept the key yet, the add-on prints the reason and the fix in its log and stops. After fixing, start it again, or turn on its **Watchdog** toggle for automatic restarts (Home Assistant restarts it up to 5 times with growing delay). When you see `Tunnel up: …` in its log, about 40 seconds after the start, the tunnel is working; confirm that the public URL loads, or run `ss -ltn | grep <port>` on the server.

### Bring your own key

Leave **Generate key** off and paste your key into **Private key** (OpenSSH format, not encrypted; the field is behind the "Show unused optional configuration options" link). The add-on derives the public key from it and still fills **Public key** and **Setup script**, so the setup steps are the same. To rotate, paste a new key, save, restart the add-on, then install its public key on the server with the new **Setup script**.

### Migrating from 1.x

Nothing breaks: the key you pasted in 1.x keeps working unchanged. To switch to the generated key, tick **Generate key**, save, restart the add-on. The tunnel is down until the new **Setup script** is run on the server (the "Rotating the key" steps apply). Afterwards clear the **Private key** field if you like.

## Rotating the key

This applies to the generated key, which lives in the add-on data folder. A pasted key lives in the add-on settings; see "Bring your own key" to replace it. Do this if the key may have leaked, or occasionally for hygiene. The tunnel is offline for about a minute between steps 2 and 4.

1. Tick **Regenerate key** and save.
2. Restart the add-on when Home Assistant offers it. It creates a new key pair, updates **Public key** and **Setup script**, and the checkbox unticks itself.
3. Until step 4 the add-on stops with `The server does not accept this key` in its log. This is expected: the add-on already uses the new key, the server still has the old one.
4. Copy the updated **Setup script** and run it on the server (it uses sudo). It replaces the old key.
5. Start the add-on again, or let **Watchdog** do it; the tunnel reconnects.

## Updates, reinstalls, backups

The generated key and the saved host key (**Strict trust**) live in the add-on data folder; a pasted key lives in the add-on settings. Both are kept with the add-on.

- An add-on update keeps the key and the settings.
- Uninstall and reinstall wipes both the key and the settings: re-enter the settings, then either tick **Generate key** (a fresh key is created on first start; continue with "Rotating the key" from step 3) or paste the **Private key** again.
- A full Home Assistant backup restored anywhere brings the key and the settings back, and the tunnel reconnects without touching the server.

## Troubleshooting

Log lines carry local time with UTC offset, and the s6 start/stop chatter is silenced, so what remains is the add-on's own output and the ssh messages.

- `No private key: paste one, or enable Generate key` in the log: **Generate key** is off and no **Private key** is set. Paste one or tick **Generate key**.
- No `Tunnel up` line about 40 seconds after the start: the add-on prints the reason and stops; see the entry for that message below.
- `The server does not accept this key`: the server does not have the current key, or **User name** is wrong. Run the current **Setup script** again.
- `The server's host key differs from the saved one`: **Strict trust** is on and the server's key changed. If the server was rebuilt, forget the saved key and restart: `ssh-keygen -R <Hostname> -f /data/known_hosts` (with the SSH add-on: `/mnt/data/supervisor/addons/data/reverse-ssh-tunnel/known_hosts`).
- `Port … is already in use on the server`: free it or change **Port**, then restart.
- `Could not reach … on port 22`: check **Hostname**, the server and your network, then restart.
- The add-on stops after a failed first connection attempt, so one broken attempt cannot loop forever; a tunnel that was up for 30 seconds is reconnected by itself after a network drop. Turn on the add-on's **Watchdog** toggle (app page) to have Home Assistant restart it automatically after a stop (up to 5 times with growing delay).
- The public URL gives "connection refused" while the log says the tunnel is up: the reverse proxy and the add-on use different ports. Make them match.

## Externalization using reverse tunnel

TODO


## Support

TODO