# Changelog

## 2.0.2

- The log now confirms when the tunnel is up (`Tunnel up: …`), on first connection and after every reconnect.

## 2.0.1

- The Setup script now runs through `sudo sh -c`, so it can be pasted into a normal user shell, and the key is isolated in a `KEY` variable at the start; previously it required a root shell.

## 2.0.0

- `private_key` is now optional.
- New `generate_key` mode: the add-on creates and keeps its own key pair.
- New managed fields `public_key` and `bootstrap_command`, filled in by the add-on on every start.
- New `regenerate_key` toggle (only with `generate_key`).
- New `strict_trust` option (default off, behaviour unchanged): the server's host key is saved at first contact and a changed key is refused.
- Log lines carry ISO 8601 timestamps, and the s6 start/stop messages are silenced.
- The autossh and ssh messages now appear in the add-on log.
- The add-on stops with a diagnosis in its log when the tunnel exits instead of idling (turn on Watchdog for automatic restarts).
- A busy remote port is now reported instead of silently ignored.
- autossh no longer uses its monitor port (ssh keepalives detect a dead connection instead), so the server no longer needs loopback ports 2000 and 2001 free.
- Nothing to do for existing installs.
- Images are built for aarch64 and amd64 only: Home Assistant dropped the 32-bit architectures (i386, armhf, armv7) with 2025.12, and the current build tooling no longer builds them.

## 1.0.0

Initial release
