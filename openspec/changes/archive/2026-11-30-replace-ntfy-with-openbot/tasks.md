## 1. Verify OpenBot assumptions

- [x] 1.0 Pick the OpenBot commit to pin. Record `OPENBOT_INSTALLER_COMMIT` and the sha256 of its `scripts/install-server.sh`, and read that script in full: its flags (`--user`, `--display-size`), what it downloads, and whether it checks what it downloads. Also record what OpenBot documents for removal.
- [ ] 1.1 On this host, install OpenBot with the pinned script (`--user $USER`), create an `opsx` agent with Local scripts on, then check the following and record the results in design.md Open Questions:
  - the automation directory path;
  - that `POST /messages` with a question instruction makes the phone app push "waits for input";
  - whether the app question UI accepts typed text when options exist;
  - the shape of `GET /pending` for that question;
  - the `answer` that `GET /deliveries/:id` returns after the user answers.

  If typed text with options is not possible, switch the D3 template to one typed question that lists the options.
- [x] 1.2 Pin the Claude Code `AskUserQuestion` key sequence for the typed-answer entry in `menu-keys`. If it is not reliable, implement the refusal path of Free text to a Claude question.

## 2. Sender

- [x] 2.1 In `skills/opsx-run/opsx-notify.sh`:
  - replace the ntfy config reader with `openbot.env` and automation-directory resolution;
  - resolve and cache the relay agent id through `GET /v1/agents`;
  - add a `post_message` helper that uses `curl -H @headers`, a 5 s timeout and `clientMessageId=opsx-<nonce>`, always exits 0, and handles `429` without retrying.

  Remove every ntfy send path and the `Actions` header code. Verify with `tests/test-notify.sh` cases "Token stays out of argv", "Not configured", "OpenBot stopped" and "Rate limited", using a fake API: a small bash HTTP stub on `127.0.0.1` or a fake `curl` that logs its requests.
- [x] 2.2 Build the decision and finished templates of design D3 on top of the existing plain-text conversion and cut. Put links in the text. Verify with "Message shape", "Options in the message", "PR link", "No preview running", "Long body is capped" and the existing Markdown and cut cases, retargeted at the event text.
- [x] 2.3 Keep the nonce recording and the one-push-per-question, one-finished-push and silence rules unchanged. Keep the scenarios for decisions, finished windows, fork panes and plain windows passing against the fake API.

## 3. Listener

- [x] 3.1 Replace the ntfy subscription in `listen` with a poll loop over open deliveries (state file in the notify state directory). It reads the automation files again on each attempt, backs off up to 60 s and drops ids that return `404`. Verify with "OpenBot restarted".
- [x] 3.2 Parse `ANSWER <nonce>: <text>`, match options ignoring case, and type through today's path. Add sanitized free text for PR questions and the Claude typed-answer entry. Verify with:
  - "PR option typed once", "Claude option sends the menu keys", "Free text to a PR question", "Control characters removed" and "Typed answer to a Claude question";
  - "Malformed answer", "Wrong nonce" and "Answer typed into the change window".
- [x] 3.3 Close stale prompts through `/pending` and `/prompts/:id/answer`. Keep the stale push rule and its limits (once per nonce, 10 per hour). Clear the relay context every 20 messages while it is idle. Verify with "Answered at the terminal first", "Late answer from the phone" and the existing "Newer question replaces the nonce" and "Expired nonce" cases.

## 4. Commands

- [x] 4.1 Update `opsx notify info` (agent and automation directory, no token) and `opsx notify test` (send, then wait up to 2 min for the delivery; exit non-zero on failure). Add `opsx notify status` (pending relay questions, pushes not started after 10 min). Update `bin/opsx` help. Verify with "Info hides the token", "Test reports failure" and "Provider at its limit".

## 5. install.sh

