---
name: opsx-run
description: "Run an OpenSpec change's apply/verify/eval/review/security/qa/preview/archive lifecycle in its own tmux window named after the change, driven by the ops-applier, ops-eval, ops-reviewer, ops-security, and ops-qa agents. Reuses the same window for every follow-up instruction about that change. Trigger: /opsx-run <change> [action]"
trigger: /opsx-run
---

# /opsx-run

One OpenSpec change = one tmux window named after the change, in the current tmux session, running an agent CLI session (**Claude Code**, **Cursor CLI** — the `agent` command on Linux —, **Codex CLI**, **OpenCode**, or **Gemini CLI**). Claude, Cursor, and OpenCode can hand the work to the **ops-applier** subagent; a Codex or Gemini window applies the change itself in an `opsx/<change>` git worktree (the tmux window is the isolation boundary). The window is created on first use and **reused** for every later instruction about that change.

## Usage

```
/opsx-run <change>                      # apply (default) — creates the window
/opsx-run <change> apply
/opsx-run <change> apply --agent-cli agent   # force Cursor CLI (Linux: the `agent` command)
/opsx-run <change> apply --agent-cli claude  # force Claude Code
/opsx-run <change> apply --agent-cli codex   # force Codex CLI (applies directly, no subagent)
/opsx-run <change> apply --agent-cli opencode # force OpenCode (Task/@ops-applier)
/opsx-run <change> apply --agent-cli gemini  # force Gemini CLI (applies in the window)
/opsx-run <change> apply --model sonnet-4    # pin the apply window's model (default: this session's)
/opsx-run <change> apply --applier-model opus    # ops-applier's model; remembered by the change window
/opsx-run <change> eval --eval-model sonnet      # ops-eval's model (any action accepts any of the five flags)
/opsx-run <change> review --reviewer-model opus  # ops-reviewer's model
/opsx-run <change> security --security-model opus # ops-security's model
/opsx-run <change> qa --qa-model haiku           # ops-qa's model; `--qa-model default` forgets a remembered choice
/opsx-run <change> apply --validate          # fire-and-forget: window /goal drives apply → eval → review → security → qa → fixes until PASS
/opsx-run <change> verify               # inline validate/status gate; only bothers the window on failure
/opsx-run <change> eval                 # one-shot spec eval: ops-eval writes/runs evals/ checks (no auto-fix)
/opsx-run <change> eval --agentic       # same, plus L3 (agent-in-the-loop) checks
/opsx-run eval                          # same, but pick the change
/opsx-run <change> review               # one-shot implementation review in the change window (no auto-fix)
/opsx-run <change> review "..."         # same, plus extra notes passed through to ops-reviewer
/opsx-run review "..."                  # same, but pick the change if it was omitted
/opsx-run <change> security             # one-shot security review in the change window (no auto-fix)
/opsx-run <change> security "..."       # same, plus extra notes passed through to ops-security
/opsx-run security "..."                # same, but pick the change if it was omitted
/opsx-run <change> qa                   # one-shot UI/UX QA in the change window (no auto-fix)
/opsx-run <change> qa "..."             # same, plus extra notes passed through to ops-qa
/opsx-run qa "..."                      # same, but pick the change if it was omitted
/opsx-run <change> preview              # run the change's app from its worktree, publish it via /expose, print the URL
/opsx-run <change> preview stop         # remove the route, kill the app and its window
/opsx-run <change> preview url          # reprint (and copy) the running preview's URL
/opsx-run <change> preview share [--for <recipient>] [--ttl <dur>]   # share link for a client (one host, expires; default 7d)
/opsx-run <change> preview share --list | --revoke <recipient|id|all> # list or revoke the preview's share links
/opsx-run preview                       # same, but pick a change or the main checkout (main--<project>)
/opsx-run <change> archive
/opsx-run <change> status               # snapshot of what the window is doing right now
/opsx-run <change> "<free-form text>"   # send to that window (creates it if missing)
/opsx-run <change> merge                # merge the change branch into main (no archive/cleanup)
/opsx-run <change> merge --into develop # ... into another branch
/opsx-run <change> land                 # merge into main, archive, clean up, close the window
/opsx-run <change> land --into develop  # ... into another branch
/opsx-run <change> land --force-tasks   # ... even when tasks.md still has unchecked boxes
/opsx-run <change> land --skip-merge    # already merged: skip merge, still archive + cleanup
/opsx-run <change> land --eval          # ... and run the eval regression gate (off by default)
/opsx-run <change> land --skip-eval     # accepted, no-op: the gate is already off by default
/opsx-run <change> close                # close that change's window and stop its preview
/opsx-run close-all                     # close every opsx window in the session and stop every preview in the project
/opsx-run list                          # show the windows in this session
```

## Helper script

All tmux calls go through `~/.claude/skills/opsx-run/opsx-window.sh`. **Never hand-roll `tmux send-keys`** — the script handles literal-text quoting, newline collapsing, window-id targeting, and rename suppression, all of which break subtly when improvised.

```
opsx-window.sh ensure <change> --prompt-file <f> [--goal-file <f>] [--cwd <dir>] [--agent-cli <cmd>] [--model <id>] [--<agent>-model <m>]...
opsx-window.sh detect-cli [--agent-cli <cmd>]                          # print agent|claude|codex|opencode|gemini for the host session
opsx-window.sh detect-model [--model <id>]                             # print the model id to launch with (or `default`)
opsx-window.sh models [<change>] [--agent-cli <cmd>] [--<agent>-model <m>]...  # "<agent> <model> <source>" per sub-agent
opsx-window.sh send   <change> --prompt-file <f> [--<agent>-model <m>]...  # send; creates the window if it is gone
opsx-window.sh close  <change> [--force] [--keep-session]        # close one window
opsx-window.sh close  --all    [--force] [--keep-session]        # close every tagged opsx window
opsx-window.sh status <change> [--lines N]                       # capture-pane snapshot (default 60 lines)
opsx-window.sh mark   <change>|. <busy|done|fail|idle|ask> [--if-busy] # title badge + status-bar color (+ phone push, see Notifications)
opsx-window.sh list                                              # windows in the current session (+ remembered <agent>=<model>)
opsx-window.sh preview-start <change> --cwd <dir> --script <f>   # opsx-preview.sh only: tagged @opsx_preview window
opsx-window.sh preview-find  <change>                            # opsx-preview.sh only
opsx-window.sh preview-kill  <change>|--all                      # opsx-preview.sh only
```

External agents run through `~/.claude/skills/opsx-run/opsx-runner.sh` (also `opsx runner`): `plan` (which agents are external), `agent <agent> --brief-file <f> [--cwd <dir>]` (run one), `status [<agent>] [--lines N]` (progress of a running or last call), `doctor [--ping]` (check the setup). See **External agent runner** below.

Previews are run by `~/.claude/skills/opsx-run/opsx-preview.sh` — the **only** code that starts, finds or stops previews. Run it **inline** in this session (like `merge` and `land`); never send a preview prompt to the change window:

```
opsx-preview.sh up   <change>|--main     # start or reuse; the URL is the last stdout line
opsx-preview.sh stop <change>|--all      # exit 0 even when nothing runs; 1 when a window could not be closed
opsx-preview.sh url  <change>|--main     # non-zero when nothing runs
opsx-preview.sh share <change>|--main [--for <r>] [--ttl <n>m|<n>h|<n>d|never] [--list] [--revoke <r|id|all>]
                                         # expose.sh share for the preview; the link is the last stdout line
opsx-preview.sh list
opsx-preview.sh prune                    # forget state of changes whose worktree is gone (land runs it)
```

Preview URLs need a login like every exposure (owner cookie from `expose.sh url <name> --with-key`, or a share link). Do not print the owner login link or a share link unless the user asked for it; `preview share` is that request. A recipe whose app binds `0.0.0.0` fails `up` (expose refuses non-loopback binds) — relay that it must bind `127.0.0.1` (`$HOST`).

Preview windows are titled `ox ><change>` (ASCII, so non-UTF-8 clients show it as-is) and tagged `@opsx_preview=<change>`, never `@opsx_change`, so they are never mistaken for the agent window.

