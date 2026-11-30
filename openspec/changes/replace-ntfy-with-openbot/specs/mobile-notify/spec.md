## ADDED Requirements

### Requirement: OpenBot relay config
The push helper SHALL read `~/.config/tmux-opsx/openbot.env` (mode 600) for `OPENBOT_AGENT` (default `opsx`) and the optional `OPENBOT_AUTOMATION_DIR` (default `~/.config/OpenBot/automation`). It SHALL authenticate only with `-H @<automation>/headers`. The OpenBot token SHALL never appear in a process argument, a window prompt, the repository, or stdout.

#### Scenario: Token stays out of argv
- **WHEN** a push is sent with a fake `curl` that logs its arguments
- **THEN** the log has `-H @<automation>/headers` and does not contain the token

#### Scenario: Info hides the token
- **WHEN** `opsx notify info` runs
- **THEN** it prints the relay agent name and the automation directory, and does not print the token

### Requirement: OpenBot install is opt-in
`install.sh` SHALL install, upgrade or sign in OpenBot only when `--with-openbot` is given; `--upgrade-openbot` implies it. Without the flag it SHALL call nothing through `sudo` for OpenBot, and SHALL print one line saying that phone notifications need `--with-openbot` or an existing OpenBot. `--with-openbot` together with `--skip-notify` SHALL exit 2 before changing anything.

#### Scenario: Not installed without the flag
- **WHEN** `install.sh` runs as root in a scratch HOME with `OPSX_OPENBOT_INSTALLER` set to a fake script that logs its arguments, without `--with-openbot`
- **THEN** the fake script did not run, nothing was run through `sudo`, and the output says phone notifications need `--with-openbot`

#### Scenario: Flag conflicts with skip-notify
- **WHEN** `install.sh --with-openbot --skip-notify` runs
- **THEN** it exits 2 before changing anything

### Requirement: OpenBot server installed by install.sh
With `--with-openbot`, on Linux with systemd, `install.sh` SHALL install the OpenBot server when `openbot` is not on `PATH`, or reinstall it when `--upgrade-openbot` is given. It SHALL run OpenBot's `install-server.sh` from the pinned commit after checking its pinned sha256. It SHALL run it with `--user <invoking user>` through the privileged-step helper, and never pipe a download into a shell.

#### Scenario: Installed with the pinned script
- **WHEN** `install.sh --with-openbot` runs as root in a scratch HOME with `OPSX_OPENBOT_INSTALLER` set to a fake script that logs its arguments, and no `openbot` on `PATH`
- **THEN** the fake script ran once with `--user` and the invoking user's name

#### Scenario: Checksum mismatch
- **WHEN** `OPSX_OPENBOT_INSTALLER_SHA256` does not match the fake script
- **THEN** the script is not run, an error naming the mismatch is printed, and the rest of the install finishes with exit 0

#### Scenario: Already installed
- **WHEN** a fake `openbot` is on `PATH` and `install.sh --with-openbot` runs without `--upgrade-openbot`
- **THEN** the installer script is not run

#### Scenario: No privilege
- **WHEN** `install.sh --with-openbot` runs as a normal user with `OPSX_EXPOSE_NO_SUDO=1`
- **THEN** it does not run the installer and prints a `sudo bash` command for the downloaded script with `--user`

### Requirement: OpenBot login and app steps
With `--with-openbot`, when OpenBot is installed but not signed in, `install.sh` SHALL run `openbot login` through the privileged-step helper if a terminal is open, and print the command otherwise. It SHALL then print the app-only steps (provider, relay agent, Local scripts, Requests an hour, phone) and report whether the relay agent is reachable. A failure in any OpenBot step SHALL NOT fail the install.

#### Scenario: Relay agent not yet created
- **WHEN** `install.sh --with-openbot` finishes with OpenBot installed and no automation directory
- **THEN** it exits 0, prints the app steps, and says the relay agent is not reachable

#### Scenario: macOS
- **WHEN** `install.sh --with-openbot` runs with `uname` reporting Darwin
- **THEN** no installer script is run and the output names the OpenBot desktop app download

### Requirement: ntfy removed from earlier installs
On every run that installs notifications, and on `--uninstall`, `install.sh` SHALL remove `ntfy-server.yml`, `tmux-opsx-ntfy.service`, the `opsx-ntfy` route in `caddy.json` and the `NTFY_*` keys of `notify.env`. It SHALL print the `sudo` command to disable the `tmux-opsx-ntfy` unit when that unit file existed. It SHALL keep the ntfy state directory and print its removal command.

#### Scenario: Upgrade from ntfy
- **WHEN** `install.sh` runs in a scratch HOME that has an `opsx-ntfy` route, `ntfy-server.yml`, `tmux-opsx-ntfy.service` and `notify.env`
- **THEN** none of them remain, the other `caddy.json` routes are unchanged, and the output contains `systemctl disable --now tmux-opsx-ntfy`