- [x] 5.1 Remove the ntfy install code: the binary and its sha pin, `ntfy-server.yml`, the unit, the `opsx-ntfy` route, the users, tokens and `notify.env` writing. Add the ntfy cleanup of design D7, also run by `--uninstall`. Verify with "Upgrade from ntfy", "No ntfy installed" and the updated `tests/test-expose.sh`, which no longer expects an `opsx-ntfy` route.
- [x] 5.2 Add the opt-in `--with-openbot` flag (`--upgrade-openbot` implies it; together with `--skip-notify` it exits 2) and, behind it, the OpenBot server step of design D7b:
  - pinned download and sha256 check, with the `OPSX_OPENBOT_INSTALLER` and `OPSX_OPENBOT_INSTALLER_SHA256` overrides;
  - a run through the privileged-step helper with `--user`;
  - the already-installed skip and `--upgrade-openbot`;
  - the `openbot login` step;
  - the printed app steps and the reachability check;
  - the macOS message;
  - the `--uninstall` note.

  Add `--with-openbot` and `--upgrade-openbot` to `--help` and the header comment. Verify with "Not installed without the flag", "Flag conflicts with skip-notify", "Installed with the pinned script", "Checksum mismatch", "Already installed", "No privilege", "Relay agent not yet created", "Uninstall keeps OpenBot" and "macOS".
- [x] 5.3 Write `openbot.env` (mode 600, kept on a rerun) and install the `tmux-opsx-notify-listen` unit when `--with-openbot` is given or OpenBot is already present. Install the hooks unless `--skip-notify` is given. None of this needs `--expose-domain`. Verify with "Unit installed", "Unit removed" and the existing hooks cases.

## 6. opsx-guide skill

- [x] 6.1 Write `skills/opsx-guide/gen-reference.sh` (bash, shellcheck clean). It emits the skills, scripts (usage headers), `opsx` subcommands and agents sections of design D10 in a stable order, and commits the generated `reference.md`. Verify with "Every skill, script, subcommand and agent listed".
- [x] 6.1b Write `skills/opsx-guide/SKILL.md` (Agent Skills frontmatter: `name: opsx-guide` and a trigger description of at most 1024 characters) with the mental model, the "first look" procedure, how to act, the safety rules, and a "which tool for which ask" table that names every skill. Write `skills/opsx-guide/tools.md` for the external tools. Read every `skills/*/SKILL.md`, every script's `--help`, `bin/opsx`, `agents/*.md` and the README so that each example is accurate.
- [x] 6.2 Install it in `install.sh` to `~/.agents/skills/opsx-guide/` and `~/.claude/skills/opsx-guide/`, with `.bak` and uninstall handling like the other skills. Add it to the README component tree and to the `install.sh` header.
- [x] 6.3 Add `tests/test-guide.sh`. It fails when the committed `reference.md` differs from `gen-reference.sh`, when `tools.md` lacks an external tool, when the `SKILL.md` table misses a skill, when the frontmatter is invalid, or when the guide presents raw `tmux send-keys` as something to do. Verify with the scenarios of the `opsx-guide` spec. Add a line to `openspec/config.yaml` conventions: a change that adds or changes a skill, script, subcommand or agent reruns `gen-reference.sh`.

## 7. Docs, evals and cleanup

- [x] 7.1 Rewrite the README Notifications section: setup, trust model (D1, D8), cost (D6), the noncommercial license note, and the gap for non-Claude CLIs. Also update the component tree, the `install.sh` table rows and the uninstall paragraph. Update the `openspec/config.yaml` context lines about ntfy.
- [x] 7.2 Update or remove the `evals/expose-install/*` checks that assert ntfy. Run `opsx-eval.sh` for `mobile-notify` and `notify-actions`.
  - Done: no ntfy check is left in `evals/expose-install` (eval commit 5986fb3); `opsx-eval.sh --capability mobile-notify --capability notify-actions`: 43 pass, 0 fail, 0 missing.
- [x] 7.3 Run `bash tests/test-notify.sh`, `bash tests/test-expose.sh` and `shellcheck` on the changed scripts. Run `openspec validate replace-ntfy-with-openbot --strict`.
  - Note: `tests/test-expose.sh` has one failure that is already on main and not from this change: "no flag: no expose output" trips on the /opsx-plan install line "published through /expose when configured" (`install.sh`, the opsx-plan step). All other checks pass.
- [ ] 7.4 Manual end-to-end test on the phone:
  - a `pr.sh note` with options, answered by tapping an option;
  - the same note answered with free text;
  - a Claude `AskUserQuestion`, answered with free text;
  - a question answered at the terminal first: the OpenBot prompt closes and nothing is typed;
  - from an `opsx-ops` OpenBot agent: "what is waiting for me?", which lists the asking windows, and "tell <change> to rerun the gates", which reaches the change's window through `/opsx-run`.