The saved eval suite is run by `~/.claude/skills/opsx-run/opsx-eval.sh` (no LLM; `--help` for options). ops-eval calls it; `land --eval` calls it for the regression gate; you can run it by hand or in CI:

```
opsx-eval.sh [--change <c>] [--capability <cap>]... [--all] [--agentic] [--trials N] [--json] [--root <dir>]
opsx-eval.sh --compare <baseline.json> <current.json>
```

It prints one line on success: `created @7 2:add-auth agent=agent`, `reused @7 2:add-auth`, `sent @7 2:add-auth`, or `marked @7 2:add-auth status=idle`. Relay which happened — the user wants to know whether a new window appeared, and which agent CLI was used when `agent=` is present.

**Window titles.** Opsx windows use a distinct `ox` prefix, a **dark pane**, and muted bar colors (word color = status). New work is **busy** (`ox …change`, amber). When the agent finishes it must mark **done** or **idle** (`ox ·change`, mint) or **fail** (`ox ✗change`, rose). `done` is treated as idle so you can send follow-ups into the same window. If the agent forgets to mark, **busy falls back to idle** after ~40s of pane silence (`$OPSX_IDLE_SILENCE`). Lookups use `@opsx_change`, so the title does not break later `/opsx-run` calls. From the window, mark with:

```bash
for d in "$HOME/.agents/skills/opsx-run" "$HOME/.codex/skills/opsx-run" \
         "$HOME/.cursor/skills/opsx-run" "$HOME/.claude/skills/opsx-run" \
         "$HOME/.config/opencode/skills/opsx-run" "$HOME/.gemini/skills/opsx-run"; do
  [ -x "$d/opsx-window.sh" ] && { "$d/opsx-window.sh" mark "<change>" done; break; }
done
```

(Use `fail` instead of `done` when the work failed.)

**Notifications.** When `~/.config/tmux-opsx/notify.env` exists (written by `install.sh --expose-domain <d>`, or by hand for any ntfy server), `mark` also pushes to the user's phone through `opsx-notify.sh` next to `opsx-window.sh`: `ask` sends a decision push after 5 s unless a push with the question text went out for that window within 30 s (`pr.sh note`, a Claude Code question prompt); `done` / `fail` send one finished push — at the Claude Code turn end with the agent's final message, else after 60 s without it; a busy window falling back to idle on silence pushes "stopped without marking". `mark . ask` works from any opsx pane: in a change window it marks that window, in a `/fork` pane or an `/opsx-task` session it only sends the decision push. A push never fails or delays `mark`.

**Agent CLI selection** (new windows only — reused windows keep their existing session):

1. `--agent-cli <cmd>` on the `/opsx-run` invocation, forwarded to `ensure` (`claude`, `agent`, `cursor` as alias for `agent`, `codex`, `opencode`, `gemini`, or a path)
2. `$OPSX_AGENT_CLI` environment variable (same values)
3. Auto-detect inside `opsx-window.sh`: Cursor env markers → `agent`; Claude Code markers → `claude`; Codex markers → `codex`; OpenCode markers (`opencode` in the parent chain / `$OPENCODE_*`) → `opencode`; Gemini markers (`gemini` in the parent chain / `$GEMINI_CLI`) → `gemini`; else first of `claude`/`agent`/`codex`/`opencode`/`gemini` on PATH

**When calling `ensure`, always pass an explicit CLI if the user named one.** Otherwise run `opsx-window.sh detect-cli` first and forward `--agent-cli "$(opsx-window.sh detect-cli)"` to `ensure` — do not rely on the skill session alone, because an outdated installed script or a stripped environment can otherwise pick `claude` when both CLIs are installed.

**Model selection** (new windows only — reused windows keep the model they were launched with):

1. `--model <id>` on `/opsx-run` (e.g. `sonnet-4`, `opus`, `gpt-5`, a Cursor model id)
2. `$OPSX_MODEL`
3. Auto-detect via `opsx-window.sh detect-model`: `$ANTHROPIC_MODEL`, else Cursor `~/.cursor/cli-config.json` `selectedModel.modelId`, else Claude `~/.claude/settings.json` `model`, else Codex `~/.codex/config.toml` `model`, else OpenCode `~/.config/opencode/opencode.json{,c}` `model`, else Gemini `$GEMINI_MODEL` / `~/.gemini/settings.json` `model`. Values `default` / `auto` / `inherit` mean "CLI default" — omit `--model` so the new window matches this session.

Forward `--model` when the user named one **or** when `detect-model` prints something other than `default`. `--model` is only the **window's** model: it never changes which model a sub-agent gets (see **Per-agent models** below). On Codex and Gemini the model applies to the window itself (it launches with `-m <model>`), which also does the agents' work.

**Per-agent models.** `--applier-model`, `--eval-model`, `--reviewer-model`, `--security-model` and `--qa-model` pick the model of one sub-agent (`<agent>` below is `applier`, `eval`, `reviewer`, `security` or `qa`). Each takes one value; a value that is empty, contains whitespace or starts with `-` is rejected by `opsx-window.sh` before any window is touched. Any action that sends a prompt accepts any of the five flags.

- **Resolution order, per agent:** flag > remembered on the change window > config default > `inherit`. Config defaults come from `agents/models.conf` (shipped; installed as `models.conf` next to `opsx-window.sh`) merged key by key with `${XDG_CONFIG_HOME:-~/.config}/tmux-opsx/models.conf` (`<cli>.<agent> = <model>|inherit`). Shipped Claude Code defaults: applier, reviewer, security `opus`; eval, qa `sonnet`. Cursor and OpenCode default to `inherit`. Each layer is checked against the window's CLI (Claude: `opus`/`sonnet`/`haiku`/`fable`/`claude-*`; Cursor: listed by `agent models`; OpenCode: `provider/model`, listed by `opencode models`); an invalid value warns and falls through to the next layer.
- **Memory:** a model given by a flag is stored on the change window (tmux option `@opsx_model_<agent>`) by `ensure`/`send` and reused by every later run in that window until it closes. Config defaults are never stored. `--<agent>-model default` clears the remembered value, so that agent resolves from the config again. `list` and `status` show remembered models as `<agent>=<model>`.
- **Codex and Gemini** windows do the work themselves without spawning sub-agents, so per-agent models do not apply: the flags are accepted, not stored, and `opsx-window.sh` prints one note. Tell the user that.
- **Caller step (every action that writes a window prompt):** before writing the prompt, run `opsx-window.sh models <change> [--agent-cli <cli>] [the user's --<agent>-model flags]` and read its `<agent> <model> <source>` lines. Relay any warning it prints. Then forward the same `--<agent>-model` flags to `ensure` / `send` so the window remembers them.
- **`<MODELS>` block** — insert it in every dispatcher prompt below. For each agent whose source is `flag` or `window`, add one line: "Spawn ops-<agent> with model `<model>` (Claude Code: Agent tool `model: "<model>"`; Cursor CLI / OpenCode: pass it as the Task model when supported, otherwise say the override was not applied)." Name **no** model for agents with source `config` or `inherit`: spawn them without a model so their installed agent file (the config default) applies. Always add: "If spawning a sub-agent fails with a model error, retry once without a model and print `retried ops-<agent> without a model (<error>)` in this pane." Omit the block entirely for Codex/Gemini windows.

After editing a `models.conf`, re-run `./install.sh`: the installed agent files carry the config default in their frontmatter `model:`, and `models` already shows the new value.

After upgrading the repo, re-run `./install.sh` so `~/.claude/skills/opsx-run/opsx-window.sh` picks up detection — an old install hardcodes `claude` and ignores Cursor entirely.

When called from **outside** tmux it also prints `session=created` on that line (if it had to start the session) and a `# attach with: tmux attach -t <session>` hint. Pass both on. `send`, `status` and `list` only ever *look up* the project session; they never create one, and they fail with a clear message if the user is outside tmux and no session exists yet.

