# mobile-notify Specification

## Purpose
TBD - created by archiving change add-mobile-notify. Update Purpose after archive.

## Requirements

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

### Requirement: Pushes only from opsx windows
A push SHALL be sent only for a pane in a window tagged `@opsx_change` or `@opsx_task`, or a pane tagged `@fork_dir`. Hooks running in any other pane, or outside tmux, SHALL send nothing and exit 0. When `$TMUX_PANE` is stripped from the environment, the pane SHALL be recovered the same way `opsx-window.sh` recovers it.

#### Scenario: Plain window stays quiet
- **WHEN** the Claude Code `Stop` hook runs in a pane of an untagged window
- **THEN** the fake `curl` is not called and the hook exits 0

#### Scenario: Fork pane sends
- **WHEN** a Claude Code question prompt fires in a pane tagged `@fork_dir`
- **THEN** one push of kind `decision` is sent

### Requirement: Push when a decision is needed
A `decision` push naming the window SHALL be sent when `opsx-window.sh mark <w> ask` runs, when `pr.sh note <pr> "<question>"` records a question (with the question as its body), and when Claude Code shows a question or a permission prompt in an opsx pane. The Claude Code idle prompt SHALL NOT send a push.

#### Scenario: Mark ask
- **WHEN** `opsx-window.sh mark pr-42 ask` runs on a private tmux server
- **THEN** the fake `curl` receives one message whose title contains `pr-42`

#### Scenario: PR question
- **WHEN** `pr.sh note 42 "keep theirs or ours in api.ts?"` runs
- **THEN** the pushed body contains `keep theirs or ours in api.ts?`

#### Scenario: Idle prompt is ignored
- **WHEN** the Claude Code `Notification` hook fires with type `idle_prompt` in an opsx pane
- **THEN** no push is sent

### Requirement: One decision push per question
When a push carrying the question text is sent for a window up to 30 seconds before `mark ask`, or up to 5 seconds after it, only the push with the text SHALL be sent.

#### Scenario: Mark ask and note collapse
- **WHEN** `opsx-window.sh mark pr-42 ask` runs and `pr.sh note 42 "rebase onto main or develop?"` runs two seconds later
- **THEN** the fake `curl` receives exactly one message, and its body contains `rebase onto main or develop?`

### Requirement: Prompts mark ask before asking
The dispatcher prompts written by `/opsx-run`, and the `/opsx-task` and `/fork` prompts, SHALL tell the agent to mark its window `ask` before asking the user a question.

#### Scenario: Dispatcher prompt says to mark ask
- **WHEN** `/opsx-run` writes a validate dispatcher prompt
- **THEN** the prompt tells the agent to run `opsx-window.sh mark <change> ask` before asking the user

### Requirement: One push when a window finishes
When `mark <w> done` or `fail` runs, exactly one `finished` push SHALL be sent. On Claude Code it SHALL be sent at the turn end with the agent's final message as body; when no turn end follows within 60 seconds, or the CLI has no turn-end hook, it SHALL be sent without it. A turn end without a preceding `done` or `fail` SHALL send nothing.

#### Scenario: Done and turn end collapse
- **WHEN** `mark fix-x done` runs and the Claude Code `Stop` hook then fires in that window with final message "all gates passed"
- **THEN** the fake `curl` receives exactly one message, its title contains `fix-x` and `done`, and its body contains `all gates passed`

#### Scenario: No hook follows
- **WHEN** `mark fix-x fail` runs and no `Stop` hook fires within 60 seconds
- **THEN** one message is sent whose title contains `fix-x` and `fail`

#### Scenario: Ordinary turn end
- **WHEN** the `Stop` hook fires in an opsx window that was not marked `done` or `fail`
- **THEN** no push is sent

### Requirement: Push when a window goes silent
When a busy window falls back to idle on silence, a `finished` push saying the window stopped without marking SHALL be sent.

#### Scenario: Silence fallback
- **WHEN** a busy window falls back to idle through `mark <w> idle --if-busy`
- **THEN** one message is sent saying the window stopped without marking

