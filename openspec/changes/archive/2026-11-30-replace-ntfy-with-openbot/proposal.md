# Proposal

## Why

opsx windows run unattended, and today the two moments that need the user (a decision, a finished window) reach the phone through a self-hosted ntfy server. Answers are limited to tapping one of at most 3 offered options; free-text replies are impossible. That stack also costs a lot to maintain: a pinned ntfy binary, a systemd unit, a Caddy route, two ntfy users and tokens, a reply topic and a reply listener. The user already runs [OpenBot](https://openbot.run/) (github.com/nightly-labs/openbot), whose iPhone and Android app pushes a notification whenever an agent waits for input or finishes a turn. OpenBot also lets the user answer from the phone with an option or typed text. It has a local scripts API on `127.0.0.1` that can send an agent a message and read its answer. Using OpenBot as the phone UI gives free-text answers and lets tmux-opsx drop all of ntfy.

## What Changes

- **OpenBot replaces ntfy as the only phone channel.**
  - `opsx-notify.sh` keeps its caller interface, so `mark`, `pr.sh note`, the Claude Code hooks and `/fork` do not change.
  - Instead of sending to ntfy, it sends a message to one dedicated OpenBot **relay agent** (default name `opsx`) through OpenBot's Local scripts API: `POST /v1/agents/<id>/messages`, authenticated with `-H @<automation>/headers`.
- **Decision push.** The message tells the relay agent to ask the user one question (window, question text, offered options) with its question tool. That makes the OpenBot app push "waits for input" to the phone.
  - The user picks an option or types free text in the app.
  - The relay agent ends its turn with exactly `ANSWER <nonce>: <text>`.
- **Answer back into the pane.**
  - The listener (the `tmux-opsx-notify-listen` user unit, kept under the same name) polls `GET /v1/agents/<id>/deliveries/<deliveryId>`. These reads do not count toward OpenBot's request limit.
  - The listener parses the answer and checks the nonce is still live (the existing rules: at most 1 hour old, replaced by a newer question, the window still shows the question).
  - It types an offered option exactly as today: the label for a PR question, `menu-keys <n>` for a Claude question.
  - **New:** it types free text, sanitized to one line of at most 500 characters with no control characters:
    - a PR question gets the text as one line;
    - a Claude question gets its "type something" menu entry, then the text.
  - The relay agent never runs `tmux` or any shell command. opsx does all the typing through `opsx-window.sh`.
- **Finished push.** The message asks the relay agent to reply with the given plain-text summary, which ends its turn. The app then pushes "finished" with that summary as the preview. Links (PR, preview, page) go in the text as URLs, because OpenBot has no action buttons.
- **Stale questions unblock the queue.** One relay agent has one conversation queue. When a nonce dies before the user answers in the app, the listener answers the agent's pending question through `GET /pending` and `POST /prompts/:requestId/answer` with `(answered elsewhere)`. The agent then ends its turn and the next push can go out.
- **Remove ntfy completely.**
  - `install.sh` no longer installs the ntfy binary, `ntfy-server.yml`, the `tmux-opsx-ntfy` unit, the `opsx-ntfy` Caddy route, the ntfy users, topics or tokens.
  - On a rerun or `--uninstall` it removes those from an earlier install and prints the `sudo` command to disable the system unit. The ntfy state directory stays, as today, and its removal command is printed.
  - `notify.env` is replaced by `~/.config/tmux-opsx/openbot.env` (mode 600; `OPENBOT_AGENT`, optional `OPENBOT_AUTOMATION_DIR`), which holds no secret.
  - Notifications no longer need `--expose-domain`.
- **Opt-in: `install.sh --with-openbot` installs the OpenBot server** on Linux (Ubuntu 24.04 or 26.04 with systemd). Without the flag, `install.sh` never installs OpenBot, never runs `openbot login` and never uses `sudo` for it. It prints one line saying that phone notifications need `--with-openbot` or an existing OpenBot. `--with-openbot` and `--skip-notify` together exit with an error.
  - It downloads OpenBot's `install-server.sh` at a commit pinned in `install.sh` and checks it against a pinned sha256, the same way the ntfy binary was checked. It never runs `curl | sudo bash`.
  - It runs that script with `--user $USER` through the existing privileged-step helper: directly as root, or through `sudo` when that needs no password or a terminal is open, otherwise it prints the command. OpenBot's agents, its automation files and the user's tmux server then share one OS user.
  - It skips the install when the `openbot` command is already there. `--upgrade-openbot` (which implies `--with-openbot`) reinstalls at the pinned commit.
  - It runs `openbot login` (email and code) when a terminal is open, and prints it otherwise.
  - It prints the steps that only the OpenBot app can do: sign in a provider, create the relay agent, turn on **Local scripts**, raise **Requests an hour**, and connect the phone.
  - It ends by reporting whether the automation directory exists and the relay agent is reachable.
  - On macOS it installs nothing and prints the link to the desktop app.
- **New `opsx-guide` skill teaches OpenBot agents tmux-opsx** (`skills/opsx-guide/SKILL.md` plus `reference.md`). `install.sh` installs it into `~/.agents/skills/opsx-guide/`. OpenBot gives every agent the skills in that folder, whatever its provider; Claude agents see them as `agents:opsx-guide`. The other CLIs that read that folder get it too. It covers:
  - what tmux-opsx is: changes, windows, the `ox` prefix, `@opsx_*` tags, sessions, statuses;
  - every skill, helper script, `opsx` subcommand and subagent of the project, in a `reference.md` generated from the files themselves by `gen-reference.sh`;
  - the external tools in a hand-written `tools.md`: `openspec` and the `/opsx:*` skills, `graphify`, OpenBot and the expose proxy;
  - a "which tool for which ask" table;
  - how to see what is running and what waits for the user (`opsx-window.sh list` and `status`, `opsx notify status`);
  - how to act on a window: send an instruction with `/opsx-run <change> <instruction>`, answer a question through `opsx-window.sh type`, never raw `tmux send-keys`;
  - the safety rules: never push, merge, land or close a window without the user's explicit yes in the chat; never answer a decision for the user.

  `tests/test-guide.sh` fails when the committed `reference.md` is out of date, so a new or changed skill, script, subcommand or agent forces a guide update. The README recommends a second OpenBot agent (for example `opsx-ops`) with shell access that uses this skill when you want to drive opsx from the phone ("what is FZTD-213 doing?", "tell fix-x to rerun the gates"). The relay agent of D1 stays minimal.
- **`opsx notify info|test|status`.**
  - `info` shows the agent and the automation path, never the token.
  - `test` sends a test message and waits for the delivery.
  - The new `status` lists pending relay questions, and pushes that never started (for example, the provider is at its usage limit).
- **Docs.** The README Notifications section, the component tree, `openspec/config.yaml` context and the uninstall text describe OpenBot instead of ntfy. They note that OpenBot is PolyForm Noncommercial (the user uses it for personal, noncommercial work) and that every push costs one LLM turn of the relay agent.

## Capabilities

### New Capabilities

- `opsx-guide`: an Agent Skills guide to tmux-opsx for OpenBot (and other) agents, installed into `~/.agents/skills/` and kept in step with the installed skills by a test.

### Modified Capabilities

- `mobile-notify`: the ntfy server, credentials and config are replaced by the OpenBot relay config and setup. The send and failure rules move to the local scripts API. The listener unit polls OpenBot.
- `notify-actions`: answer buttons and the reply topic are replaced by relay questions answered in the OpenBot app. Free-text answers are allowed with sanitizing. Link buttons become links in the text. The live-nonce and stale-answer rules stay.

## Impact

- `skills/opsx-run/opsx-notify.sh`: sender, listener, `info`/`test`/new `status`; the ntfy code goes.
- `install.sh`: ntfy install code removed, with cleanup of earlier installs; the pinned OpenBot server install and login; printed app steps; uninstall paths. `--uninstall` leaves OpenBot installed and prints its removal command, because OpenBot is also used outside opsx.
- `skills/opsx-pr/pr.sh`: `note --option` keeps its 1–3 limit and is no longer tied to buttons. Its `ask=` state is unchanged.
- `skills/opsx-guide/` (new), its install and uninstall in `install.sh`, and a `tests/test-guide.sh` sync check.
- `tests/test-notify.sh`, `tests/test-expose.sh` (the `opsx-ntfy` route cases), `evals/expose-install/*`, the README and `openspec/config.yaml`.
- Runtime dependency: a running OpenBot host (installed by `install.sh`) on the same machine and OS user, with a relay agent that has Local scripts on. Without it, nothing is sent and callers are unaffected, as with a missing `notify.env` today.
- Cost: each decision or finished push is one turn of the relay agent on its provider account. A small model is recommended (`openbot-cli agent set-model`).