Codex often strips `$TMUX` from sandboxed shells. `opsx-window.sh` recovers `$TMUX` / `$TMUX_PANE` from `/proc` so a `/opsx-run … --agent-cli codex` from inside an existing session still opens a **window in that session**, not a new session named after the project.

Write prompts to a file in the session scratchpad (e.g. `<scratchpad>/opsx-<change>-<action>.txt`) and pass `--prompt-file`. Prompt text is never spliced into a command line.

## Preconditions — check in this order, fail fast

1. **tmux.** `tmux` must be installed. Being *inside* a session is not required: when `$TMUX` is unset, `ensure` creates (or reuses) a session named after the **project folder** and puts the change window there. Tell the user the session name and `tmux attach -t <session>`. Never fall back to running the work inline.
2. **Change exists.** `openspec/changes/<change>/` must exist under the current directory. If the name is missing, vague, or ambiguous, run `openspec list --json` and use **AskUserQuestion** to let the user pick from the active changes. **Never guess or auto-select** the change name. **`qa`**, **`review`**, **`security`**, and **`eval`** as the first token are **actions**, not change names — same reserved-word pattern as `list` and `close-all`. Parse:
   - `/opsx-run <change> qa` / `review` / `security` and `/opsx-run <change> qa "..."` / `review "..."` / `security "..."` — change is named.
   - `/opsx-run qa` / `review` / `security` and `/opsx-run qa "..."` / `review "..."` / `security "..."` — change is omitted; pick it as above, then run the same action. Extra quoted text is **not** free-form window chat: it is extra notes for **ops-qa**, **ops-reviewer**, or **ops-security** respectively.
   - `/opsx-run <change> eval [--agentic]` — change is named. `/opsx-run eval [--agentic]` — change is omitted; pick it as above. `eval` takes no free-form notes (ops-eval works from the specs only).
   - **`preview`** as the first token is an action too. `/opsx-run <change> preview [stop|url|share …]` — change is named. `/opsx-run preview [stop|url|share …]` — change is omitted: use **AskUserQuestion** with the active changes (from `openspec list --json`) **plus "main checkout"** as options, and never guess. Picking the main checkout maps to `opsx-preview.sh <up|stop|url|share> --main` (published as `main--<project>`).

Both `openspec` and the window's agent CLI run from the current working directory, so run `/opsx-run` from the project root.

## Actions