### Requirement: Claude Code hooks installed safely
`install.sh` SHALL add the `Stop` hook and a `Notification` hook for question and permission prompts to `~/.claude/settings.json`, keeping every other setting and hook, writing a `.bak` copy first (unless `--no-backup`), and not adding them twice on a re-run. `--skip-notify` and `--uninstall` SHALL leave no tmux-opsx notify hooks there. The README SHALL say which CLIs send only script events (`mark`, `pr.sh note`) and lack question and turn-end pushes.

#### Scenario: Existing hooks kept
- **WHEN** `settings.json` already has a `PreToolUse` hook and `install.sh` runs twice
- **THEN** the `PreToolUse` hook is unchanged and the tmux-opsx `Stop` hook appears exactly once

#### Scenario: Hooks removed on uninstall
- **WHEN** `install.sh --uninstall` runs
- **THEN** `settings.json` has no hook command pointing at `opsx-notify`

### Requirement: Reply listener unit
On Linux, when `--with-openbot` is given or OpenBot is already present (`openbot` on `PATH` or the automation directory exists), `install.sh` SHALL install and enable a systemd user unit `tmux-opsx-notify-listen` that runs `opsx-notify.sh listen` as the user and restarts it on failure, without needing `--expose-domain`. `--skip-notify` and `--uninstall` SHALL stop and remove it. On macOS it SHALL print the command to run the listener instead.

#### Scenario: Unit installed
- **WHEN** `install.sh` runs in a scratch HOME with a fake `systemctl` and a fake `openbot` on `PATH`
- **THEN** `~/.config/systemd/user/tmux-opsx-notify-listen.service` exists, its `ExecStart` runs the installed `opsx-notify.sh listen`, and the fake `systemctl` was called with `--user enable --now tmux-opsx-notify-listen`

#### Scenario: Unit removed
- **WHEN** `install.sh --uninstall` runs after that install
- **THEN** the unit file is gone and the fake `systemctl` was called with `--user disable --now tmux-opsx-notify-listen`

### Requirement: Push body is plain text for the phone
Before sending, the push helper SHALL convert the body from Markdown to plain text: remove `**`, `__` and backtick markers, drop heading `#` markers, turn `[text](url)` into `text`, list bullets into `•`, table rows into `a: b` lines without separator rows, fenced code blocks into `[code]`, and collapse runs of blank lines. Plain text without Markdown SHALL pass through unchanged.

#### Scenario: Markdown is stripped
- **WHEN** `opsx-notify.sh finished "t" -` runs with a body holding `## Done`, `**Landed** as \`9e08d6b\``, `[PR](https://x/1)` and `- item`
- **THEN** the fake `curl` body contains `Done`, `Landed as 9e08d6b`, `PR` and `• item`, and no `**`, backtick, `##` or `](`

#### Scenario: Table becomes lines
- **WHEN** the body holds a Markdown table with header `| gate | verdict |`, a `|---|---|` row and a row `| eval | PASS |`
- **THEN** the fake `curl` body contains `eval: PASS`, and no `|` and no `---`

#### Scenario: Code block replaced
- **WHEN** the body holds a fenced code block of 20 lines
- **THEN** the fake `curl` body contains `[code]` and none of the block's lines

#### Scenario: Plain text unchanged
- **WHEN** the body is `pr-29 is waiting for your answer.`
- **THEN** the fake `curl` body is exactly that text

### Requirement: Long bodies cut on a boundary
A plain-text body longer than about 400 characters SHALL be cut at the last sentence end or line end before that length, else at the last word boundary, and SHALL end with `…`. A body that fits SHALL not be cut and SHALL not end with `…`.

#### Scenario: Cut at a sentence
- **WHEN** the plain-text body is ten 60-character sentences
- **THEN** the fake `curl` body ends with `.…` or `…` right after a sentence end, is at most 500 characters, and no word is split

#### Scenario: Short body not cut
- **WHEN** the body is 120 characters
- **THEN** the fake `curl` body has no `…`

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