#### Scenario: No ntfy installed
- **WHEN** `install.sh --expose-domain dev.example.com` runs in a fresh scratch HOME
- **THEN** there is no ntfy binary, no `opsx-ntfy` route and no `tmux-opsx-ntfy` unit

### Requirement: Uninstall keeps OpenBot
`install.sh --uninstall` SHALL NOT remove OpenBot, because it also holds the user's other agents. It SHALL print how to remove it.

#### Scenario: Uninstall keeps OpenBot
- **WHEN** `install.sh --uninstall` runs with a fake `openbot` on `PATH`
- **THEN** the fake `openbot` is not called with an uninstall command, and the output says how to remove OpenBot

### Requirement: Each push is one relay message
A decision or finished push SHALL be exactly one `POST /v1/agents/<id>/messages` to the relay agent, with `clientMessageId` `opsx-<nonce>` and the event placed between fixed data markers after a fixed instruction. A `429` answer SHALL drop the push, log it once, and SHALL NOT retry.

#### Scenario: Message shape
- **WHEN** `opsx-window.sh mark fix-x done` sends its push against a fake OpenBot API
- **THEN** exactly one messages request is made, its text contains `--- opsx event ---` and `fix-x`, and its `clientMessageId` starts with `opsx-`

#### Scenario: Rate limited
- **WHEN** the fake API answers `429`
- **THEN** the helper exits 0 and makes no second messages request

### Requirement: Undelivered pushes are visible
`opsx notify status` SHALL list each relay question still waiting for the user. It SHALL also list each push whose delivery is still `queued` or `starting` more than 10 minutes after it was sent.

#### Scenario: Provider at its limit
- **WHEN** a delivery stays `queued` in the fake API for 11 minutes
- **THEN** `opsx notify status` lists that window's push as not started

## MODIFIED Requirements

### Requirement: Send a push without breaking the caller
The push helper SHALL send each push to the relay agent through the local scripts API (see Each push is one relay message), with a timeout of at most 5 seconds. The event text SHALL be plain text, converted from Markdown as described in Push body is plain text for the phone, at most 500 characters.

#### Scenario: Long body is capped
- **WHEN** the body is 2000 characters
- **THEN** the event text between the data markers in the fake API request is at most 500 characters

### Requirement: Push failures never break the caller
The push helper SHALL exit 0 in any of these cases:
- `openbot.env` is missing;
- the automation directory or its files cannot be read;
- the relay agent is not listed;
- the local API cannot be reached or rejects the message.

`opsx notify test` SHALL send a test message, wait up to 2 minutes for its delivery to complete, and report any failure with a non-zero exit.

#### Scenario: Not configured
- **WHEN** no automation directory exists and `opsx-notify.sh finished "t" "b"` runs
- **THEN** it exits 0 and the fake `curl` is not called

#### Scenario: Server down
- **WHEN** the fake `curl` fails with exit 7
- **THEN** `opsx-notify.sh finished "t" "b"` exits 0

#### Scenario: Test reports failure
- **WHEN** the fake `curl` fails and `opsx notify test` runs
- **THEN** it exits non-zero and says the push failed

### Requirement: Reply listener unit
On Linux, when `--with-openbot` is given or OpenBot is already present (`openbot` on `PATH` or the automation directory exists), `install.sh` SHALL install and enable a systemd user unit `tmux-opsx-notify-listen` that runs `opsx-notify.sh listen` as the user and restarts it on failure, without needing `--expose-domain`. `--skip-notify` and `--uninstall` SHALL stop and remove it. On macOS it SHALL print the command to run the listener instead.

#### Scenario: Unit installed
- **WHEN** `install.sh` runs in a scratch HOME with a fake `systemctl` and a fake `openbot` on `PATH`
- **THEN** `~/.config/systemd/user/tmux-opsx-notify-listen.service` exists, its `ExecStart` runs the installed `opsx-notify.sh listen`, and the fake `systemctl` was called with `--user enable --now tmux-opsx-notify-listen`

#### Scenario: Unit removed
- **WHEN** `install.sh --uninstall` runs after that install
- **THEN** the unit file is gone and the fake `systemctl` was called with `--user disable --now tmux-opsx-notify-listen`

## REMOVED Requirements

### Requirement: Self-hosted ntfy installed by install.sh
**Reason**: ntfy is replaced by the OpenBot app.
**Migration**: See ntfy removed from earlier installs, and OpenBot server installed by install.sh.

### Requirement: ntfy credentials
**Reason**: No ntfy users, topics or tokens exist any more. OpenBot's local token is created by OpenBot itself.
**Migration**: Revoke or remove the old ntfy state by hand with the command `install.sh` prints.

### Requirement: Notification config
**Reason**: `notify.env` and its `NTFY_*` keys are replaced.
**Migration**: See OpenBot relay config.