| Action | This session does | The window gets |
|---|---|---|
| `apply` (default) | `openspec status --change <c> --json` to confirm the change is applyable, then `detect-cli` + `detect-model` + `models` + `ensure` | Apply dispatcher prompt (**ops-applier only** — no eval, review, security, or QA) |
| `apply --validate` | Fire-and-forget: `ensure` the **validate** dispatcher prompt with `--goal-file`. Do **not** set a goal here, do **not** poll | One prompt: window `/goal` + apply → eval → review → security → qa → fix rounds until all PASS/SKIP |
| `verify` | `openspec validate <c> --strict --json` **and** `openspec status --change <c> --json` inline; report pass/fail with the actual errors | Nothing on pass. On failure, `ensure` a fix prompt (creates the window if it was closed) |
| `eval` / `eval --agentic` | `detect-cli` + `detect-model` + `ensure` (creates the window if missing). Resolve the change first if the user wrote `/opsx-run eval` | Eval dispatcher prompt — **ops-eval once**; do not auto-fix. `--agentic` also runs L3 checks. Never pass the applier's report |
| `review` / `review "..."` | `detect-cli` + `detect-model` + `ensure` (creates the window if missing). Resolve the change first if the user wrote `/opsx-run review` / `/opsx-run review "..."` | Review dispatcher prompt — **ops-reviewer once**; do not auto-fix. If `"..."` is present, append it **verbatim** as extra notes for ops-reviewer |
| `security` / `security "..."` | `detect-cli` + `detect-model` + `ensure` (creates the window if missing). Resolve the change first if the user wrote `/opsx-run security` / `/opsx-run security "..."` | Security dispatcher prompt — **ops-security once**; do not auto-fix. If `"..."` is present, append it **verbatim** as extra notes for ops-security |
| `qa` / `qa "..."` | `detect-cli` + `detect-model` + `ensure` (creates the window if missing). Resolve the change first if the user wrote `/opsx-run qa` / `/opsx-run qa "..."` | QA dispatcher prompt — **ops-qa once**; do not auto-fix. If `"..."` is present, append it **verbatim** as extra notes for ops-qa |
| `archive` | Gate inline: `validate --strict` passes **and** `status.isComplete` is true. If not, refuse and say exactly which check failed | Archive dispatcher prompt |
| `status` | — | Nothing; run `opsx-window.sh status <c>` and relay the meaningful tail |
| free text | — | `ensure` with the user's text verbatim. **If the window is missing, create it** — never tell the user to `apply` first just to recreate the window |
| `preview` / `preview stop` / `preview url` / `preview share` | Runs `opsx-preview.sh up <c>` / `stop <c>` / `url <c>` / `share <c> [options]` **inline** (`--main` for the main checkout; `share` options passed as given). Relay the URL (its last stdout line), the `detected:` line when present, and any warning (e.g. unknown recipe keys). On failure relay the reason as printed — e.g. "apply the change first", "add `.opsx/preview.yaml`", or "run `install.sh --expose-domain <domain>`" — plus the log tail | Nothing |
| `close` | — | Nothing; `opsx-window.sh close <c>` stops the change's preview (route, app, window) and kills that window |
| `close-all` | Confirm with **AskUserQuestion** first — this kills several live sessions at once | Nothing; `opsx-window.sh close --all` also stops every preview in the project |
| `merge` | Runs `opsx-merge.sh <change> [--into <branch>]` **inline**; `--no-ff` merge only — keeps the branch, worktree and window | Nothing |
| `land` | Runs `opsx-land.sh`, which runs the eval regression gate only with `--eval` (off by default; `--skip-eval` is an accepted no-op), calls `opsx-merge.sh --stay`, then archive + cleanup (cleanup stops the change's preview before removing the worktree). If the branch is already in the target (exit 2 / `ALREADY_MERGED`), **AskUserQuestion** whether to skip the merge and finish cleanup; on yes, re-run with `--skip-merge` and the same flags. Do not tell the user to archive by hand. | Nothing — the window is closed as the last step |

`verify` and `archive` deliberately run their read-only `openspec` checks in **this** session: they are fast, and a failed gate should be reported to the user immediately rather than discovered inside a window they are not watching.

## External agent runner (optional, per project)

By default every sub-agent runs inside the change window's own process, so it uses the window's model endpoint. A project can instead run chosen sub-agents as **separate, finite `claude -p --agent ops-<agent>` processes** against another Anthropic-compatible endpoint (for example a company LLM server), while the dispatcher window stays on its own model. It is configured under `opsx.runner` in the project's `openspec/config.yaml` (OpenSpec ignores the key); with no key every agent stays inline and nothing below applies.

```
opsx:
  runner:
    base_url: https://llm.example:4443        # Anthropic-compatible endpoint
    auth_token_env: OPSX_RUNNER_TOKEN         # env var name and/or
    auth_token_keychain: opsx-runner          # keychain / secret-tool service (never a literal secret)
    timeout: 1800
    max_turns: 60
    models:                                   # alias -> model id on that endpoint
      opus: qwen3-coder:30b-a3b-q8_0
      sonnet: gpt-oss:120b
    agents:                                   # external | inline (default inline)
      applier: external
      eval: external
      reviewer: external
    agent_models:                             # alias for one agent
      reviewer: sonnet
```

Only nested maps with two-space indentation and scalar values are read (no lists, anchors or `{...}`). `opsx-runner.sh --help` has the full reference, including `claude_bin` and the child-only `env` map.

- **Caller step (every action that writes a window prompt):** run `<skills>/opsx-run/opsx-runner.sh plan` from the project root and read its `<agent> external|inline` lines (ignore lines starting with `#`). Relay any error it prints (bad config, literal secret). Run `opsx-runner.sh doctor` when the user asks whether the setup works (`doctor --ping` makes one real call).
- **`<RUNNER block>`:** insert it right after the `<MODELS block>` in every dispatcher prompt when `plan` lists any `external` agent, naming only those agents. For each external agent add: "Do NOT spawn ops-<agent> with the Agent/Task tool. Write the brief you would have passed to it into `<scratchpad>/<change>-<agent>-brief.txt`, then run `<skills>/opsx-run/opsx-runner.sh agent <agent> --brief-file <that file> --cwd <dir> --root <cwd>` through Bash with `run_in_background: true` (a call can outlast the Bash tool's timeout, so wait for its completion notification instead of polling or sleeping) and treat its stdout (the background output) as that agent's report (print its `VERDICT:` and FINDINGS as usual). `<dir>` is `<cwd>` for ops-applier (it creates the worktree itself) and `../wt-<change>` for ops-eval, ops-reviewer, ops-security and ops-qa." Always add: "Exit 124 means the call timed out, 126 means no runner slot was free within `rate_limit.queue_timeout`, 125 means it looked stuck (no new event in its live stream for `stall_timeout` seconds; the report so far and its last events are printed), 4 means an eval, reviewer, security or qa report had no VERDICT line (incomplete), 3 means the credential is missing, 2 means a config or usage error: print the reason and `opsx-window.sh mark <change> fail`; never fall back to the Agent tool and never print the token or the environment. Run external agents one at a time."
- **Stuck detection.** Besides the total `timeout`, the runner ends an external call that looks stuck: when its live event stream has not grown for `stall_timeout` seconds (default 900, `0` turns it off, needs the stream) the call is stopped with exit 125, the partial report goes to stdout and the last events to stderr. Time is counted in the watchdog's own ticks and a tick that took far longer than asked (the machine slept) counts as one tick, so a laptop sleeping mid-call is never mistaken for a stall. While the advisor is on, the limit is at least `advisor.timeout` + 60 s, since the agent waits silently for advice. `status` calls an agent silent after half of `stall_timeout`. A stalled stage is a failed stage: say so, and mention the last events.
- **The token never reaches the stream.** The child's output goes through a live filter (perl, line by line) that masks the credential before anything is written to the live stream file, the log or stdout, so even a model that prints its environment leaves only `***`, and nothing has to be masked after the call. Masking is never done with bash string substitution: on macOS bash 3.2 that is quadratic once the text contains the pattern, and it kept a runner at 100% CPU for half an hour on a 800 KB stream.
- **Rate limit management (private servers cap parallel calls and requests per key).** Under `opsx.runner.rate_limit`: `max_parallel` (default 1) is how many external calls run at once per endpoint, across every project and dispatcher window, as slot directories under the runner dir keyed by the endpoint (extra callers queue and print `# waiting for a runner slot`, giving up with exit 126 after `queue_timeout`, default 1800 s; a slot whose owner process is gone is reclaimed); `requests_per_minute` (default 0 = off, stream mode) paces one call: when the assistant turns it made in the last 60 s reach 80% of the limit the call is paused (SIGSTOP) and resumed when the window drains (`status` shows `paused by request pacing`; time paused counts neither as idle nor as elapsed); `max_retries` (default 3) and `retry_wait` (default 30 s, doubling, capped at 600 s) retry a call that failed because the server answered 429, rate limit, overloaded or temporarily unavailable (`status` shows `waiting to retry`; each failed attempt's stream is kept as `<stream>.tryN`; ordinary failures are never retried). Run external agents one at a time, as before: the slot guard also protects against another window. Each assistant turn counts as one request, which ignores side requests made by Claude Code itself, so keep `requests_per_minute` below the real limit.
- **Improvements file and incomplete reports.** With `improvements_file: <path>` under `opsx.runner`, the runner appends to every external agent's brief the rule to end its report with an `IMPROVEMENTS:` section (one `- ` line per thing that should be improved, or `IMPROVEMENTS: none`), then appends those lines, masked, to that file under `## Reported by ops-<agent> (<time>)` and prints `# improvements: N item(s) appended`. The dispatcher keeps its own notes in the same file and writes the final report from it when the loop ends. `eval`, `reviewer`, `security` and `qa` reports that exit 0 but have no `VERDICT:` line end with exit 4 (incomplete); the applier has no VERDICT, so a dispatcher checks its work itself (unticked tasks in tasks.md, stray files, uncommitted changes) before trusting a PASS. `ops-applier` and `applier` are the same agent name.
- **Live progress.** While an external agent runs, `opsx-runner.sh agent` writes its event stream to `<log-dir>/<agent>-<ts>.stream` (mode 600) and prints `# live: <path>` on stderr at start; stdout is still only the final report. `opsx-runner.sh status [<agent>] [--lines N]` summarizes it: state (running, finished, silent for more than 300 s, or ended without a result), assistant turns, tool calls, seconds since the last event and the last events. `status` ends its summary with a `verdict:` line (finished, WORKING, SLOW, STUCK, WAITING, or ended without a result): report that line as it is. Call an agent stuck only when the verdict says STUCK, which means no event at all for `stall_timeout` seconds; a test that keeps failing, retries, and long debugging while events flow are WORKING, and a command repeated six or more times in a row is only flagged as a possible loop. A dispatcher runs it once when the user asks how the stage is going, or when a stage has run 15 minutes without a completion notification, and then keeps waiting; it never polls in a loop. Needs `jq`; `stream: false` under `opsx.runner` (or no `jq`) returns to plain text output and no live file.
- **Report lint (optional, reviewer and security).** With `report_lint.reviewer: true` (or `security`) under `opsx.runner`, the runner checks the report with `opsx-report-lint.sh` and ends with exit 4 and `lint:` lines on stderr when findings lack an existing `path:line`, a numbered "Dispatcher notes" item has no `NOTE <n>: DEFECT | NOT A DEFECT | UNCLEAR - path:line - reason` answer, PASS sits next to a P0/P1 (or FAIL has none), or the `READ:` line lists fewer than `report_lint.min_read` (default 5) files the stream shows were opened. Number the dispatcher notes in the brief (`1. ...`) so each can be answered, scope one review per capability or file group, and rerun once with the lint lines appended to the brief; a second rejection is recorded and the stage marked fail.
- **Advisor (optional, external agents only).** With `advisor.enabled: true` under `opsx.runner` (keys `max_calls` default 3, `timeout` default 300, `agents.<agent>: false` to switch one agent off; the advisor model is chosen per agent like the sub-agent models: `opsx-runner.sh agent <agent> --advisor-model <m>` > `advisor.agent_models.<agent>` > `advisor.model` > `advisor.<agent>` in `models.conf` (user file over the shipped one) > `fable`, all five agents shipping `fable`), every external agent gets `<skills>/opsx-run/opsx-advisor.sh "<question>" [--file <path>]...` and the runner appends the rule for using it to the brief: ask after two failed attempts at the same problem, or before deciding a spec scenario is a production bug rather than a test bug. The advisor is a tool-less, one-turn `claude -p --model <advisor.model>` started in a scratch directory with the private-server environment removed, so it uses the normal Claude login; it sees only the question and `--file` paths inside the agent's working directory (secret-looking files and `.git` refused, sizes capped, credential-looking strings redacted) and never edits anything. When the budget is used up or the call fails it tells the agent to decide on its own. Inline agents never get it. The runner prints `# advisor: N of M calls used` and `status` shows the running count; `doctor --ping` also pings the advisor. Quote the call count when reporting a stage.
- **Models of external agents** come from `models` and `agent_models`; `--<agent>-model` flags and the `models` output do not apply to them, so leave them out of the `<MODELS block>`.
- The runner needs the `claude` CLI on PATH, but the dispatcher window itself may be any supported CLI (it only runs a Bash command). Codex and Gemini windows that apply the change themselves ignore the runner.
- The credential is referenced, never stored: the runner reads it at run time, never prints it, never writes it to a file or puts it on a command line, and drops the caller's own `ANTHROPIC_API_KEY` from the child so it is not sent to the endpoint.

## Prompt templates

On **Claude Code**, **Cursor CLI**, and **OpenCode**, every **window** prompt is a **dispatcher**: it must hand work to subagents, not implement in the window itself. **`/goal` lives in that dispatcher window**, and only for `apply --validate`. **You (the caller) never CreateGoal and never wait** — dispatch and return so the user can keep working here. Plain `apply` does not create a goal and does not run review, security, or QA. **`/loop` is a timer — do not use it** (not in this session, not in the window). **Codex CLI** and **Gemini CLI** spawn-by-name is unreliable; those windows still do the work themselves on `opsx/<change>`.

| Host | How to run ops-applier / ops-eval / ops-reviewer / ops-security / ops-qa |
|---|---|
| **Claude Code** | Agent tool with `subagent_type: "ops-applier"`, `"ops-eval"`, `"ops-reviewer"`, `"ops-security"`, or `"ops-qa"` (`~/.claude/agents/opsx-*.md`) |
| **Cursor CLI** | Task tool with `subagent_type: "ops-applier"`, `"ops-eval"`, `"ops-reviewer"`, `"ops-security"`, or `"ops-qa"`. Project agents only: `<cwd>/.cursor/agents/` (`ensure` symlinks them). |
| **OpenCode** | Task or `@ops-applier` / `@ops-eval` / `@ops-reviewer` / `@ops-security` / `@ops-qa` (`~/.config/opencode/agents/` and `<cwd>/.opencode/agents/`). |
| **Codex CLI** | Do the work in the window on `opsx/<change>` (`~/.codex/agents/ops-*.toml`). For eval, follow `~/.codex/agents/ops-eval.toml` inline and still never read the applier's output as expected behaviour. |
| **Gemini CLI** | Do the work in the window on `opsx/<change>` (`~/.gemini/agents/opsx-*.md`; `ensure` links into `<cwd>/.gemini/agents/`). For eval, follow `opsx-eval.md` inline. |

### `apply --validate` — `/goal` in the **window** (caller is not blocked)

When the user passes `--validate` (with `apply` or as the default action's flag):

1. **You (the `/opsx-run` caller)** only `ensure` the **validate** window prompt below, plus `--goal-file <scratchpad>/opsx-<change>-validate.goal.txt` holding the **goal** below. Then report the window and **stop**. Do not CreateGoal. Do not UpdateGoal. Do not poll `status`. Do not wait for apply or QA. This session must stay free for other work.
2. **The opsx-run window** (the dispatcher that spawns ops-applier / ops-eval / ops-reviewer / ops-security / ops-qa) owns `/goal` and the apply → eval → review → security → qa → fix loop. Put that in the window prompt; never run it here.
3. **Claude Code has no `CreateGoal`/`UpdateGoal` tools** — a goal is the `/goal <condition>` slash command, which a model cannot call. With `--goal-file` on a Claude window, `ensure` makes the window's first input `/goal <goal> Dispatcher steps: read <prompt file> first and follow it.` (a new window launches with it; a reused one gets it typed), so the goal is set and the turn starts on the dispatcher steps. Claude Code's evaluator re-checks the goal at every stop until it holds. The condition is capped at 4000 characters (`ensure` refuses longer). Other CLIs ignore `--goal-file` and get the prompt as before.
4. Never `/loop` (timer) in this session or in the window. The window drives continuation by calling subagents with `run_in_background: false` (or equivalent) so *it* blocks, not you. The one sanctioned background subagent is `/opsx-pr`'s **ops-pr-monitor** on Claude Code: a change window that also maintains a PR (`@opsx_pr`) starts it with `run_in_background: true` to wait for PR events and stays idle in between, as the maintain prompt from `pr.sh` says. The gate subagents above always run in the foreground.

### Window prompts

**goal** (the `--goal-file` for `apply --validate`; one paragraph, well under 4000 characters, with the fail exit so a failed apply does not loop forever)

> OpenSpec change `<change>` is applied on `opsx/<change>`; ops-eval, ops-reviewer, ops-security and ops-qa have each printed `VERDICT: PASS` or `SKIP` with no leftover P0/P1 FINDINGS, and the window is marked done. Also met if apply failed or reported BLOCKED and the window was marked fail with the reason printed.

Add any extra completion step the change requires (e.g. "PR #13 is updated from the final branch") to the goal too.

**validate** (`apply --validate` — dispatcher owns `/goal`)

> You are the dispatcher for OpenSpec change `<change>` in `<cwd>`. Stay in this window. Do NOT implement product code yourself (Claude/Cursor/OpenCode).
> Before you ask the user a question, run `opsx-window.sh mark <change> ask` (title `ox ?change`, plus a decision push to the user's phone when notifications are set up), then ask.
> Goal (Claude Code: already set with `/goal` before this prompt — do not look for `CreateGoal`; Cursor/Codex/OpenCode/Gemini: call `CreateGoal` **once in this window** (not the parent) if your host has goal tools): Apply OpenSpec change `<change>` on `opsx/<change>`, then ops-eval, ops-reviewer, ops-security, and ops-qa each `VERDICT: PASS` or `SKIP` with no leftover P0/P1 FINDINGS. Ops-applier implements; eval/reviewer/security/qa only verify (ops-eval writes only `evals/`). Without goal tools, keep that as this window's objective.
> Then loop in this window (never `/loop` timer):
> <MODELS block — for all five agents>
> 1. Delegate apply to **ops-applier** only (`subagent_type: "ops-applier"` / `@ops-applier`, `run_in_background: false`, model only as the models block says). Codex/Gemini: apply yourself on `opsx/<change>` / `../wt-<change>`.
> 2. If apply failed, `UpdateGoal` incomplete (hosts with goal tools), `opsx-window.sh mark <change> fail`, stop.
> 3. Delegate eval to **ops-eval** only (`subagent_type: "ops-eval"` / `@ops-eval`, `run_in_background: false`). Pass only: change name, `opsx/<change>` / `../wt-<change>`, and any `DISPUTE` lines from the last eval-fix round. **Never pass the applier's report.** Print `VERDICT:` and FINDINGS. Codex/Gemini: run eval yourself per the ops-eval agent file, deriving expectations from the specs only.
> 4. Eval `FAIL` → delegate **ops-applier** to fix eval FINDINGS **verbatim** (keep F1, F2, …) **without touching `evals/`**; it may answer `DISPUTE F<n>: <reason>` instead. Then go to step 3 with those disputes. Eval `PASS` or `SKIP` → step 5.
> 5. Delegate review to **ops-reviewer** only (`run_in_background: false`). Print `VERDICT:` and FINDINGS in this pane. Codex/Gemini: run review yourself.
> 6. Review `FAIL` → delegate **ops-applier** to fix review FINDINGS **verbatim** (keep F1, F2, …), then go to step 5. Review `PASS` or `SKIP` → step 7.
> 7. Delegate security to **ops-security** only (`run_in_background: false`). Print `VERDICT:` and FINDINGS. Codex/Gemini: run security yourself.
> 8. Security `FAIL` → delegate **ops-applier** to fix security FINDINGS **verbatim**, then go to step 7. Security `PASS` or `SKIP` → step 9.
> 9. Before QA, run `<skills>/opsx-run/opsx-preview.sh up <change>` from `<cwd>`, then on exit 0 `<skills>/opsx-run/opsx-preview.sh share <change> --for ops-qa --ttl 1d`. On exit 0 of both pass the share command's last stdout line (a share link) to ops-qa as `PREVIEW_URL` (open it first and keep the same browser context so its login cookie applies; do not start a server). Otherwise pass `PREVIEW_URL: none — <reason from its output>` and let ops-qa start the app as before. Then delegate QA to **ops-qa** only (`run_in_background: false`). Codex/Gemini: same, then run QA yourself against that URL. Print `VERDICT:` and FINDINGS. Leave the preview running.
> 10. QA `PASS` or `SKIP` → `UpdateGoal` complete (hosts with goal tools), `mark <change> done`, stop.
> 11. QA `FAIL` → keep the goal active. Delegate **ops-applier** to fix QA FINDINGS **verbatim**. Then go to step 9.
> Stop after marking. Do not return work to the parent session.

**apply** (no eval, review, security, or QA)

> You are the dispatcher for OpenSpec change `<change>` in `<cwd>`.
> Before you ask the user a question, run `opsx-window.sh mark <change> ask` (title `ox ?change`, plus a decision push to the user's phone when notifications are set up), then ask.
> Do NOT implement in this window yourself (Claude/Cursor/OpenCode). Delegate ALL implementation to **ops-applier**. Do **not** run ops-eval, ops-reviewer, ops-security, or ops-qa.
> <MODELS block — ops-applier only>
> Claude Code: Agent `subagent_type: "ops-applier"`, `run_in_background: false` (model only as the models block says).
> Cursor CLI: Task `subagent_type: "ops-applier"` (`.cursor/agents/opsx-applier.md` must exist).
> OpenCode: Task or `@ops-applier`.
> Codex CLI / Gemini CLI: apply yourself on `opsx/<change>` / `../wt-<change>`.
> Task: apply OpenSpec change `<change>` — read `openspec/changes/<change>/`, `openspec instructions apply --change "<change>" --json`, tick tasks.md, report files, branch, pass/fail.
> Then `opsx-window.sh mark <change> done` or `fail`. Stop after marking.

**eval** (ops-eval once — the caller may send eval-fix next)

> You are the dispatcher for OpenSpec change `<change>` in `<cwd>`.
> Before you ask the user a question, run `opsx-window.sh mark <change> ask` (title `ox ?change`, plus a decision push to the user's phone when notifications are set up), then ask.
> Do NOT implement product code. Do not re-apply the whole change unless the worktree is missing.
> <MODELS block — ops-eval only>
> Delegate to **ops-eval** only (`subagent_type: "ops-eval"` / `@ops-eval`). Codex/Gemini: run the eval yourself per the ops-eval agent file (`~/.codex/agents/ops-eval.toml` / `~/.gemini/agents/opsx-eval.md`), deriving expected behaviour from the spec scenarios only.
> Pass only: change name, `opsx/<change>` / `../wt-<change>`, `agentic: yes` (only for `eval --agentic`), and these disputes (omit if none):
> <DISPUTE lines pasted by the caller, verbatim>
> Do **not** pass the applier's report, commit messages or tests as expected behaviour.
> Print `VERDICT: PASS|FAIL|SKIP`, SCORE, FINDINGS and CHECKS_CHANGED. Do not spawn ops-applier.
> Then `opsx-window.sh mark <change> done` on PASS/SKIP or `fail` on FAIL. Stop after marking.

**eval-fix** (caller sends this after eval FAIL)

> You are the dispatcher for OpenSpec change `<change>` in `<cwd>`.
> Before you ask the user a question, run `opsx-window.sh mark <change> ask` (title `ox ?change`, plus a decision push to the user's phone when notifications are set up), then ask.
> Do NOT implement in this window yourself. Delegate to **ops-applier** only.
> <MODELS block — ops-applier only>
> Fix these ops-eval FINDINGS **verbatim** (keep F1, F2, …) in the same `opsx/<change>` worktree. Fix product code only: **do not create, edit or delete anything under `evals/`**. If a finding comes from a broken check, change nothing for it and report `DISPUTE F<n>: <reason>` instead. Do not reopen unrelated tasks.
> <FINDINGS pasted by the caller>
> Print the applier's DISPUTE lines (if any) so the next `/opsx-run <change> eval` can pass them on.
> Then `opsx-window.sh mark <change> done` or `fail`. Stop after marking.

**review** (ops-reviewer once — the caller may send review-fix next)

> You are the dispatcher for OpenSpec change `<change>` in `<cwd>`.
> Before you ask the user a question, run `opsx-window.sh mark <change> ask` (title `ox ?change`, plus a decision push to the user's phone when notifications are set up), then ask.
> Do NOT implement product code. Do not re-apply the whole change unless the worktree is missing.
> <MODELS block — ops-reviewer only>
> Delegate to **ops-reviewer** only (`subagent_type: "ops-reviewer"` / `@ops-reviewer`). Codex/Gemini: run the implementation review yourself.
> Pass: change name, `opsx/<change>` / `../wt-<change>`, files the applier changed if known.
> Extra notes from the user (omit this block if they sent none):
> <quoted text after `review`, verbatim>
> Print `VERDICT: PASS|FAIL|SKIP` and FINDINGS. Do not spawn ops-applier.
> Then `opsx-window.sh mark <change> done` on PASS/SKIP or `fail` on FAIL. Stop after marking.

**security** (ops-security once — the caller may send security-fix next)

> You are the dispatcher for OpenSpec change `<change>` in `<cwd>`.
> Before you ask the user a question, run `opsx-window.sh mark <change> ask` (title `ox ?change`, plus a decision push to the user's phone when notifications are set up), then ask.
> Do NOT implement product code. Do not re-apply the whole change unless the worktree is missing.
> <MODELS block — ops-security only>
> Delegate to **ops-security** only (`subagent_type: "ops-security"` / `@ops-security`). Codex/Gemini: run the security review yourself.
> Pass: change name, `opsx/<change>` / `../wt-<change>`, files the applier changed if known.
> Extra notes from the user (omit this block if they sent none):
> <quoted text after `security`, verbatim>
> Print `VERDICT: PASS|FAIL|SKIP` and FINDINGS. Do not spawn ops-applier.
> Then `opsx-window.sh mark <change> done` on PASS/SKIP or `fail` on FAIL. Stop after marking.

**review-fix** (caller sends this after review FAIL)

> You are the dispatcher for OpenSpec change `<change>` in `<cwd>`.
> Before you ask the user a question, run `opsx-window.sh mark <change> ask` (title `ox ?change`, plus a decision push to the user's phone when notifications are set up), then ask.
> Do NOT implement in this window yourself. Delegate to **ops-applier** only.
> <MODELS block — ops-applier only>
> Fix these ops-reviewer FINDINGS **verbatim** (keep F1, F2, …) in the same `opsx/<change>` worktree. Do not reopen unrelated tasks.
> <FINDINGS pasted by the caller>
> Then `opsx-window.sh mark <change> done` or `fail`. Stop after marking.

**security-fix** (caller sends this after security FAIL)

> You are the dispatcher for OpenSpec change `<change>` in `<cwd>`.
> Before you ask the user a question, run `opsx-window.sh mark <change> ask` (title `ox ?change`, plus a decision push to the user's phone when notifications are set up), then ask.
> Do NOT implement in this window yourself. Delegate to **ops-applier** only.
> <MODELS block — ops-applier only>
> Fix these ops-security FINDINGS **verbatim** (keep F1, F2, …) in the same `opsx/<change>` worktree. Do not reopen unrelated tasks.
> <FINDINGS pasted by the caller>
> Then `opsx-window.sh mark <change> done` or `fail`. Stop after marking.

**qa** (ops-qa once — the caller may send qa-fix next)

> You are the dispatcher for OpenSpec change `<change>` in `<cwd>`.
> Before you ask the user a question, run `opsx-window.sh mark <change> ask` (title `ox ?change`, plus a decision push to the user's phone when notifications are set up), then ask.
> Do NOT implement product code. Do not re-apply the whole change unless the worktree is missing.
> First run `<skills>/opsx-run/opsx-preview.sh up <change>` from `<cwd>`, then on exit 0 `<skills>/opsx-run/opsx-preview.sh share <change> --for ops-qa --ttl 1d`. On exit 0 of both pass the share command's last stdout line (a share link) to ops-qa as `PREVIEW_URL` (open it first and keep the same browser context so its login cookie applies; do not start a server). Otherwise pass `PREVIEW_URL: none — <reason from its output>` and let ops-qa start the app as before. Leave the preview running.
> <MODELS block — ops-qa only>
> Delegate to **ops-qa** only (`subagent_type: "ops-qa"` / `@ops-qa`). Codex/Gemini: run the QA checks yourself, against `PREVIEW_URL` when you have one.
> Pass: change name, `opsx/<change>` / `../wt-<change>`, `PREVIEW_URL` (or the reason there is none), how to run the app if known. Use browser-use MCP when user-facing.
> Extra notes from the user (omit this block if they sent none):
> <quoted text after `qa`, verbatim>
> Print `VERDICT: PASS|FAIL|SKIP` and FINDINGS. Do not spawn ops-applier.
> If MCP is missing and the change is user-facing, run browser MCP in this window.
> Then `opsx-window.sh mark <change> done` on PASS/SKIP or `fail` on FAIL. Stop after marking.

**qa-fix** (caller sends this after QA FAIL)

> You are the dispatcher for OpenSpec change `<change>` in `<cwd>`.
> Before you ask the user a question, run `opsx-window.sh mark <change> ask` (title `ox ?change`, plus a decision push to the user's phone when notifications are set up), then ask.
> Do NOT implement in this window yourself. Delegate to **ops-applier** only.
> <MODELS block — ops-applier only>
> Fix these ops-qa FINDINGS **verbatim** (keep F1, F2, …) in the same `opsx/<change>` worktree. Do not reopen unrelated tasks.
> <FINDINGS pasted by the caller>
> Then `opsx-window.sh mark <change> done` or `fail`. Stop after marking.

**archive**

> You are the dispatcher for OpenSpec change `<change>` in `<cwd>`.
> Before you ask the user a question, run `opsx-window.sh mark <change> ask` (title `ox ?change`, plus a decision push to the user's phone when notifications are set up), then ask.
> <MODELS block — ops-applier only>
> Delegate to the ops-applier subagent. Claude Code: Agent `subagent_type: "ops-applier"`. Cursor CLI: Task `subagent_type: "ops-applier"` (project `.cursor/agents/opsx-applier.md` must exist). OpenCode: Task/`@ops-applier`. Codex CLI / Gemini CLI: do it yourself in this window. Do NOT delegate to anything else.
> Task: archive OpenSpec change `<change>`. Confirm every task in `openspec/changes/<change>/tasks.md` is checked and `openspec validate "<change>" --strict` passes, then run `openspec archive "<change>" -y` and report what moved and any spec updates.
> When done, summarize the report, then `opsx-window.sh mark <change> done` (or `fail`). Stop after marking.

**verify-fix** (only sent when the inline gate fails)

> Verification of OpenSpec change `<change>` failed. `openspec validate "<change>" --strict` reported: `<errors verbatim>`.
> Before you ask the user a question, run `opsx-window.sh mark <change> ask` (title `ox ?change`, plus a decision push to the user's phone when notifications are set up), then ask.
> <MODELS block — ops-applier only>
> Delegate the fix to the ops-applier subagent (Claude: Agent / Cursor: Task / OpenCode: Task or `@ops-applier`). Codex CLI / Gemini CLI: fix it yourself in this window. After it is fixed, re-run `openspec validate "<change>" --strict` and `openspec status --change "<change>" --json` and report the result. Then `opsx-window.sh mark <change> done` (or `fail`).

`<MODELS block — …>` in the prompts is the per-agent models block from **Per-agent models** above, limited to the agents that prompt spawns (always with the retry rule). Drop it for Codex/Gemini windows.

`<RUNNER block>` in the prompts is the block from **External agent runner** above; drop it when `plan` lists no external agent. It replaces the Agent/Task delegation for those agents only.

`<skills>` in the prompts is the skills dir this skill was loaded from (e.g. `~/.claude/skills`); substitute the absolute path when writing the prompt file.

On Claude/Cursor/OpenCode, **"Do NOT do the work yourself"** in the window is load-bearing. On **Codex** and **Gemini** the window does the work; isolation is tmux + `opsx/<change>`. Exception on Cursor: if ops-qa cannot see MCP, **browser-use** stays in that window.

## Reporting back

After every invocation, tell the user:

- the window name and whether it was **created** or **reused**,
- **if a session was created** (running from outside tmux): its name and `tmux attach -t <session>`,
- what was dispatched (or, for `verify`, the inline gate result),
- how to jump to it: `tmux select-window -t <session>:<change>` (or the title `ox ·change` / `ox …change` — lookup still uses the change name).

Never wait on or poll the window — including `apply --validate`. That flag's `/goal` and eval → review → security → qa loop run **inside the change window**. Use `/opsx-run <change> status` later if the user asks. The window title shows work state: `ox ·change` (idle/done, mint on dark), `ox …change` (busy, amber on dark), `ox ✗change` (fail, rose on dark). Busy auto-clears to idle after pane silence if the agent never marks.

## Merging a change

`~/.claude/skills/opsx-run/opsx-merge.sh <change> [options]` merges the change branch into a target and **stops**. No archive, no branch/worktree delete, no window close. **Review and security PASS are not required** — only git merge gates apply.

```
opsx-merge.sh <change> [--into <branch>] [--branch <name>] [--stay] [--dry-run]
```

- Default target is `main`, else `master`. Override with `--into`.
- Runs **inline in this session**. **It never pushes.**
- Gates: clean working tree (or auto-stash — see land) → change branch found → its worktree (if any) is clean → branch is ahead of target. Already merged (nothing the target is missing) exits **2** with `ALREADY_MERGED` — report it; there is nothing else for `merge` to do. For land, that same case asks about `--skip-merge` instead.
- Branch discovery matches `land`: `--branch`, else `opsx/<change>`, `feat/<change>`, `feature/<change>`, `<change>`, else a single fuzzy match.
- On conflict: abort, restore the starting branch, print the conflicting paths. Then `/opsx-run <change> merge` again (or land).
- `--stay` leaves HEAD on the target (used by `land` so archive runs on the merged tree). Without it, HEAD returns to the branch you started on.

## Landing a change

`~/.claude/skills/opsx-run/opsx-land.sh <change> [options]` finishes a change: **OpenSpec gates → `opsx-merge.sh --stay` → `openspec archive` → commit → remove worktree → delete branch → close window.**

```
opsx-land.sh <change> [--into <branch>] [--branch <name>] [--skip-specs]
             [--skip-merge] [--force-tasks] [--eval] [--skip-eval] [--no-close]
             [--keep-branch] [--keep-worktree] [--dry-run]
```

- Runs **inline in this session**, never dispatched to the window — a window cannot close itself while still running the merge.
- **It never pushes.** Relay the `git push origin <branch>` line it prints; do not run it unless the user asks.
- **Confirm with AskUserQuestion before the first real run** — it writes a merge commit, deletes a branch and kills a live session. Offer `--dry-run` if the user seems unsure. Skip the confirmation when the user's message already spells out the intent ("land add-auth into develop"). `merge` alone is lighter; still confirm once if the user has not named the target.
- OpenSpec gates, in order: change dir exists → `validate --strict` → all artifacts present → **every task in tasks.md checked** (bypass with `--force-tasks`). **Review and security PASS are not required** — `land` never checks ops-reviewer or ops-security verdicts. Git merge gates are those of `opsx-merge.sh`, except a dirty **main working tree**: land auto-stashes it (`git stash push -u`) before merge/archive/cleanup and restores it on EXIT (success, ALREADY_MERGED exit 2, or failure). A dirty change-branch **worktree** still blocks until those files are committed. Report *which* gate failed and stop; do not dispatch work to fix it unless asked.
- **Already merged:** if `opsx-land.sh` prints `ALREADY_MERGED` and exits 2, the change branch has no commits the target is missing. **AskUserQuestion immediately** — do not stop at "run archive by hand":
  - Prompt: `<branch> is already in <target> (tip <sha>). Skip the merge and continue with archive, worktree/branch cleanup, and window close?`
  - Options: **Skip merge and finish cleanup** / **Stop**
  - On skip: re-run `opsx-land.sh <change> --skip-merge` with the same `--into` / `--branch` / `--force-tasks` / … flags. `--skip-merge` checks out the target and runs archive + cleanup only; it refuses if the branch still has unmerged commits.
  - On stop: leave the change as-is.
- **Eval regression gate.** Off by default: plain `land` runs no evals and, when `evals/` exists, prints one `eval gate off (pass --eval to run the regression gate)` line (say so when relaying). `--eval` turns it on: when the target or the change branch has `evals/`, land runs `opsx-eval.sh --all --json` (L1 + L2 only, never `--agentic`) on the target in a temporary worktree (**baseline**), merges, then runs it again on the merged result (**current**). A check that PASSed on the baseline and FAILs on the merged result **blocks**: land prints `EVAL_REGRESSION` and the regressed checks, resets the target to its pre-merge commit, archives nothing, and exits non-zero — relay the regressions and suggest `/opsx-run <change> "fix the eval regression in <check>"` or `/opsx-run <change> eval`. Other FAIL / UNVERIFIABLE / MISSING results only **warn**. No `evals/` → skipped silently, with or without `--eval`. `--skip-eval` is accepted as a no-op and prints a note that the gate is already off (with `--eval` too, `--eval` wins). `--dry-run` prints the off line, or with `--eval` the `would run:` line. `--skip-merge` skips it too (no pre-merge baseline). ops-eval / ops-reviewer / ops-security verdicts are still never required.
- Branch discovery is the same as `merge`.
- On merge conflict `opsx-merge.sh` aborts and restores; the fix is a normal window instruction: `/opsx-run <change> "resolve the conflicts merging <branch> into <target>"`.

## Closing windows

`close` kills the window and the agent session running in it, ending any work that session still had in flight. Worktrees, commits and files already written survive on disk. Say this plainly before a `close-all`, and confirm it with **AskUserQuestion**; a single named `close` is unambiguous enough to just do.

- `--all` only touches windows this script created — they carry an `@opsx_change` tmux option. The user's own windows in the same session are never closed. Windows created before tagging existed aren't matched either; close those by name.
- The script refuses to close the window the caller is *in* unless `--force` is passed, so a `close-all` from inside a change window can't kill the caller mid-command. Relay the `# skipped …` line when it appears.
- Closing the last window in a session destroys the session — the script says so. Pass `--keep-session` to park a plain shell window and keep it alive.
- If the user asks to close a change that has no window, say so; it is not an error worth escalating.
- `close` stops the change's preview and `close-all` stops every preview in the project (through `opsx-preview.sh stop`, before any window is killed), then removes the change's dev and preview containers (`close-all`: every opsx container of the project) through `opsx-dev.sh --rm` when `docker` is on PATH. A missing or failing preview, or a missing `docker`, never makes the close fail. A QA preview is left running on purpose so the user can open what QA saw; `close`/`land` clean it up.
- Free-form text and verify-fix must **not** fail with "run apply first". `send` now creates the window when it is missing (same as `ensure`). Recreate and deliver the instruction in one step.

## Notes

- **Dev container (`opsx dev`).** When a checkout has `.opsx/dev.yaml` (written by `opsx init`), its toolchain runs in a per-checkout Docker container, never on the host: `opsx dev <cmd> [args]` (exit status is the command's; a TTY only when stdin and stdout are terminals), `opsx dev --shell`, `opsx dev --status`, `opsx dev --rm [--all]` (volumes kept). Code: `~/.claude/skills/opsx-run/opsx-dev.sh`, dispatched by the `opsx` launcher. Keys: `image:` or `dockerfile:` (exactly one; a Dockerfile is built with the checkout root as context and tagged `opsx-dev/<project>:<hash>`), `setup:` (repeatable, once at creation, as the user in the checkout root), `cache:` (repeatable absolute paths on named volumes). The container is `opsx-dev-<project>-<name>` (`<name>` = `<change>` for an `opsx/<change>` worktree, `main` for the main checkout, else the worktree folder), created on first use with host networking, the checkout and the main `.git` mounted at their own paths, your uid:gid and `HOME=/opsx-home` on a per-project volume; a changed `dev.yaml` or Dockerfile recreates it. Previews of such a checkout run `install`/`cmd` in `opsx-dev-<project>-<name>-preview`, removed by `stop`. `close`, `close-all` and `land` remove the containers. Assumes a Linux host with Docker (host networking). Agent prompts need nothing extra: the agent definitions tell agents to use `opsx dev` when `.opsx/dev.yaml` exists.
- New windows launch with permission bypass so they never stall on a prompt while unattended: `claude --permission-mode bypassPermissions`, `agent --force --approve-mcps --trust` (Cursor CLI on Linux), `codex --dangerously-bypass-approvals-and-sandbox` (Codex CLI), `opencode --auto --prompt …` (OpenCode), or `gemini --approval-mode=yolo --skip-trust -i …` (Gemini CLI). `--approve-mcps` / `--auto` / YOLO load MCP tools in the tmux window where the host supports them. `./install.sh` writes the **browser-use** MCP server into Gemini (`~/.gemini/settings.json`), Codex (`~/.codex/config.toml`), and OpenCode (`~/.config/opencode/opencode.json{,c}`) using `uvx --from browser-use[cli] browser-use --mcp`. Cursor already reads `~/.cursor/mcp.json`.
- **Codex CLI** loads this skill from `~/.agents/skills/opsx-run/` (and `$CODEX_HOME/skills/opsx-run`). Restart Codex after install. Windows launch unattended; a Codex dispatcher window applies the change itself in an `opsx/<change>` worktree; `ops-applier` is also installed as `~/.codex/agents/ops-applier.toml`.
- **OpenCode** loads this skill from `~/.config/opencode/skills/opsx-run/` (and also reads `~/.claude/skills` / `~/.agents/skills`). Restart OpenCode after install. Windows launch as `opencode --auto --prompt …` (`-m provider/model` from config when detected). `ops-applier` is `~/.config/opencode/agents/ops-applier.md`; `ensure` also links it into `<project>/.opencode/agents/`. Dispatcher windows use Task or `@ops-applier`.
- **Gemini CLI** loads this skill from `~/.gemini/skills/opsx-run/` (and `~/.agents/skills`). Restart Gemini after install. Windows launch as `gemini --approval-mode=yolo --skip-trust -i …` (`-m` from `$GEMINI_MODEL` or `~/.gemini/settings.json`). Agents live in `~/.gemini/agents/`; `ensure` links them into `<project>/.gemini/agents/`. A Gemini window applies the change itself in `opsx/<change>`.
- Forward `--agent-cli` and `--model` from the user's `/opsx-run` message to `opsx-window.sh ensure` when they name them; otherwise `detect-cli` / `detect-model`. Forward `--applier-model` / `--eval-model` / `--reviewer-model` / `--security-model` / `--qa-model` to `models`, `ensure` and `send` as given.
- `ops-applier` / `ops-eval` / `ops-reviewer` / `ops-security` / `ops-qa` — Claude Code: `~/.claude/agents/opsx-*.md`. Cursor CLI: `~/.cursor/agents/` plus **`ensure` links into `<project>/.cursor/agents/`**. OpenCode: `~/.config/opencode/agents/` plus project `.opencode/agents/`. Codex: `~/.codex/agents/ops-*.toml`. Gemini: `~/.gemini/agents/opsx-*.md` plus project `.gemini/agents/`. Plain **apply** only runs ops-applier (no eval, review, security, or QA). **`apply --validate`**: the **opsx-run window** gets its goal (`--goal-file` → `/goal` on Claude Code, `CreateGoal` where a host has goal tools) and loops apply → eval → review → security → qa → fix; this calling session only `ensure`s that prompt and returns. Standalone **eval** / **review** / **security** / **qa** (and `review "..."` / `security "..."` / `qa "..."`) are one-shot with no auto-fix. Applier drives `openspec` and never edits `evals/`. ops-eval writes only `evals/` (its own `eval: <change>` commit); reviewer/security/qa are read-only gates. OpenSpec `/opsx:*` commands are installed globally by `./install.sh`.
- Window names are `ox ·change` / `ox …change` / `ox ✗change` with muted mint / amber / rose on a dark bar, plus a dark pane. Idle is never tmux default. `done` maps to idle so the window stays reusable. Busy windows that go silent (~40s) fall back to idle if the agent forgot `mark done`. Lookups use `@opsx_change`, not the display title.
