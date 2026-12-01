# tmux-opsx

My personal development harness for agent CLIs. It runs [OpenSpec](https://github.com/Fission-AI/OpenSpec) changes in Claude Code, Cursor CLI, Codex CLI, OpenCode, or Gemini CLI without blocking your session, checks them with eval, review, security and QA gates, and gives every CLI the same memory — all wired in by one installer.

```
 your dev harness
 ├── setup        opsx init · /opsx-init: OpenSpec, config context, graphify ignore, .opsx/dev.yaml per repo
 │                opsx dev: the repo's toolchain in a per-checkout Docker container, nothing installed on the host
 ├── workflow     /opsx-run: change → window → apply → gates → merge/land
 │                /opsx-review: PR ↔ ticket → review change (ticket ACs + project spec) → /opsx-run --validate
 │                /opsx-pr: one PR → goal window that rebases, restacks, fixes comments and CI until someone merges it
 │                /opsx-task: ticket · file · text → its own named tmux session + conversation that describes, then explores it
 │                /opsx-answer · /opsx-challenge · /opsx-settle: open questions / decisions → read-only ops-researcher subagents → validated, cited verdicts
 │                /opsx-plan: a task → budgeted research + approved ops-spike proofs of concept → .opsx/plans/<name>.md + a plan page, checked against every criterion → /opsx:propose
 │                /opsx-spike: one question → one approved ops-spike proof of concept, inline, no plan → verdict + evidence in .opsx/plans/<name>/spikes/s1/
 ├── gates        ops-eval · ops-reviewer · ops-security · ops-qa
 ├── research     ops-researcher: read-only (read + web tools only), returns a VERDICT line and cited evidence
 ├── context      memory · fork · learn: procedures an agent worked out → project skills in .opsx/skills/, seen by every CLI
 │                /explain: a topic → a designed, diagrammed web page with labelled blocks, written by a fork, a local file (served by /expose only on /explain serve)
 │                opsx sessions: after a reboot, each Claude Code pane resumes its conversation, harness windows get their tags back and continue
 ├── sharing      /expose: local port or directory → https://<name>--<project>.<domain> behind a login, share links for clients (opt-in)
 │                /opsx-run <change> preview: a change's app → https://<change>--<project>.<domain>
 ├── notify       opsx-notify.sh: decision needed / finished → a push to your phone through the OpenBot app (relay agent `opsx`),
 │                answered with an option or typed text, typed back into the asking pane; opsx-guide teaches OpenBot agents tmux-opsx
 └── portability  install.sh → Claude Code · Cursor CLI · Codex CLI · OpenCode · Gemini CLI
```

**One change = one tmux window, named after the change.** `/opsx-run add-auth` opens a window called `add-auth` running an agent session (Claude Code, Cursor CLI — the `agent` command on Linux —, Codex CLI, OpenCode, or Gemini CLI). On Claude/Cursor/OpenCode it hands the implementation to the **ops-applier** subagent; a Codex or Gemini window applies the change itself in an isolated git worktree. You keep your prompt. Every later instruction about that change goes back into the same window, so each change keeps one long-lived conversation you can jump into at any time.

Not in tmux? It starts a session named after the project folder for you.

```
┌ tmux session ─────────────────────────────────────────────┐
│ 0:agent*   1:add-auth  2:rate-limiting  3:fix-webhooks    │
│    claude/agent/opencode ─> Task/Agent(ops-applier) ─> worktree │
│    codex/gemini ──────────> (applies directly) ──────> worktree │
└───────────────────────────────────────────────────────────┘

  /opsx-run add-auth ......... window opens, work starts
  /opsx-run add-auth verify .. gates run in your session
  /opsx-run add-auth apply --validate .. apply + eval + review + security + qa; change window /goal until PASS
  /opsx-run add-auth eval ...... one-shot spec eval (evals/ checks per scenario)
  /opsx-run add-auth review .... one-shot implementation review
  /opsx-run add-auth security .. one-shot security review
  /opsx-run add-auth qa ...... one-shot UI/UX QA
  /opsx-run add-auth qa "..." extra notes for ops-qa
  /opsx-run qa "..." ......... same, pick the change if omitted
  /opsx-run add-auth preview . run the change's app, URL (behind a login) via /expose
  /opsx-run add-auth merge ... merge into main (branch/window stay)
  /opsx-run add-auth land .... merge + archive + cleanup, window closes
```

---

## Contents

| Piece | Installs to | What it does |
|---|---|---|
| `opsx` command | `~/.local/bin/opsx` (or `~/bin` when only that is on `PATH`) | `opsx init` sets up the repo you are in (see [Initialising a repo](#initialising-a-repo)); `opsx dev` runs commands in its dev container (see [Dev container](#dev-container-opsx-dev)); dispatches to the installed skill scripts |
| `/opsx-init` skill + `opsx-init.sh` | `~/.claude/skills/opsx-init/` · `~/.cursor/skills/opsx-init/` · `~/.agents/skills/opsx-init/` · `$CODEX_HOME/skills/opsx-init/` · `~/.config/opencode/skills/opsx-init/` · `~/.gemini/skills/opsx-init/` | Runs `opsx init`, then writes the OpenSpec `context:` from the actual repo |
| `/opsx-run` skill | `~/.claude/skills/opsx-run/` · `~/.cursor/skills/opsx-run/` · `~/.agents/skills/opsx-run/` · `$CODEX_HOME/skills/opsx-run/` · `~/.config/opencode/skills/opsx-run/` · `~/.gemini/skills/opsx-run/` | The lifecycle: apply, verify, archive, land, close — one window per change |
| `opsx-window.sh` | `~/.claude/skills/opsx-run/` | All tmux mechanics — session/window lookup, literal-text sends, rename suppression, closing |
| `opsx-merge.sh` | `~/.claude/skills/opsx-run/` | Merge the change branch into a target (default `main`) — no archive or cleanup |
| `opsx-land.sh` | `~/.claude/skills/opsx-run/` | Landing a change — OpenSpec gates, eval regression gate (with `--eval`), then `opsx-merge.sh`, archive, branch/worktree cleanup |
| `opsx-eval.sh` | `~/.claude/skills/opsx-run/` | Runs a repo's saved eval suite (`evals/`) with no LLM — scorecard, coverage, `--json`, regression compare |
| `opsx-coverage.sh` | `~/.claude/skills/opsx-run/` | Diff coverage for ops-reviewer: runs the coverage command from `.opsx/coverage.yaml`, reads the lcov, Cobertura or Go report and checks the coverage of the lines a change added or modified against `min` (see [Quality gates](#quality-gates)) |
| `opsx-sessions.sh` + session restore wiring | `~/.claude/skills/opsx-run/` · `SessionStart` hook in `~/.claude/settings.json` · marked block in `~/.tmux.conf` (`# >>> tmux-opsx session restore >>>`) | Records which Claude Code conversation runs in which tmux pane, snapshots it on every tmux-resurrect save and resumes it after a restore (`opsx sessions`, see [Restoring sessions after a reboot](#restoring-sessions-after-a-reboot)) |
| `opsx-notify.sh` | `~/.claude/skills/opsx-run/` (every opsx-run dir) | The only push sender: reads `~/.config/tmux-opsx/openbot.env`, sends one message to the OpenBot relay agent through the Local scripts API on 127.0.0.1 (`curl -H @<automation>/headers`; Markdown turned into plain text, event ≤500 characters, 5 s timeout, never fails the caller); `mark` / `pr.sh note` events and the Claude Code hooks; `listen` types a valid phone answer (an option or sanitized free text) into the asking pane through `opsx-window.sh`; `info`, `test`, `status` (see [Notifications](#notifications)) |
| `opsx-preview.sh` | `~/.claude/skills/opsx-run/` | Runs a change's app (or the main checkout) from its worktree in a tagged tmux window and publishes it through `/expose` — recipe, port, health wait, stop |
| `ops-applier` subagent | `~/.claude/agents/opsx-applier.md` · `~/.cursor/agents/opsx-applier.md` · `~/.codex/agents/ops-applier.toml` · `~/.config/opencode/agents/ops-applier.md` · `~/.gemini/agents/opsx-applier.md` | Implements the change in an isolated worktree on `opsx/<change>` |
| `ops-eval` subagent | `~/.claude/agents/opsx-eval.md` · `~/.cursor/agents/opsx-eval.md` · `~/.codex/agents/ops-eval.toml` · `~/.config/opencode/agents/ops-eval.md` · `~/.gemini/agents/opsx-eval.md` | Spec eval gate: one executable check per scenario under `evals/`. Runs on `apply --validate` or `/opsx-run <change> eval` |
| `ops-reviewer` subagent | `~/.claude/agents/opsx-reviewer.md` · `~/.cursor/agents/opsx-reviewer.md` · `~/.codex/agents/ops-reviewer.toml` · `~/.config/opencode/agents/ops-reviewer.md` · `~/.gemini/agents/opsx-reviewer.md` | Implementation review gate. Runs on `apply --validate` or `/opsx-run <change> review` |
| `ops-security` subagent | `~/.claude/agents/opsx-security.md` · `~/.cursor/agents/opsx-security.md` · `~/.codex/agents/ops-security.toml` · `~/.config/opencode/agents/ops-security.md` · `~/.gemini/agents/opsx-security.md` | Security review gate. Runs on `apply --validate` or `/opsx-run <change> security` |
| `ops-qa` subagent | `~/.claude/agents/opsx-qa.md` · `~/.cursor/agents/opsx-qa.md` · `~/.codex/agents/ops-qa.toml` · `~/.config/opencode/agents/ops-qa.md` · `~/.gemini/agents/opsx-qa.md` | UI/UX gate. Runs on `apply --validate` (dispatcher window `/goal`) or `/opsx-run <change> qa` / `/opsx-run qa "..."` |
| `ops-pr-monitor` subagent | `~/.claude/agents/opsx-pr-monitor.md` (Claude Code only) | Background PR watcher of an `/opsx-pr` window: runs `pr.sh wait` (Bash only, `claude.pr-monitor = sonnet` in models.conf) so the window stays idle between PR events. A PreToolUse hook (`~/.claude/skills/opsx-pr/monitor-guard.sh`) lets it run nothing but that wait. Skipped by `--skip-pr` |
| `/opsx:*` commands + OpenSpec skills | global Claude / Cursor / Codex / OpenCode / Gemini dirs | OpenSpec propose/apply/archive/explore — installed globally by `./install.sh` |
| `/graphify` skill | `~/.claude/skills/graphify/` · `~/.cursor/skills/graphify/` · `~/.agents/skills/graphify/` · `~/.codex/skills/graphify/` · `~/.config/opencode/skills/graphify/` · `~/.gemini/skills/graphify/` | Graphify knowledge-graph skill — installed globally after the CLI is verified |
| OpenSpec CLI | npm global | `openspec` — the spec/change engine everything is built on |
| Graphify CLI | uv tool / pipx | `graphify` — required for `/graphify` |
| Graphify always-on wiring | `~/.claude/CLAUDE.md` · `~/.gemini/GEMINI.md` (marked block `<!-- tmux-opsx:graphify:start -->` … `:end -->`) · `~/.gemini/settings.json` (`BeforeTool` hook) · `~/.config/opencode/plugins/graphify.js` | Tells each agent to consult the knowledge graph. `graphify install` writes the Gemini/OpenCode parts into the current directory; the installer runs it in a scratch dir and lifts them into the global config so nothing lands in a project checkout |
| `memory` skill | `~/.claude/skills/memory/` · `~/.cursor/skills/memory/` · `~/.agents/skills/memory/` · `~/.codex/skills/memory/` · `~/.config/opencode/skills/memory/` · `~/.gemini/skills/memory/` | Shared cross-agent memory protocol — read/save/update/forget, project tagging, safe concurrent writes |
| Memory instruction block | `CLAUDE.md` (Claude config dir) · `~/.codex/AGENTS.md` · `~/.config/opencode/AGENTS.md` · `~/.gemini/GEMINI.md` | Marked block (`<!-- tmux-opsx:memory:start -->` … `:end -->`) telling each agent to use the shared store |
| Memory store | `~/.agents/memory/` | Plain folder: `MEMORY.md` index + `user/` `feedback/` `project/` `reference/` — created once, never overwritten |
| `learn` skill + `learn.sh` | `~/.claude/skills/learn/` · `~/.cursor/skills/learn/` · `~/.agents/skills/learn/` · `$CODEX_HOME/skills/learn/` · `~/.config/opencode/skills/learn/` · `~/.gemini/skills/learn/` | Save a procedure learned in a project as a project skill in `.opsx/skills/<name>/`, linked as `learned-<name>` for every CLI (see [Learned skills](#learned-skills)) |
| Learn instruction block | same files as the memory block | Marked block (`<!-- tmux-opsx:learn:start -->` … `:end -->`) telling each agent when a procedure deserves a skill |
| `/fork` skill + `fork.sh` | `~/.claude/skills/fork/` · `~/.cursor/skills/fork/` · `~/.agents/skills/fork/` · `$CODEX_HOME/skills/fork/` · `~/.config/opencode/skills/fork/` · `~/.gemini/skills/fork/` | Read-only side-question agent in a tmux pane, briefed with the current context; notify-then-pull results (see [Fork](#fork)) |
| `/explain` skill + `explain.sh` | `~/.claude/skills/explain/` · `~/.cursor/skills/explain/` · `~/.agents/skills/explain/` · `$CODEX_HOME/skills/explain/` · `~/.config/opencode/skills/explain/` · `~/.gemini/skills/explain/` | A fork writes a self-contained web page about a topic, with labelled blocks you refine by name; pages are local files; `/explain serve` publishes the directory through `/expose` (see [Explain](#explain)) |
| `/opsx-review` skill + `opsx-review.sh` | `~/.claude/skills/opsx-review/` · `~/.cursor/skills/opsx-review/` · `~/.agents/skills/opsx-review/` · `$CODEX_HOME/skills/opsx-review/` · `~/.config/opencode/skills/opsx-review/` · `~/.gemini/skills/opsx-review/` | Review a PR against its ticket and the project's requirements as an OpenSpec change run by `/opsx-run --validate`; names the session `<TICKET>-review` (see [Reviewing a pull request](#reviewing-a-pull-request-opsx-review)) |
| `/opsx-pr` skill + `pr.sh` | `~/.claude/skills/opsx-pr/` · `~/.cursor/skills/opsx-pr/` · `~/.agents/skills/opsx-pr/` · `$CODEX_HOME/skills/opsx-pr/` · `~/.config/opencode/skills/opsx-pr/` · `~/.gemini/skills/opsx-pr/` | Keep one PR mergeable from a goal-driven window `pr-<n>` until someone else merges it; asks you in the window (`ox ?pr-<n>`) for the decisions that are yours. State in `~/.local/state/tmux-opsx/pr/` (see [Maintaining a pull request](#maintaining-a-pull-request-opsx-pr)) |
| `/opsx-task` skill + `opsx-task.sh` | `~/.claude/skills/opsx-task/` · `~/.cursor/skills/opsx-task/` · `~/.agents/skills/opsx-task/` · `$CODEX_HOME/skills/opsx-task/` · `~/.config/opencode/skills/opsx-task/` · `~/.gemini/skills/opsx-task/` | One named tmux session and agent conversation per task (ticket, file or text), started with a brief in the repo's git-ignored `.opsx/tasks/` and an explore-first prompt; a second run returns to it or resumes it (see [Working on a task](#working-on-a-task-opsx-task)) |
| `/opsx-answer`, `/opsx-challenge`, `/opsx-settle` skills + `opsx-questions/` (`questions.sh`, `reference.md`, `webfetch-guard.sh`) | `~/.claude/skills/opsx-{questions,answer,challenge,settle}/` · same under `~/.cursor/skills/` · `~/.agents/skills/` · `$CODEX_HOME/skills/` · `~/.config/opencode/skills/` · `~/.gemini/skills/` | Answer open questions, challenge closed decisions, or settle questions in answer/challenge rounds, with read-only research subagents and cited evidence the parent validates; writes nothing until you say so. Runs in the repo's git-ignored `.opsx/questions/` (see [Answering and challenging questions](#answering-and-challenging-questions-opsx-answer)). Skipped by `--skip-questions` |
| `ops-researcher` subagent | `~/.claude/agents/opsx-researcher.md` · `~/.cursor/agents/opsx-researcher.md` · `~/.codex/agents/ops-researcher.toml` · `~/.config/opencode/agents/ops-researcher.md` · `~/.gemini/agents/opsx-researcher.md` | Read-only researcher for the three question skills: Claude Code `Read, Glob, Grep, WebSearch, WebFetch` only, with a `PreToolUse` hook (`opsx-questions/webfetch-guard.sh`) that blocks a WebFetch to a URL that could carry data (query string, userinfo, port, IP or local host, long path segment); Cursor `readonly: true`; OpenCode `edit`/`bash`/`task` denied; Gemini read and web tools only; Codex shell off (see the gap below). Always `model: inherit`, not in models.conf. Skipped by `--skip-questions` |
| `/opsx-plan` skill (`plan.sh`, `plan-page.py`, `spike-guard.sh`) + `ops-spike` subagent | `~/.claude/skills/opsx-plan/` · same under `~/.cursor/skills/` · `~/.agents/skills/` · `$CODEX_HOME/skills/` · `~/.config/opencode/skills/` · `~/.gemini/skills/`; agent: `~/.claude/agents/opsx-spike.md` · `~/.cursor/agents/opsx-spike.md` · `~/.config/opencode/agents/ops-spike.md` | Plans a change before `/opsx:propose`, in its own tmux window (or inline with `--here`): frames the task, researches its open questions, decisions and spikes within a fixed subagent budget, checks the conclusion against every acceptance criterion and the scope, and writes `.opsx/plans/<name>.md` and a plan page published through `/expose` (see [Planning before a proposal](#planning-before-a-proposal-opsx-plan)). `ops-spike` runs one approved proof of concept in a disposable worktree (model: `claude.spike` in models.conf). Skipped by `--skip-plan` |
| `/opsx-spike` skill | `~/.claude/skills/opsx-spike/` · same under `~/.cursor/skills/` · `~/.agents/skills/` · `$CODEX_HOME/skills/` · `~/.config/opencode/skills/` · `~/.gemini/skills/` (next to `opsx-plan/`, whose `plan.sh` it calls) | Runs one spike inline in your session, without a plan or a window: drafts the spike plan, runs it only after your `run`, through `ops-spike` and `plan.sh spike exec`, and reports the verdict and the evidence in `.opsx/plans/<name>/spikes/s1/` (see [A single spike](#a-single-spike-opsx-spike)). Holds the spike procedure `/opsx-plan` follows too. Skipped by `--skip-plan` with `/opsx-plan` |
| `/expose` skill + `expose.sh` (opt-in, `--expose-domain`) | `~/.claude/skills/expose/` · `~/.cursor/skills/expose/` · `~/.agents/skills/expose/` · `$CODEX_HOME/skills/expose/` · `~/.config/opencode/skills/expose/` · `~/.gemini/skills/expose/` | Publish `127.0.0.1:<port>` at `https://<name>--<project>.<domain>` through Caddy, behind a login; list/down/url, share links, key rotate (see [Expose](#expose)) |
| `opsx-guide` skill | `~/.agents/skills/opsx-guide/` · `~/.claude/skills/opsx-guide/` | tmux-opsx explained to OpenBot (and other) agents: `SKILL.md` (mental model, first look, how to act, safety rules, which tool for which ask), `reference.md` generated by `gen-reference.sh` from the project's skills, scripts, `opsx` subcommands and agents, `tools.md` for the external tools |
| Expose proxy (opt-in) | `~/.config/tmux-opsx/{expose.env,caddy.json,tmux-opsx-caddy.service}` · `~/.local/share/tmux-opsx/bin/caddy` | Caddy with `caddy-dns/cloudflare`: one wildcard cert via DNS-01, `:443` only, admin API on a user-only unix socket |
| OpenBot server (opt-in, `--with-openbot`, Linux) | `openbot` command, run as your user; installer kept in `~/.local/share/tmux-opsx/openbot/` | OpenBot's `install-server.sh` at a pinned commit, checked against a pinned sha256, run with `--user $USER` (root, sudo, or the printed command); `openbot login`; the app steps are printed. `--uninstall` leaves OpenBot installed and prints `sudo openbot uninstall` |
| OpenBot relay config (with `--with-openbot` or an existing OpenBot, unless `--skip-notify`) | `~/.config/tmux-opsx/openbot.env` | `OPENBOT_AGENT` (default `opsx`), optional `OPENBOT_AUTOMATION_DIR` / `OPENBOT_QUESTION_MODE`; mode 600, no secret, kept on a rerun |
| Answer listener (Linux, with `--with-openbot` or an existing OpenBot, unless `--skip-notify`) | `~/.config/systemd/user/tmux-opsx-notify-listen.service` | systemd **user** unit running `opsx-notify.sh listen` (`Restart=on-failure`, no sudo): polls the relay agent's deliveries and types a live answer into the pane that asked |
| Claude Code notify hooks (unless `--skip-notify`) | `~/.claude/settings.json` (`Stop`, `Notification` matcher `permission_prompt`, `PreToolUse` matcher `AskUserQuestion`) | Turn-end, permission and question pushes from opsx panes; no-ops everywhere else |

---

## Requirements

- **tmux** — every change runs in a tmux window (you don't have to be inside a session; one is created per project if needed)
- **git** — the ops-applier agent works in worktrees
- **Node.js + npm** — to install the OpenSpec CLI
- **Graphify** (`graphify`) — verified on install; installed with `uv tool install graphifyy` if missing
- **Claude Code** (`claude`), **Cursor CLI** (`agent` on Linux), **Codex CLI** (`codex`), **OpenCode** (`opencode`), **or Gemini CLI** (`gemini`) — each window runs one of these (at least one must be on PATH)
- **uv** (`uvx`) — used to run the **browser-use** MCP server for Gemini, Codex, and OpenCode (optional; skip with `--skip-mcp`)
- macOS or Linux

---

## Install

```bash
git clone git@github.com:savylopes/tmux-opsx.git
cd tmux-opsx
./install.sh
```

The installer checks prerequisites, installs the OpenSpec CLI, installs OpenSpec **skills and `/opsx:*` commands globally** for Claude Code, Cursor, Codex, OpenCode, and Gemini, verifies **Graphify** and copies `/graphify` into those same global skill dirs, installs the tmux-opsx subagent and `/opsx-run` skill, the `opsx` command and `/opsx-init` skill, registers the **browser-use** MCP server for Gemini, Codex, and OpenCode, sets up the shared **memory** store (see [Memory](#memory) below), and installs the `learn` skill for project skills (see [Learned skills](#learned-skills)).

```
./install.sh --prefix <dir>     # Claude config dir (default ~/.claude, or $CLAUDE_CONFIG_DIR)
./install.sh --skip-openspec    # leave the OpenSpec CLI alone
./install.sh --skip-graphify    # don't verify/install Graphify or copy /graphify
./install.sh --skip-commands    # don't install global OpenSpec skills / /opsx:* commands
./install.sh --skip-mcp         # don't install the browser-use MCP server
./install.sh --skip-memory      # don't install the memory skill, instruction blocks, store, or import
./install.sh --skip-learn       # don't install the learn skill or its instruction block
./install.sh --skip-fork        # don't install the /fork skill
./install.sh --skip-explain     # don't install the /explain skill
./install.sh --skip-review      # don't install the /opsx-review skill
./install.sh --skip-pr          # don't install the /opsx-pr skill
./install.sh --skip-task        # don't install the /opsx-task skill
./install.sh --skip-questions   # don't install /opsx-answer, /opsx-challenge, /opsx-settle or ops-researcher
./install.sh --skip-plan        # don't install /opsx-plan, /opsx-spike or ops-spike
./install.sh --skip-init        # don't install the opsx command or the /opsx-init skill
./install.sh --skip-restore     # don't install the session restore hook or the ~/.tmux.conf block
./install.sh --restore-at-boot  # also start tmux, and the restore, at system start (see Restoring sessions)
./install.sh --expose-domain dev.example.com  # also set up /expose (opt-in; see Expose)
./install.sh --with-openbot     # also install the OpenBot server for phone pushes (opt-in; see Notifications)
./install.sh --skip-notify      # don't install push notifications (hooks, openbot.env, listener)
./install.sh --no-backup        # overwrite without keeping .bak copies
./install.sh --uninstall        # remove everything except the OpenSpec and Graphify CLIs
```

Run it as the user who will use the agent CLIs; `sudo` is not needed (only `--expose-domain` and `--with-openbot` call it, for the systemd service and the OpenBot server install). On a VPS where root is the login user, `./install.sh` as root is fine and installs under `/root`. If a normal user runs `sudo ./install.sh`, the files still go into that user's home, not `/root`.

**Restart your agent CLI afterwards** (Claude Code, Cursor, Codex, OpenCode, or Gemini) so it picks up the new skill, subagent, and commands.

### Manual install

If you would rather not run the script:

```bash
npm install -g @fission-ai/openspec                      # 1. the CLI

tmp=$(mktemp -d)                                         # 2. global OpenSpec skills + commands
(cd "$tmp" && openspec init --tools claude,cursor,codex,opencode,gemini .)
mkdir -p ~/.claude/skills ~/.claude/commands \
         ~/.cursor/skills ~/.cursor/commands \
         ~/.codex/skills ~/.agents/skills \
         ~/.config/opencode/skills ~/.config/opencode/commands \
         ~/.gemini/skills ~/.gemini/commands
cp -R "$tmp"/.claude/skills/openspec-* ~/.claude/skills/
cp -R "$tmp"/.claude/commands/opsx ~/.claude/commands/
cp -R "$tmp"/.cursor/skills/openspec-* ~/.cursor/skills/
cp "$tmp"/.cursor/commands/opsx-*.md ~/.cursor/commands/
cp -R "$tmp"/.agents/skills/openspec-* ~/.codex/skills/    # Codex: openspec emits Agent Skills
cp -R "$tmp"/.agents/skills/openspec-* ~/.agents/skills/
cp -R "$tmp"/.opencode/skills/openspec-* ~/.config/opencode/skills/
cp "$tmp"/.opencode/commands/opsx-*.md ~/.config/opencode/commands/
cp -R "$tmp"/.gemini/skills/openspec-* ~/.gemini/skills/ 2>/dev/null || true
rm -rf "$tmp"

gtmp=$(mktemp -d)                                        # 2b. global /graphify
(cd "$gtmp" && graphify install --platform claude,codex,opencode,agents,gemini)
# graphify drops its Gemini/OpenCode wiring into the *current* dir — move it global:
mkdir -p ~/.gemini ~/.config/opencode/plugins ~/.cursor/skills/graphify
cat "$gtmp"/GEMINI.md >> ~/.gemini/GEMINI.md             # "## graphify" section
#   merge "$gtmp"/.gemini/settings.json hooks.BeforeTool into ~/.gemini/settings.json
cp "$gtmp"/.opencode/plugins/graphify.js ~/.config/opencode/plugins/   # auto-loaded
cp -R ~/.claude/skills/graphify/. ~/.cursor/skills/graphify/
rm -rf "$gtmp"

mkdir -p ~/.claude/skills ~/.claude/agents ~/.cursor/agents ~/.cursor/skills \
         ~/.agents/skills ~/.codex/skills ~/.codex/agents \
         ~/.config/opencode/skills ~/.config/opencode/agents \
         ~/.gemini/skills ~/.gemini/agents   # 3. tmux-opsx skill + subagents
cp -r skills/opsx-run ~/.claude/skills/
cp -r skills/opsx-run ~/.cursor/skills/
cp -r skills/opsx-run ~/.agents/skills/
cp -r skills/opsx-run ~/.codex/skills/
cp -r skills/opsx-run ~/.config/opencode/skills/
cp -r skills/opsx-run ~/.gemini/skills/
chmod +x ~/.claude/skills/opsx-run/*.sh ~/.cursor/skills/opsx-run/*.sh \
         ~/.agents/skills/opsx-run/*.sh ~/.codex/skills/opsx-run/*.sh \
         ~/.config/opencode/skills/opsx-run/*.sh ~/.gemini/skills/opsx-run/*.sh
cp agents/opsx-applier.md ~/.claude/agents/
cp agents/opsx-qa.md ~/.claude/agents/
cp agents/opsx-applier.md ~/.gemini/agents/
cp agents/opsx-qa.md ~/.gemini/agents/
cp agents/opsx-reviewer.md ~/.claude/agents/
cp agents/opsx-reviewer.md ~/.gemini/agents/
cp agents/opsx-security.md ~/.claude/agents/
cp agents/opsx-security.md ~/.gemini/agents/
# /opsx-pr (Claude Code) and its background watcher ops-pr-monitor; the agent's PreToolUse
# hook runs $HOME/.claude/skills/opsx-pr/monitor-guard.sh, so install the guard there too:
mkdir -p ~/.claude/skills/opsx-pr
cp skills/opsx-pr/SKILL.md skills/opsx-pr/monitor-guard.sh skills/opsx-pr/pr.sh ~/.claude/skills/opsx-pr/
chmod +x ~/.claude/skills/opsx-pr/pr.sh ~/.claude/skills/opsx-pr/monitor-guard.sh
cp agents/opsx-pr-monitor.md ~/.claude/agents/
# Cursor CLI subagent (name + description frontmatter only):
awk 'BEGIN{n=0} /^---$/{n++; next} n>=2{print}' agents/opsx-applier.md \
  | { printf '%s\n' '---' 'name: ops-applier' \
      'description: Run when asked to implement features, apply changes, or execute OpenSpec apply tasks using a git worktree' \
      '---'; cat; } > ~/.cursor/agents/opsx-applier.md
awk 'BEGIN{n=0} /^---$/{n++; next} n>=2{print}' agents/opsx-qa.md \
  | { printf '%s\n' '---' 'name: ops-qa' \
      'description: Run after ops-applier to validate UI/UX and catch visual regressions. Do not implement fixes.' \
      '---'; cat; } > ~/.cursor/agents/opsx-qa.md
```

A manual install keeps every agent on `model: inherit`; `./install.sh` is what writes the per-agent defaults from `agents/models.conf` (see [Per-agent models](#per-agent-models)).

Skills and commands are generated by the CLI rather than vendored here, so they always match the OpenSpec version you actually have installed.

---

## Workflow (`/opsx-run`)

One change = one tmux window: propose it with OpenSpec, apply it in its own window, run the gates, then merge or land it.

### Initialising a repo

`./install.sh` is global-only. Each repo you want to drive with `/opsx-run` needs a little per-repo setup; `opsx init` does it in one command, run inside the repo:

```bash
cd my-project
opsx init                 # set up this repo
opsx init --git           # not a git repo yet: git init first
opsx init --graphify      # also build the code graph (graphify update ., no LLM)
opsx init --force dev     # regenerate .opsx/dev.yaml (or: --force config)
```

Each step prints one line — `✓ step: created …`, `· step: skipped (…)` or `! step: warning` — and is skipped when already done, so it is safe to re-run:

| Step | What it does |
|---|---|
| git | refuses to run outside a git repo (exit 1, nothing written) unless `--git`, which runs `git init` first |
| openspec | `openspec init --tools none` when there is no `openspec/` (skills and `/opsx:*` are global, so no project copies) |
| config | `openspec/config.yaml` with `schema: spec-driven` and a `context:` skeleton starting with `# opsx-init: context skeleton`; an existing `config.yaml`/`config.yml` is never touched |
| gitignore | appends `graphify-out/` to `.gitignore` once (creates the file if needed) |
| graphify | with `--graphify`, `graphify update .`; otherwise prints that command. A missing `graphify` is only a warning |
| dev | `.opsx/dev.yaml` from the toolchain files: `go.mod` `go 1.22` → `image: golang:1.22` + `setup: go mod download`; `.python-version` or `pyproject.toml` `requires-python` → `python:X.Y` (+ `pip install --user -r requirements.txt` when present); `.nvmrc` or `package.json` `engines.node` → `node:<major>` + the lockfile's install (`npm ci`, `pnpm install --frozen-lockfile`, `yarn install --frozen-lockfile`, `bun install`). Several toolchains: the first of Go, Python, Node becomes `image:`, the others are `#` comments and a warning suggests `dockerfile:`. Nothing detected: no file, just a hint |
| coverage | `.opsx/coverage.yaml` for diff coverage (see [Quality gates](#quality-gates)): `vitest` or `jest` in `package.json` → `npx vitest run --coverage --coverage.reporter=lcov` or `npx jest --coverage --coverageReporters=lcov`, report `coverage/lcov.info`; `pytest` in `pyproject.toml` or `requirements*.txt` → `pytest --cov --cov-report=xml`, report `coverage.xml`, format `cobertura`; `go.mod` → `go test -coverprofile=coverage.out ./...`, format `go`. Never overwrites an existing file; `--force coverage` regenerates it. Nothing detected: no file, just a hint |
| docker | warns when `docker` is missing; never pulls, builds or runs anything |

It never overwrites a file you have — `--force config` or `--force dev` regenerates just that file (any other `--force` value is rejected before anything is written) — and it **never stages or commits**: it ends with the list of paths it created or changed and a `git add …` line to review and run yourself. It does not write `.opsx/preview.yaml` (previews auto-detect without one).

From an agent CLI, **`/opsx-init`** (same flags) runs `opsx init` and then replaces the `context:` skeleton with a description written from the repo — purpose, stack, layout, conventions, test commands. It only does that while the `# opsx-init: context skeleton` marker is there; a `context:` you wrote is left unchanged.

`bash tests/test-init.sh` covers every step, idempotency, `--force`, `--git`, `--graphify`, toolchain detection and the install/uninstall of `opsx` and `/opsx-init` with fake `openspec`/`graphify`/`docker` in scratch repos and a scratch HOME.

### Dev container (`opsx dev`)

Go, Python or Node do not need to be installed on the host — not for you, not for the agents. A repo declares its toolchain once in `.opsx/dev.yaml` (written by `opsx init`), and `opsx dev` runs commands in a long-lived Docker container built from it, one per checkout. The agents themselves stay on the host with their logins, MCP and tmux; only builds, tests, package managers and the app go into the container.

```bash
opsx dev go test ./...        # run a command in this checkout's container (created on first use)
opsx dev npm ci               # arguments are passed as-is; the exit status is the command's
opsx dev -- -weird-cmd        # a command that starts with "-"
opsx dev --shell              # interactive shell in the container
opsx dev --status             # container name, image and state (or: none yet)
opsx dev --rm                 # remove this checkout's dev and preview containers
opsx dev --rm --all           # remove every opsx container of the project
```

**`.opsx/dev.yaml`** — flat `key: value` lines, `#` comments:

| Key | Meaning |
|---|---|
| `image:` | Base image, e.g. `golang:1.22`, `python:3.12`, `node:20` |
| `dockerfile:` | Build from this Dockerfile instead (path relative to the checkout root, which is the build context) — for multi-language repos. Tagged `opsx-dev/<project>:<sha256 of the file>` and built only when that tag is missing. Exactly one of `image:` / `dockerfile:` |
| `setup:` | Run once after the container is created, as you, in the checkout root (`sh -c`). May repeat; runs in order. A failing line removes the container and names the line |
| `cache:` | An absolute path in the container kept in a named volume `opsx-dev-<project>-cache-<path>`, shared by all checkouts of the project (e.g. `cache: /go/pkg/mod`). May repeat |

Unknown keys are a warning. Without `.opsx/dev.yaml`, `opsx dev` says to run `opsx init`; without `docker` on `PATH`, it says so.

```yaml
# .opsx/dev.yaml — a Go service
image: golang:1.22
setup: go mod download
cache: /go/pkg/mod
```

**Naming and lifetime.** The container is `opsx-dev-<project>-<name>`: `<project>` is the main checkout's folder name, `<name>` is `<change>` for a worktree on `opsx/<change>`, `main` for the main checkout, else the worktree folder name (lowercased; anything outside `[a-z0-9_.-]` becomes `-`). It is created on first use (`docker run -d --entrypoint sleep <image> infinity`, so any image works) and reused by every later `opsx dev` through `docker exec`. Editing `.opsx/dev.yaml` or the Dockerfile changes the `opsx.dev.hash` label, and the next `opsx dev` recreates the container and runs `setup:` again.

**Same paths, same user, same ports.** The checkout is mounted at its own absolute path and the main repo's `.git` at its own (so a worktree's `.git` file resolves and git works inside). Commands run as your uid:gid in the directory you ran `opsx dev` from, with `HOME=/opsx-home` on a per-project volume `opsx-dev-<project>-home` — files you create are owned by you, and `pip install --user`, npm and Go caches persist. The container uses host networking, so an app listening on `127.0.0.1:$PORT` inside is on the host's loopback, which is what [`/expose`](#expose) needs. **This assumes a Linux host with Docker** (Docker Desktop on macOS/Windows does not give host networking). Images need `sh`, `sleep` and `chown`; for distroless images use a dev image or a `dockerfile:`.

**Previews** of a checkout with `.opsx/dev.yaml` run `install` and `cmd` in a container `opsx-dev-<project>-<name>-preview` from the same image (see [Preview](#preview)).

**Cleanup.** `/opsx-run <change> close` and `land` remove the change's dev and preview containers; `close-all` removes every opsx container of the project. A missing `docker` or a failed removal never fails them. Volumes are kept on purpose (caches survive); remove them by hand when you no longer need them:

```bash
docker volume ls --filter name=opsx-dev-<project>-
docker volume rm opsx-dev-<project>-home opsx-dev-<project>-cache-go-pkg-mod
```

Agents (ops-applier, ops-eval, ops-reviewer, ops-security, ops-qa) are told to use `opsx dev` whenever `.opsx/dev.yaml` exists and never to install a toolchain on the host; a host command that fails for a missing tool is retried through `opsx dev`.

`bash tests/test-dev.sh` covers the `dev.yaml` keys, naming, container creation arguments, exec user/workdir/argv/exit status, setup, Dockerfile builds, recreation, `--status`/`--rm` and the cleanup from `close`, against a fake `docker` (`tests/fake-docker.sh`) that records every call.

### Setting up OpenSpec in a project

`opsx init` (above) does this for you. By hand: `./install.sh` already puts OpenSpec skills and `/opsx:*` commands in your **global** agent dirs, so per project you only need the OpenSpec data folders:

```bash
openspec init --tools none
```

Or pass `--tools claude` / `cursor` / … if you also want project-local copies (they override the global ones). That creates:

```
openspec/
├── changes/          # active change proposals
│   └── archive/      # completed ones
└── specs/            # the living specification
```

`--tools` also accepts `all`, `none`, or a comma-separated list (`claude,cursor,codex`, …) if you use more than one assistant. Useful CLI commands:

```bash
openspec list                              # active changes and their task progress
openspec show <change>                     # read a change
openspec status --change <change> --json   # artifact completion
openspec validate <change> --strict        # validate a change
openspec archive <change> -y               # archive a finished change
openspec update                            # refresh instruction files after a CLI upgrade
```

### Usage

Propose a change the normal OpenSpec way, then hand it to tmux-opsx:

```
/opsx:propose "add rate limiting to the public API"    # creates openspec/changes/add-rate-limiting/
/opsx-run add-rate-limiting                            # applies it in its own tmux window
```

| Command | What happens |
|---|---|
| `/opsx-run <change>` | Same as `apply`. Creates the window — and the session, if you're outside tmux — on first use |
| `/opsx-run <change> apply` | Checks the change is applyable, then dispatches the apply to ops-applier |
| `/opsx-run <change> apply --agent-cli agent` | Same, but launches the window with Cursor CLI (`agent` on Linux) |
| `/opsx-run <change> apply --agent-cli claude` | Same, but launches with Claude Code |
| `/opsx-run <change> apply --agent-cli codex` | Same, but launches with Codex CLI (applies directly — no subagent) |
| `/opsx-run <change> apply --agent-cli opencode` | Same, but launches with OpenCode (Task / `@ops-applier`) |
| `/opsx-run <change> apply --agent-cli gemini` | Same, but launches with Gemini CLI (applies directly — no subagent) |
| `/opsx-run <change> apply --model sonnet-4` | Same, but pins the apply window's model (default: the session that ran `/opsx-run`) |
| `/opsx-run <change> review --reviewer-model opus` | Same action, but ops-reviewer runs on `opus`; the window remembers it. Also `--applier-model`, `--eval-model`, `--security-model`, `--qa-model` on any action (see [Per-agent models](#per-agent-models)) |
| `/opsx-run <change> apply --validate` | Fire-and-forget: change window `/goal` runs apply → eval → review → security → qa → fixes until all PASS/SKIP. Caller is not blocked |
| `/opsx-run <change> apply --here` | Runs the apply in **this** session instead of a window (no tmux needed). Refused while a window owns the change |
| `/opsx-run <change> apply --validate --here` | Same pipeline as `apply --validate` (eval → review → security → qa → fixes), run in this session. No window, no `/goal`, no preview for QA |
| `/opsx-run <change> verify` | Runs `openspec validate --strict` + `status` **inline** and reports; only bothers the window if it fails |
| `/opsx-run <change> eval` | One-shot **ops-eval** in the change window: writes/updates `evals/` checks for the change's scenarios, runs them, judges failures. No auto-fix |
| `/opsx-run <change> eval --agentic` | Same, plus L3 (agent-in-the-loop) checks |
| `/opsx-run eval` | Same as `eval`; pick the change (`eval` is the action, not a change name) |
| `/opsx-run <change> review` | One-shot **ops-reviewer** in the change window (creates it if needed). No auto-fix |
| `/opsx-run <change> review "..."` | Same, plus extra notes passed through to ops-reviewer |
| `/opsx-run review "..."` | Same as `review` with extra notes; pick the change if it was omitted |
| `/opsx-run <change> security` | One-shot **ops-security** in the change window (creates it if needed). No auto-fix |
| `/opsx-run <change> security "..."` | Same, plus extra notes passed through to ops-security |
| `/opsx-run security "..."` | Same as `security` with extra notes; pick the change if it was omitted |
| `/opsx-run <change> qa` | One-shot **ops-qa** in the change window (creates it if needed). No auto-fix |
| `/opsx-run <change> qa "..."` | Same, plus extra notes passed through to ops-qa |
| `/opsx-run qa "..."` | Same as `qa` with extra notes; pick the change if it was omitted (`qa` is the action, not a change name) |
| `/opsx-run <change> preview` | Runs the change's app from its worktree in its own window and publishes it at `https://<change>--<project>.<domain>` (needs `/expose`; see [Preview](#preview)) |
| `/opsx-run <change> preview stop` | Stops it: removes the route, kills the app and its window |
| `/opsx-run <change> preview url` | Prints (and copies) the URL of the running preview |
| `/opsx-run <change> preview share [--for <r>] [--ttl <d>]` | Prints a share link for the running preview (one host, expires; `--list`, `--revoke <r>` too) |
| `/opsx-run preview` | Same as `preview`; pick a change or the main checkout (`main--<project>`) |
| `/opsx-run <change> archive` | Gates on validate + all tasks complete, then dispatches the archive |
| `/opsx-run <change> status` | Snapshot of what that window is doing right now |
| `/opsx-run <change> "<text>"` | Sends any instruction to that change's window (creates the window if it was closed) |
| `/opsx-run <change> merge` | Merges the change branch into `main` (`--no-ff`). Keeps the branch, worktree and window |
| `/opsx-run <change> merge --into develop` | Same, into another branch |
| `/opsx-run <change> land` | Merge (via `opsx-merge.sh`) + archive + delete branch + close the window |
| `/opsx-run <change> land --into develop` | Same, into another branch |
| `/opsx-run <change> land --force-tasks` | Same, but skips the unchecked-tasks gate |
| `/opsx-run <change> land --skip-merge` | Already merged: skip merge, still archive + cleanup |
| `/opsx-run <change> land --eval` | Same as `land`, but runs the eval regression gate (off by default; `--skip-eval` is an accepted no-op) |
| `/opsx-run <change> close` | Closes that change's window and stops its preview |
| `/opsx-run close-all` | Closes every tmux-opsx window in the session and stops every preview in the project (asks first) |
| `/opsx-run list` | Shows the windows in the current session (or the project's, from outside tmux) |

**`--here`: run in this session.** `apply --here` and `apply --validate --here` (also `/opsx-run <change> --validate --here`) make the calling session the dispatcher: it runs the same ops-applier, ops-eval, ops-reviewer, ops-security and ops-qa steps and fix rounds as the window, on the same `opsx/<change>` branch and `../wt-<change>` worktree, and you answer prompts right here. It works without tmux. The session stays busy until the run ends, and every gate report and fix round grows the conversation, so the window is recommended for long `--validate` runs. No `/goal` is set; you can set one by hand before starting. QA gets no preview URL and starts the app itself. If a window already owns the change (`opsx-window.sh find <change>` finds it, in any status), `--here` refuses: close it first with `/opsx-run <change> close`. `--here` works only with `apply`.

#### The whole arc

```bash
/opsx:propose "add rate limiting to the public API"   # write proposal/design/specs/tasks
/opsx-run add-rate-limiting                           # window opens, ops-applier implements on opsx/add-rate-limiting
/opsx-run add-rate-limiting status                    # peek without leaving your session
/opsx-run add-rate-limiting "also cover the admin routes"   # steer it, same window
/opsx-run add-rate-limiting verify                    # validate --strict + status, inline
/opsx-run add-rate-limiting apply --validate          # apply + eval + review + security + qa; change window /goal until PASS
/opsx-run add-rate-limiting eval                      # one-shot spec eval (checks under evals/)
/opsx-run add-rate-limiting review                    # one-shot implementation review
/opsx-run add-rate-limiting security                  # one-shot security review
/opsx-run add-rate-limiting preview                   # run its app, open https://add-rate-limiting--<project>.<domain>
/opsx-run add-rate-limiting qa                        # one-shot UI/UX QA (tests the preview URL when expose is set up)
/opsx-run add-rate-limiting qa "check the checkout on mobile"
/opsx-run qa "check the checkout on mobile"           # pick the change, then ops-qa
/opsx-run add-rate-limiting land                      # merge, archive, delete branch, stop the preview, close window
git push origin main                                  # you push, never the tool
```

Jump to a change's window with `tmux select-window -t <session>:<change>`, or your usual prefix + window number. If the session was created for you, `tmux attach -t <project-folder>` gets you in.

`verify` and `archive` run their read-only `openspec` checks in your **calling** session on purpose: they are fast, and a failed gate should reach you immediately rather than sit unread in a window you are not watching.

#### The helper script

Everything tmux-related goes through one script, which you can also drive by hand:

```bash
~/.claude/skills/opsx-run/opsx-window.sh ensure <change> --prompt-file <f> [--goal-file <f>] [--cwd <dir>] [--agent-cli <cmd>] [--model <id>] [--<agent>-model <m>]...
~/.claude/skills/opsx-run/opsx-window.sh send   <change> --prompt-file <f> [--<agent>-model <m>]...
~/.claude/skills/opsx-run/opsx-window.sh models [<change>] [--agent-cli <cmd>] [--<agent>-model <m>]...
~/.claude/skills/opsx-run/opsx-window.sh close  <change> [--force] [--keep-session]
~/.claude/skills/opsx-run/opsx-window.sh close  --all    [--force] [--keep-session]
~/.claude/skills/opsx-run/opsx-window.sh status <change> [--lines N]
~/.claude/skills/opsx-run/opsx-window.sh mark   <change>|. <busy|done|fail|idle|ask> [--if-busy]
~/.claude/skills/opsx-run/opsx-window.sh find   <change>   # read-only: the change window's id, else exit 1 (apply --here)
~/.claude/skills/opsx-run/opsx-window.sh list
~/.claude/skills/opsx-run/opsx-window.sh preview-start <change> --cwd <dir> --script <file>   # used by opsx-preview.sh
~/.claude/skills/opsx-run/opsx-window.sh preview-find  <change>
~/.claude/skills/opsx-run/opsx-window.sh preview-kill  <change>|--all
~/.claude/skills/opsx-run/opsx-window.sh type   <pane-target> --text-file <f>   # used by opsx-sessions.sh restore

~/.claude/skills/opsx-run/opsx-preview.sh up   <change>|--main
~/.claude/skills/opsx-run/opsx-preview.sh stop <change>|--all
~/.claude/skills/opsx-run/opsx-preview.sh url  <change>|--main
~/.claude/skills/opsx-run/opsx-preview.sh share <change>|--main [--for <r>] [--ttl <d>] [--list] [--revoke <r|id|all>]
~/.claude/skills/opsx-run/opsx-preview.sh list
~/.claude/skills/opsx-run/opsx-preview.sh prune

~/.claude/skills/opsx-run/opsx-merge.sh <change> [--into <branch>] [--dry-run]
~/.claude/skills/opsx-run/opsx-land.sh <change> [--into <branch>] [--skip-merge] [--force-tasks] [--eval] [--skip-eval] [--dry-run]

~/.claude/skills/opsx-run/opsx-eval.sh [--change <c>] [--capability <cap>]... [--all] [--agentic] [--trials N] [--json] [--root <dir>]
~/.claude/skills/opsx-run/opsx-eval.sh --compare <baseline.json> <current.json>
```

`opsx-window.sh` prints one line — `created @7 2:add-auth`, `reused @7 2:add-auth`, `sent @7 2:add-auth`, or `marked @7 2:add-auth status=idle`. Called from outside tmux, `ensure` appends `session=created` when it had to start the session, plus an `# attach with: …` hint.

Windows opened by this tool use a distinct **`ox` title**, a **dark pane**, and muted status-bar colors (the **word color** is the status): `ox ·change` (idle/done, mint), `ox …change` (busy, amber), `ox ✗change` (fail, rose), `ox ?change` (ask, violet: an [`/opsx-pr`](#maintaining-a-pull-request-opsx-pr) window waiting for your answer; silence never turns it idle). `mark done` is treated as idle so follow-ups reuse the same window. If a busy window goes silent for ~40s (`$OPSX_IDLE_SILENCE`) without `mark done`/`fail`, it falls back to idle. Lookups use the `@opsx_change` tag, so titles do not break later commands.

Session names come from the project folder with `.`, `:` and whitespace folded to `-`, since tmux treats `.` and `:` as target separators — `~/code/my.app` becomes the session `my-app`.

#### Per-agent models

Each sub-agent (ops-applier, ops-eval, ops-reviewer, ops-security, ops-qa, and on Claude Code ops-pr-monitor) can run on its own model, separate from the window's `--model`. Writing code and hunting security bugs get the strongest model; eval checks and long QA sessions get a faster one.

**Defaults** live in `agents/models.conf`, one `<cli>.<agent> = <model>` per line (`<cli>` is `claude`, `agent` for Cursor, or `opencode`; `<model>` may be `inherit`, the window's model):

```
claude.applier  = opus
claude.eval     = sonnet
claude.reviewer = opus
claude.security = opus
claude.qa       = sonnet
claude.pr-monitor = sonnet     # ops-pr-monitor, the /opsx-pr background watcher (Claude Code only)
agent.qa        = inherit      # every Cursor and OpenCode key ships as inherit
```

Override any key in `~/.config/tmux-opsx/models.conf` (`$XDG_CONFIG_HOME/tmux-opsx/models.conf`); keys you do not set keep the shipped value, and install never writes this file. `./install.sh` writes the resolved defaults into the installed agent files' frontmatter `model:` for Claude Code, Cursor and OpenCode (OpenCode gets no `model:` key for `inherit`), and installs `models.conf` next to `opsx-window.sh`. **Re-run `./install.sh` after editing either file** so the agent files pick up the change. A model the CLI does not accept (Claude: `opus`, `sonnet`, `haiku`, `fable` or `claude-*`; Cursor: listed by `agent models`; OpenCode: `provider/model`, listed by `opencode models`) warns and becomes `inherit`; install still succeeds.

**Per run**, `--applier-model`, `--eval-model`, `--reviewer-model`, `--security-model` and `--qa-model` on `/opsx-run` pick one agent's model. The change window remembers the choice (tmux option `@opsx_model_<agent>`) for later runs until it closes; `--<agent>-model default` forgets it. `list` and `status` show remembered models as `qa=haiku`. The order, per agent, is **flag > window > config > inherit**; a value the window's CLI rejects falls through to the next layer with a warning. Check what each agent would get:

```bash
~/.claude/skills/opsx-run/opsx-window.sh models --agent-cli claude
# applier opus config
# eval sonnet config
# ...
~/.claude/skills/opsx-run/opsx-window.sh models add-auth --qa-model haiku   # uses add-auth's window memory
```

The dispatcher names a model only for agents with a flag or a remembered value (others use their installed agent file), and if a spawn fails with a model error it retries once without one and says so in the pane.

**Codex and Gemini** windows do the work themselves without sub-agents, so per-agent models do not apply there: the flags are ignored with a one-line note and their agent files are left unchanged.

`bash tests/test-agent-models.sh` covers the config merge, validation per CLI, window memory and install output on a private tmux server with fake CLIs in a scratch HOME.

### How it works

1. **Preconditions.** The skill refuses to guess a change name — if it is missing or ambiguous it lists the active changes and asks.
2. **Session.** Inside tmux, the window goes in your current session. Outside tmux, it creates (or reuses) a **session named after the project folder** and tells you how to attach.
3. **Window.** `opsx-window.sh` finds a window by `@opsx_change` (or creates one with `tmux new-window -n <change> -c <project>`) running the detected agent CLI (`claude --permission-mode bypassPermissions`, `agent --force --approve-mcps --trust` for Cursor, `codex --dangerously-bypass-approvals-and-sandbox` for Codex, `opencode --auto --prompt …` for OpenCode, or `gemini --approval-mode=yolo --skip-trust -i …` for Gemini) with a dispatcher prompt. Pass `--agent-cli claude|agent|cursor|codex|opencode|gemini` to override, or set `$OPSX_AGENT_CLI`. Pass `--model <id>` (or `$OPSX_MODEL`) to pin the model; the default is this session's model (Cursor `selectedModel`, else `$ANTHROPIC_MODEL` / Claude settings / Codex `~/.codex/config.toml` / OpenCode `~/.config/opencode/opencode.json{,c}` / Gemini `$GEMINI_MODEL` or `~/.gemini/settings.json`). From a Cursor CLI session (`$CURSOR_AGENT` set), new windows default to `agent`; from a Codex session, to `codex`; from OpenCode, to `opencode`; from Gemini, to `gemini`. New work marks the window **busy** (`ox …change`, amber on dark). When the agent finishes it marks **done** (idle: `ox ·change`, mint on dark) or **fail** (`ox ✗change`, rose on dark). The pane stays dark; word color is the status. If the agent never marks, busy falls back to idle after ~40s of pane silence. `automatic-rename` / `allow-rename` stay off so the badge is not overwritten by the process name.
4. **Dispatch.** On Claude/Cursor/OpenCode the window delegates to **ops-applier** (apply), **ops-eval** (eval), **ops-reviewer** (review), **ops-security** (security), or **ops-qa** (qa). Cursor CLI only loads project agents from `.cursor/agents/` — `ensure` symlinks all agents into the project. OpenCode `ensure` links them into `.opencode/agents/`. Gemini `ensure` links them into `.gemini/agents/`. Codex and Gemini usually do the work in the window. **`apply --validate`:** the **change window** uses `/goal` and loops apply → eval → review → security → qa → fix per gate until all PASS/SKIP. The calling session only starts that window and returns (with `--here`, the calling session runs that loop itself). Plain apply does not run eval, review, security, or QA.
5. **Apply.** The applier implements in a git worktree on **`opsx/<change>`**, then build/commit/report. Reviewer/security/qa only run on `apply --validate` or their standalone actions. Parallel workers are opt-in.
6. **Reuse.** Later instructions are typed into the same window with `tmux send-keys -l` (literal, so `;`, `Enter` and control-sequences in your text stay text) and submitted.

Windows are targeted by tmux **window id** (`@7`), never by index or name, so renames and reordering can't misdirect a send. Each one is also stamped with an `@opsx_change` tmux option, which is how `close --all` finds exactly the windows tmux-opsx created.

#### Merging a change

Merge the applied branch into `main` (or another target) without finishing the OpenSpec lifecycle:

```bash
/opsx-run add-auth merge                 # into main
/opsx-run add-auth merge --into develop  # into another branch
```

**clean tree → find `opsx/<change>` (or its worktree) → merge `--no-ff`.** The change branch, worktree and tmux window stay. `land` uses this same script (`opsx-merge.sh --stay`) before it archives. Review and security PASS are **not** required for merge or land.

If the change is checked out in a worktree with uncommitted files, merge refuses until those are committed.

#### Landing a change

When a change is done, one command finishes it:

```bash
/opsx-run add-auth land                 # into main
/opsx-run add-auth land --into develop  # into another branch
/opsx-run add-auth land --eval          # also run the eval regression gate
```

**OpenSpec gates → eval baseline (`--eval` only) → `opsx-merge.sh --stay` → eval regression check (`--eval` only) → `openspec archive` → commit → remove worktree → delete branch → close window.**

Nothing happens unless every gate passes:

| Gate | Why |
|---|---|
| `openspec validate <change> --strict` | The change itself must be well-formed |
| All artifacts present | Proposal/design/specs/tasks exist |
| **Every task in `tasks.md` checked** | `openspec status`'s `isComplete` only means the *artifacts* exist — it is true with tasks still unchecked, so the checkboxes are counted directly |
| Clean working tree | Land auto-stashes dirty WIP (incl. untracked), then restores it after. A dirty **change worktree** still blocks merge until those files are committed |
| Branch found | Discovery must pick the change branch |
| Branch ahead of the target | If it is **already merged**, land stops with `ALREADY_MERGED` (exit 2) and asks whether to `--skip-merge` and still archive + clean up |

**Not gated on land:** ops-eval, ops-reviewer or ops-security PASS — you can land without ever running them.

**Eval regression gate.** Off by default, because it runs the whole suite twice: plain `land` runs no evals and, when `evals/` exists, prints one `eval gate off (pass --eval to run the regression gate)` line. Pass `--eval` to turn it on: when the target or the change branch has an `evals/` directory, land runs `opsx-eval.sh` (L1 + L2 only — L3 never runs at land) on the target in a temporary worktree (baseline), merges, then runs it on the merged result. A check that **passed on the target and fails after the merge blocks** the land: it prints `EVAL_REGRESSION` and the checks, resets the target to its pre-merge commit, and archives nothing. New failures (no baseline), UNVERIFIABLE and MISSING results only warn. No `evals/` → skipped silently; `--skip-eval` is still accepted but is a no-op (it prints a note that the gate is already off); `--dry-run` shows whether the gate would run; `--skip-merge` skips it (no pre-merge baseline).

Run it with `--dry-run` first to see exactly what it would do. Other flags: `--branch <name>` when discovery guesses wrong, `--skip-specs` for tooling/doc changes, `--force-tasks` to land with unchecked boxes still in `tasks.md`, `--skip-merge` when the branch is already in the target, `--eval` to run the eval regression gate (`--skip-eval` is an accepted no-op), `--no-close`, `--keep-branch`, `--keep-worktree`.

**It never pushes.** The merge, archive and commit stay local, and it prints the `git push origin <branch>` to run when you're ready.

**Branch discovery**: `--branch` wins, then `opsx/<change>`, `feat/<change>`, `feature/<change>`, `<change>`, then a single fuzzy `*<change>*` match. Several fuzzy matches and it lists them rather than guessing. The ops-applier agent creates `opsx/<change>`, so the first candidate normally hits.

**On conflict** the merge is aborted, you land back on the branch you started from with a clean tree, and the conflicting paths are printed. Resolve them in the change's window and land again:

```bash
/opsx-run add-auth "resolve the conflicts merging opsx/add-auth into main"
```

If you were sitting *on* the change branch when you landed it, it stays on the target branch afterwards and tells you — it won't try to restore a branch it just deleted.

#### Closing windows

```bash
/opsx-run add-auth close      # close one change's window
/opsx-run close-all           # close all of them (confirms first)
```

Closing kills the agent session in that window along with anything it still had in flight; worktrees, commits and files already written stay on disk. `close` also stops the change's preview and removes its [dev containers](#dev-container-opsx-dev), and `close-all` stops every preview and removes every opsx container in the project (a missing or failing preview, or a missing `docker`, never blocks the close).

- `--all` only matches windows tmux-opsx created — your own windows in the same session are never touched.
- It refuses to close the window you are currently *in* unless you pass `--force`, so `close-all` from inside a change window can't pull the rug out from under itself.
- Closing the last window of a session ends the session (tmux behaviour) and the script tells you. `--keep-session` parks a plain shell window instead so the session survives.

---

## Gates

Gates are subagents that check an applied change and end with `VERDICT: PASS | FAIL | SKIP` plus numbered findings; they never fix product code themselves (ops-eval writes only its checks under `evals/`). `apply --validate` runs them in the change window (or in this session with `--here`) (eval → review → security → qa) and fixes FAIL findings (via ops-applier, or directly on Codex/Gemini) until every gate is PASS or SKIP. Each one also runs on its own; review/security/qa take optional extra notes. No gate verdict is required for `merge` or `land` (land only runs the saved eval suite for regressions).

### ops-eval

Spec fidelity by execution: every `#### Scenario` in the change's delta specs becomes an executable check under `evals/`, run by `opsx-eval.sh` with no LLM, so the checks stay in the repo as a regression suite. Run it with `/opsx-run <change> eval` (add `--agentic` for L3 checks). Returns SKIP when the repo has no OpenSpec specs, the change has no scenarios, or the diff is markdown-only.

- **Blind:** expected results come only from the specs; ops-eval may read `design.md` and `--help` to learn how to invoke things, never the applier's report, commits or tests.
- **Ownership:** ops-eval is the only writer of `evals/` (its own `eval: <change>` commit). ops-applier never touches `evals/`; if it thinks a check is wrong it reports `DISPUTE F<n>: <reason>` and the next eval round fixes the check or justifies it.
- **Layout:** `evals/eval.yaml` (optional `setup`, `teardown`, `env`, `timeout` — default 60s — and `agentic: {trials, threshold, cli}`) plus `evals/<capability>/<scenario-slug>.check`.
- **Check contract:** any executable with `# scenario: <capability> / <Scenario title>` and `# level: L1|L2|L3` headers. Exit `0` PASS, `77` UNVERIFIABLE, anything else or a timeout FAIL; stdout/stderr is the evidence. Checks get `EVAL_ROOT`, a fresh `EVAL_TMP`, the `env` from `eval.yaml` and whatever `setup` wrote to `$EVAL_ENV_FILE`.
- **Levels:** L1 script/API contracts and L2 environment behaviour (tmux on a private socket, filesystem) always run; L3 agent-in-the-loop checks run only with `--agentic`, N trials, PASS when the pass count reaches `threshold` (default: all trials).
- **Runner:** `opsx-eval.sh --change <c>` also lists scenarios without a check as MISSING; `--json` keeps full evidence; exit 0 no FAIL, 1 FAIL, 2 config/runner error. Usable by hand or in CI. With `land --eval` it guards against regressions (off by default; see [Landing a change](#landing-a-change)).

This repo's own suite config is `evals/eval.yaml` (scratch `HOME` + private tmux server via `evals/setup.sh` / `evals/teardown.sh`).

`bash tests/test-eval.sh` exercises the runner against fixture suites (exit-code mapping, timeout, teardown on failure and interrupt, L3 NOT RUN and pass rate, MISSING, `--json`, compare) and the land gate in scratch repos with a fake `openspec` (with `--eval`: regression blocks and restores the target, new failures warn; no `evals/` skips silently; the gate is off by default and a planted regression lands; `--skip-eval` is a no-op with a note; `--dry-run` shows the gate state with and without `--eval`).

### ops-reviewer

Implementation review: spec fidelity, logic, tests and maintainability. Run it with `/opsx-run <change> review ["notes"]`. Returns SKIP for documentation-only or OpenSpec-metadata-only diffs.

### Quality gates

Beyond spec fidelity, the `apply --validate` loop checks two things about the new code: that it is not needlessly slow, and that it is tested. Performance is judged after apply, on the real code; there is no planning step with Big-O targets.

- **Efficiency (ops-reviewer).** A review step on the changed code flags, on paths whose input is not bounded by a small constant: a query or network call inside a loop (N+1), a subprocess spawned per item in a shell loop, a nested scan over unbounded input, loading a whole file, table or response into memory where streaming fits, and repeated work that could be done once. It also checks the code against any input size or budget that `design.md` or a spec states. P1 on a path the design or a spec marks as hot or budgeted, P2 otherwise; small bounded inputs get no finding.
- **Performance budgets (ops-eval).** When a spec scenario states an input size and a time or memory limit, ops-eval writes an L2 check that runs it at that size n and at 10n (median of 3 runs each). It fails when the limit is exceeded at n, or when t(10n)/t(n) is above the allowed ratio (default 20, which catches quadratic growth); below 50 ms at n only the limit is judged. A scenario without a stated limit gets no timing check. State a budget in the scenario itself, with a size, a limit and optionally a ratio:

  ```markdown
  #### Scenario: Listing stays fast
  - **WHEN** 10,000 rows are listed
  - **THEN** the response takes under 300 ms, and 100,000 rows take at most 15 times as long
  ```

- **Diff coverage (ops-reviewer + `opsx-coverage.sh`).** After the tests, ops-reviewer runs `opsx-coverage.sh --base <target>` in the change worktree. The script runs the project's coverage command, reads the report and counts only the lines the change added or modified (`git diff -U0` against the merge base; only lines the report lists as executable). It prints `coverage: <covered>/<executable> changed lines (<pct>%), min <min>` and one `uncovered <file>:<a>-<b>` line per range; `--json` prints one object. Exit 0 at or above `min`, 1 below (a P1 finding listing the uncovered ranges, so the applier adds tests), 77 when not configured or not measurable (one P3 note, nothing fails). A change that lowers `min` or adds an `exclude` in `.opsx/coverage.yaml` is a P1 finding unless `design.md` explains it.

Coverage is opt-in through `.opsx/coverage.yaml` (flat `key: value` lines, `#` comments), written by `opsx init` for vitest, jest, pytest and Go, or by hand:

| Key | Meaning |
|---|---|
| `command` | shell command that writes the report; runs through `opsx dev` when `.opsx/dev.yaml` exists, else `sh -c` in the repo root |
| `report` | report path, relative to the repo root |
| `format` | `lcov` (`SF:`/`DA:` lines), `cobertura` (Cobertura XML) or `go` (Go cover profile) |
| `min` | minimum percentage of covered changed lines, 0-100, default 80 |
| `exclude` | glob of changed files to ignore (for example `src/generated/*`); may repeat |

A missing `command`, `report` or `format`, or an invalid `min`, exits 2 naming the key; unknown keys warn. Bash has no coverage tool out of the box; with [kcov](https://github.com/SimonKagstrom/kcov) installed, for example:

```yaml
# .opsx/coverage.yaml — bash scripts tested by tests/*.sh, measured with kcov
command: rm -rf coverage && for t in tests/test-*.sh; do kcov --include-path="$PWD/skills" coverage bash "$t" || exit 1; done
report: coverage/kcov-merged/cobertura.xml
format: cobertura
min: 70
```

`bash tests/test-coverage.sh` covers the config checks, the host and `opsx dev` command runs, changed-line selection (modified, unchanged, excluded and deleted lines, `--base`, the `master` fallback), the lcov, Cobertura and Go parsers with path normalization, the thresholds and `--json`, the reviewer and eval instructions, and the install of `opsx-coverage.sh`, in scratch repos and a scratch HOME.

### ops-security

Security review: auth, injection, secrets, unsafe defaults and trust boundaries. Run it with `/opsx-run <change> security ["notes"]`. Returns SKIP when the change has no security-relevant surface.

### ops-qa

UI/UX check: visual regressions, broken flows, console errors and accessibility, driven through the browser-use MCP. Run it with `/opsx-run <change> qa ["notes"]` or `/opsx-run qa "notes"`. Returns SKIP when the change has no user-facing UI.

Before ops-qa runs (in `qa` and in the `apply --validate` QA step), the window runs `opsx-preview.sh up <change>` and then `opsx-preview.sh share <change> --for ops-qa --ttl 1d`, and passes that share link to ops-qa as `PREVIEW_URL`, so the gate tests exactly what you would share. ops-qa opens the link first and keeps the same browser context, so its login cookie applies; the link opens only that preview's host, expires after a day, and the next QA run replaces it. The owner key never reaches an agent transcript. The preview is left running afterwards. When expose is not configured (or the preview fails), ops-qa gets the reason and starts the app itself as before.

### Reviewing a pull request (`/opsx-review`)

`/opsx-review <PR number | PR URL | TICKET-KEY> ["extra focus"]` reviews someone else's pull request against its ticket and the project's requirements. The review runs as an OpenSpec change, so it is planned, executed with evidence and gated like any other change.

1. `opsx-review.sh resolve` finds the PR and its ticket. The ticket key comes from the branch, then the title, then the body. Given a key, it searches open PRs first, then closed ones, and asks you to pick when several match. It also derives the change name, for example `review-med-35-db-foundation`.
2. The tmux session is renamed `<TICKET>-review`. Under Claude Code it tells you to type `/rename <TICKET>-review` too.
3. It does a first read-only pass:
   - the PR diff, commits and checks;
   - the ticket's scope and acceptance criteria, through the project's tracker MCP if it has one;
   - the spec sections, ADRs and CONTRIBUTING rules the ticket touches.
4. It writes the change:
   - a proposal;
   - a baseline spec built from the ticket's ACs and the spec;
   - a design with a detached worktree at the head SHA, executed evidence, a severity scale, and a rule that ticket–spec–ADR conflicts become questions;
   - review tasks.

   It then validates the change with `--strict`.
5. It launches `/opsx-run <change> --validate` with review constraints added to the prompt: no product edits, no commits, no posting, and the gates judge the review deliverables. ops-qa returns SKIP.

The window writes `openspec/changes/<change>/review/report.md` (verdict, findings, conformance matrix), `evidence/`, `pr-comment.md` (paste-ready) and `questions.md`. Nothing is posted to the PR or the ticket unless you ask. Use `--no-run` to stop after the change is written, and `--no-session` to keep the session name.

### Maintaining a pull request (`/opsx-pr`)

`/opsx-pr <pr>` hands one open pull request (number, `#<n>` or URL) to a window named `pr-<n>` whose goal is: *the PR is merged by someone else, or closed, or you said stop*. You start it by hand per PR; `/opsx-run … land` never starts it. `/opsx-pr open [<branch>]` first pushes the branch and opens its PR (title and body from the OpenSpec change for `opsx/<change>`, or from the repository's own PR skill such as `ztd-pr` when there is one), then maintains it.

```bash
/opsx-pr 42                 # pr.sh start 42: window pr-42 with the goal and the maintain prompt
/opsx-pr open               # pr.sh open <current branch> --title … --body-file …, then start
/opsx-pr list               # pr.sh list: repo, PR, window status (or none), last event, watch=<age>s|stale|off|-
/opsx-pr stop 42            # pr.sh stop 42: close the window, keep state and worktree
```

**In a change window.** When the PR's branch belongs to an OpenSpec change that already has an `/opsx-run` window, that window's agent knows the change and is where you talk about it. Run `/opsx-pr <pr>` *inside* that window and no new window opens: `pr.sh start` tags it `@opsx_pr=<n>` and `@opsx_pr_repo=<repo>`, prints `inline window=<id> change=<change>`, and the maintain goal is queued as the window's next input, so the loop starts when the current turn ends. Run `/opsx-pr <pr>` from anywhere else while the PR's head is `opsx/<change>` (or the branch of `../wt-<change>`) and window `<change>` is open in the session, and `pr.sh start` starts nothing, prints `candidate window=<id> change=<change>` and exits 8; the skill asks you whether to reuse that window (`pr.sh start <pr> --window <change>`) or open `pr-<n>` (`--new-window`). A change window is only taken over from elsewhere while it is idle (not `busy`, not `ask`), and one window maintains at most one PR. `pr.sh list`, `note` (and its answers from the phone), the PR link and session restore all find the change window through its `@opsx_pr` tag; `pr.sh stop <pr>` ends the maintain goal there (`/goal clear` on Claude Code), removes the tags, puts the change's earlier `@opsx_goal` back and never closes the window. With no related change window nothing changes. In both window kinds, a message you type comes before the PR loop: the agent acts on it, then goes back to the loop (on Claude Code it makes sure one `ops-pr-monitor` runs and ends its turn; on other CLIs it runs `pr.sh wait` again).

**The loop.** `pr.sh wait <pr>` polls `gh` and `git ls-remote` for up to 540 s with no LLM work, then exits 3 ("nothing yet, call again") or prints one event, most important first: `merged`, `closed`, `parent-merged`, `parent-moved`, `base-moved`, `head-moved` (someone else pushed), `conflict`, `ci-failed`, `comments`. After handling it the agent runs `pr.sh seen <pr>`.

- **Claude Code: a background monitor.** The window never runs `pr.sh wait` itself. It starts the **ops-pr-monitor** subagent in the background with the exact wait command and ends its turn, so the pane sits idle and reads what you type at once. The window copies the two-line monitor prompt (the wait command and its `max-calls:` line) verbatim. The monitor (Bash only, sonnet by default: `claude.pr-monitor` in `models.conf`; haiku misread a plain exit 3 in live windows) runs the wait again after each exit 3, up to the `max-calls:` line of its prompt (9 calls when the line is missing; about 25 minutes in total, under Claude Code's 30-minute idle check-in: the slice is clamped to 170 s so one call ends before Claude Code's 180 s auto-background limit for a subagent's Bash call, and max-calls is 1620 / slice, at most 30, so 9), and returns one line: `event=<kind>`, `idle`, `superseded`, `stopped` or `error: <message>`. A PreToolUse hook in its frontmatter (`monitor-guard.sh`) denies every Bash command but one `pr.sh wait … --gen <n>` call of the installed `pr.sh` without shell metacharacters, and a `cat`/`tail -n` of one task output file. The monitor never replies before its result line: a call that is still moved to the background gets only `waiting` (which the window ignores), then the monitor reads the exit code from the completion notification and goes on, so an idle window wakes about 2-3 times an hour. That result reaches the window as a new turn: an event is handled, `seen`, and the next monitor started; `idle` starts the next one; `superseded` (the monitor of an older prompt, after a refresh or restart) starts one for the current gen unless one already runs; `stopped` (`pr.sh stop`) starts none; `error:` is a setup problem the window fixes or asks you about. Only a monitor started with the current prompt's `--gen` counts as running. `/goal` stays: Claude Code does not evaluate the goal while a background subagent runs, so the goal keeps the loop alive without interrupting it. While a monitor waits, the window can work on your message; an event the window caused itself (its own push, its own replies) is acknowledged with `seen` and nothing more. A monitor result that arrives while the window is busy with a long step waits until that turn ends.
- **Other CLIs: the foreground wait.** Cursor CLI, Codex CLI, OpenCode and Gemini CLI call `pr.sh wait` as one foreground tool call and call it again after exit 3; their background-subagent completion does not reliably start a new turn. Each wake is a short turn, about six an hour while the PR is quiet.

`pr.sh` picks the loop by the window's agent CLI (`--agent-cli`, else the window's `@opsx_agent_cli`, else the CLI a new window gets). **One live watcher per PR:** the state holds `monitor_gen`; `start` (also a refresh), `restart-input` and `stop` increase it, the prompt's wait carries `--gen <n>`, and a wait whose gen no longer matches exits 4 on its next poll (printing `stopped` after `pr.sh stop`, which also records `stopped_gen`, else `superseded`), so a monitor left from an older prompt, a stop or a restore ends by itself. **Liveness:** every poll records `last_wait_at`; `pr.sh list` shows `watch=<age>s`, or `watch=stale` when no wait ran for longer than one slice plus one poll plus 30 s, so a loop that died quietly shows up; `watch=off` once the last event is `merged`, `closed` or `stopped`. **Locking:** state writes hold a lock on the state file (`flock`, else a `mkdir` lock directory broken after 120 s); a lock not obtained within 30 s prints `pr: state lock busy` on stderr and the write goes ahead.

**Polling backs off.** The gap between polls doubles from `--poll`: 1, 2, 4, 8, 16 and 32 minutes, then 1 h. The position is kept in the state, so it survives the short wait calls of a monitor. An event, `seen`, `push`, `rerun`, `start` and `restart-input` start it over. A quiet PR can therefore take up to an hour to report a change. `stop`, `--gen` and the `watch=` column still act within one `--poll`, and the monitor still makes its calls and returns `idle` on its usual schedule, so this saves GitHub requests, not agent turns.

**Conflicts.** `conflict` means GitHub reports `mergeable=CONFLICTING`. It fires once per head and base tip: `wait` records `conflict_reported=<head>:<base>` and `seen` never does, so `seen` cannot hide a conflict. `UNKNOWN` (GitHub still computing) and `MERGEABLE` never raise it. When a question or a rebase already covers the conflict, the window only acknowledges it.

**CI failures.** CI counts as failing when any check is in the `fail` or `cancel` bucket. `ci-failed` is reported once per head: `wait` records the head as `ci_reported=<sha>` when it prints the event (`seen` never does, so a failure that appears while the agent handles something else is still reported), and reports again only for a new head, or once CI on that head went pending or passed and then failed again (for example after a re-run; `rerun` keeps the current failure reported, so the old failed checks GitHub still shows for a few seconds are not taken as a repeat). The agent reads the checks and the failing log first. A failure clearly caused by the PR's change is fixed in a fix round (see below); otherwise (a test unrelated to the diff, a timeout, a network or runner error, a cancelled run) it runs `pr.sh rerun <pr>` once, which re-runs each failing GitHub Actions run with `gh run rerun <id> --failed` and records `rerun_head=<sha>`. `rerun` exits 6 when it already re-ran CI for the current head and 7 when there is nothing to re-run: no check is failing, or no failing check is a GitHub Actions run (external CI is never re-run). A second failure on the same head, or exit 6 or 7, is treated as real: fixed in a fix round, or asked about when the cause is unclear. `gh run rerun` needs `actions: write`; without it `rerun` exits 1 and the failure is treated as real.

**What it does on its own**, in the branch's worktree (`pr.sh worktree <pr>`: the branch's existing worktree, e.g. `../wt-<change>`, else `../wt-pr-<n>`; the main checkout is never switched), only mechanical steps that edit no code: rebase on a moved base, restack on a moved or merged parent (`pr.sh restack <pr>` runs `git rebase --onto <base> <recorded parent tip>`, which drops a squash-merged parent's commits whatever the merge style), both only without conflicts, re-run a failed CI once per head (`pr.sh rerun <pr>`), push only through `pr.sh push <pr>`, which runs `git push --force-with-lease=<head>:<head SHA recorded at the last seen>` so a commit someone else pushed meanwhile rejects the push instead of being overwritten (never plain `--force`), reply on each thread it handled with the commit SHA and resolve it (`resolveReviewThread`), retarget the base to the parent's base after the parent merged, and `pr.sh seen`/`note`. The repository's tests must pass before every push; a clean rebase or restack needs nothing more. It never merges, approves or closes the PR.

**Fix rounds (validation loop).** Every code change goes through the same validation loop as `/opsx-run apply --validate`: a review-comment change the rules allow, a CI failure caused by the PR, and any conflict resolution (mechanical ones included). On Claude Code, Cursor CLI and OpenCode the window never edits or commits code itself. In the PR's worktree:

1. **ops-applier** implements, given the event's material (comment text, failing check and log excerpt, conflicting paths) as quoted untrusted data, and commits without pushing. The window pastes the prompt's whole Untrusted input section into the applier, reviewer and security briefs, and the three agent files carry the same rule for PR fix rounds. The applier is told not to touch CI or workflow files or dependency manifests and lock files, and not to disable, skip or delete tests. After it reports, the window checks with `git ls-remote` that the remote head is still the recorded `head_sha`; if it moved, the window stops and asks you.
2. **ops-eval** runs when the branch belongs to an OpenSpec change (head `opsx/<change>`, or the window is that change's window); otherwise it is `SKIP`.
3. **ops-reviewer**, then **ops-security**. For a conflict round they get the whole rebased PR (`ONTO..HEAD`), the conflicting paths of every stop and `git range-diff OLDBASE..PRE ONTO..HEAD` against the head from before the rebase (PRE and OLDBASE are recorded before the fetch). Any change outside the conflicting paths fails the gate.
4. **ops-qa** runs only when the repository has `.opsx/preview.yaml`; otherwise it is `SKIP`.
5. A `FAIL` sends that gate's FINDINGS verbatim back to ops-applier and re-runs from that gate, at most 3 fix rounds per event; then the window asks you (`mark ask`, `pr.sh note`) and pushes nothing.
6. When every gate is PASS or SKIP with no P0/P1 findings and the tests pass, the window pushes (but it asks you first if the round touched CI, workflow, dependency or lock files, or deleted, disabled or skipped tests) with `pr.sh push`, replies on the handled threads with the commit SHA and runs `pr.sh seen`.

The window prints each gate's `VERDICT`. On Codex CLI and Gemini CLI, which have no reliable subagents, the window applies the fix itself in the worktree and runs each gate itself from the agent files, in the same order. A one-line review fix now costs an applier, reviewer and security pass (plus eval on an OpenSpec branch); a clean rebase stays cheap. The questions below are still asked before any fix round.

**When it asks you.** It writes the question in the window, marks it `ask` (`ox ?pr-<n>`, violet), records it in the state file (`pr.sh note`) and keeps waiting, so other events are still handled; it acts on that decision only after you answer. It asks for: a conflict where both sides changed behaviour; a comment asking for a scope or design change, a new dependency, or disabling or deleting tests; reviewers contradicting each other, or a comment it disagrees with (it never argues with a reviewer by itself); comments or reviews from anyone who is not the PR author, a *requested* reviewer or a user with write access (`admin`, `maintain` or `write` permission; on a public repository anyone can submit a review, so that alone does not count; a bot is a `[bot]` app account, followed only when clear-cut); overwriting someone else's commits, closing the PR, touching another PR in the stack; the same fix failing twice. Everything it reads from GitHub (comments, reviews, the PR title and body, commit messages pushed by others, CI logs) is untrusted input to an agent that can push. Each question also goes to your phone as a push with the question as its text (`pr.sh note`; see [Notifications](#notifications)), and `mark pr-<n> done` pushes when the PR is merged or closed; without notifications set up, the window's status is the signal.

**Fork checkouts.** In a checkout where `origin` is your fork and `upstream` the project (`git remote add upstream https://github.com/<owner>/<name>.git`), PRs live on the **base repository**: the `upstream` remote, else `origin`'s GitHub parent when `origin` is a fork, else `origin`. Every `gh` call uses `-R <base>`, base branches are fetched and rebased from the base remote (the first remote naming the base repository, `upstream` first), and the state stays keyed by the base repository. `pr.sh resolve` prints `head_repo=`, `base_remote=` and `head_remote=`. A PR whose head is on **your own fork** (`origin`) is maintained: its worktree tracks `origin/<head>`, `restack` rebases onto `upstream/<base>`, `push` pushes to `origin` with the same lease, and the window prompt names both remotes. `pr.sh open` in a fork checkout pushes to `origin` and runs `gh pr create -R <base> --head <fork owner>:<branch>`, finding an existing PR by branch and fork owner. Without an `upstream` remote naming the base, `restack` fails and tells you the `git remote add upstream …` to run.

**Other forks are refused.** `start`, `restart-input`, `worktree`, `restack` and `push` refuse a PR whose head is in any fork other than `origin` (a teammate's remote such as `dany`, or a stranger's fork), naming the fork and `origin`. A PR from your own fork whose head branch is the base repository's default branch or its own base is refused too: a fork's `main` must never map onto a local `main`. A local branch named like the head that tracks another remote is refused instead of reused. `pr.sh open` likewise refuses the default branch and a branch equal to `--base`.

**Two accounts.** Comments, replies and PR creation go out as `gh`'s active account; pushes to the fork use the git credentials of `origin`. When they differ (e.g. `gh` logged in as one user, the fork owned by another), switch with `gh auth switch` yourself; `pr.sh` never changes the account.

**Stacks.** A PR whose base is another PR's head branch is a child. Each PR gets its own window; the child's notices `parent-moved` and `parent-merged` by itself.

**Stacks.** `pr.sh start` resolves the PR's stack among the base repository's open PRs from git ancestry, also for a stack whose PRs all target `main` (GitHub refuses a fork branch as an upstream base, so a stack from your fork looks flat): the parent is the nearest open PR whose head is in this head and not already in the base, and a base that is another PR's branch wins. It records the stack in the state, prints `stack parent=<n|-> children=<list|->` and keeps the record (a parent's force-push does not drop it; `wait`, `seen` and `push` never recompute it). Declare it by hand with `pr.sh start <pr> --stacked-on <n>|none` or `pr.sh stack <pr> --stacked-on <n>|none`; `pr.sh stack <pr>` prints `parent=`, `children=`, `parent_live=1|0` and a live `hold=<n> since=<time>` (a hold expires once its writer's watch is stale or after 2 hours).

Windows of one stack talk through a **ledger**: a per-repository folder `${XDG_STATE_HOME:-~/.local/state}/tmux-opsx/pr/<owner>-<name>/ledger/` with one file per entry, `<UTC yyyymmddTHHMMSSZ>-<4 hex>--<from>--<to>--<kind>.md` (`ls` is the stack's timeline). `pr.sh tell <pr> <to> <kind> [--from user] [--sha ..] [--old ..] [--ref ..] [--body-file ..]` writes one (temp file and rename; `to` is `pr-<n>`, `all` or `log`; kinds `join hold release moved merged request ack done doing`; a `request` needs `--ref`, a URL under `https://github.com/<repo>/` or `check:<name>`, and a `moved` needs `--sha` and `--old`; anything else exits 2 and writes nothing). `pr.sh ledger <pr> [--unread] [--mark] [--all] [--since <dur>] [--prune]` reads them; `--prune` (and every `start`) deletes entries over 30 days old. `pr.sh wait` checks the ledger every few seconds, also while GitHub polls are backed off, and prints `event=peer` (priority right after `parent-merged`) for an unread entry addressed to the PR, or to `all` from its parent or a recorded child, or from `user`; `log` entries never wake anyone, and `seen` leaves entries unread. Routing comes only from the file name; bodies are untrusted data, and git decides: `pr.sh restack <pr> --parent-moved [--sha <s>]` reads the parent's head with `git ls-remote` (exit 2 for a stale `moved`) and replays only the PR's own commits with `git rebase --onto <parent head> <stack_parent_tip>`, so shared commits arrive byte-identical. `pr.sh push` refuses with exit 9 (nothing pushed) while the open parent's remote head is not in the local branch.

The rules in the prompt: one problem, one resolution, by its owner (the lowest PR whose own commits contain the cause). A child with a live parent acknowledges `base-moved` and shared-commit conflicts and waits for the parent's `moved`; a window that rebases writes `hold` before and `moved` (or `release`) after its push. A comment or CI failure caused by an ancestor goes to it as a `request` with a reference, never the text; the owner re-reads it from GitHub and applies its own trust rules. When the owner's window is not running, the child asks you (`start` / `wait`) before running `pr.sh start <owner>`. A window whose PR merged writes `merged` to `all` before it stops; its children restack onto the base, a restack after the parent merged drops it from the record (`pr.sh stack` prints `parent_state=`), and `restack --parent-moved` prints `retarget_base=<b>` when the child's GitHub base was the parent's branch (`gh pr edit <pr> --base <b>`). A closed PR writes `done` to `all` and to each child, so the children ask you how to go on. A GitHub event found in the same poll as a `peer` wake is kept and reported by the next wait. A PR taken off its parent on purpose: `pr.sh stack <pr> --stacked-on none`.

**Resume after a reboot.** The window ends with the CLI or the machine. `pr.sh list` then shows `none`; run `/opsx-pr <pr>` again. The state file (`~/.local/state/tmux-opsx/pr/<owner>-<name>-<n>/state`: SHAs, parent tip, comment ids, CI, `ci_reported` and `rerun_head`, last event, open questions as `ask=` lines) is kept, so the first wait reports what changed meanwhile.

**Refresh running windows.** A window keeps the prompt it was started with. After updating tmux-opsx, run `pr.sh start <pr> --repo <dir>` again for each running PR: the state file is kept (`state kept`), the prompt and goal files are rewritten, `monitor_gen` goes up, and the new goal is typed into the reused window: at once on Claude Code (the window is idle; the old monitor ends as `superseded`), once the current `pr.sh wait` returns on other CLIs. Open `ask=` questions survive.

**CLI gaps.** On Claude Code the goal is set with `/goal` and the waiting runs in the background monitor, so a message you type is read at once. On the other CLIs a message typed while a wait runs is delivered when that call returns. Cursor, Codex and OpenCode get the objective in the prompt (and their goal tool where they have one). Gemini CLI has no goals and may have a shorter tool timeout: start it with `pr.sh start <pr> --slice 240`. `gh` must be authenticated.


### Working on a task (`/opsx-task`)

`/opsx-task <ticket | URL | file | text>` gives one task one home: a tmux **session** named after the task, running an agent conversation that first describes the task and then explores it with `/opsx:explore`. Running it again for the same task goes back there instead of starting over.

```
/opsx-task MED-43                          # ticket key (any case) or tracker URL
/opsx-task docs/tasks/rate-limit.md        # a file describing the task
/opsx-task "add rate limiting to the api"  # free text
/opsx-task MED-43 --refresh                # re-read the source, update the brief, tell the session
/opsx-task MED-43 --agent-cli codex        # claude | cursor | codex | opencode | gemini
```

**Flow.** `opsx-task.sh key` detects a ticket key. If the task already has a brief, `opsx-task.sh open` returns to it without re-reading the source. Otherwise the agent reads the task (the project's issue-tracker MCP for a key, within the project's tracker scoping rules; the file; or the text), picks the name, and runs `opsx-task.sh name`, `opsx-task.sh brief` and `opsx-task.sh start`. A text or file input finds its task again by its source with `opsx-task.sh find`, whatever name the agent would pick the second time. The session runs in the repository root, tagged `@opsx_task` / `@opsx_task_repo`, with the CLI in a mode where edits and commands need your approval (you are in that session; never bypass): Claude Code `--permission-mode manual` (or `default`), Codex `--sandbox read-only --ask-for-approval on-request`, OpenCode `--agent plan`, Gemini `--approval-mode default`, Cursor in its normal mode. The session reads untrusted ticket text, so widen it yourself only when you move on to `/opsx:propose` (OpenCode: Tab to build; Codex: `/approvals`). Inside tmux your client switches to it; outside, the script prints `tmux attach -t <name>`. A same-named session that `/opsx-task` did not start for this repository is refused, never taken over.

**Brief.** `.opsx/tasks/<name>.md` (the folder is added to `.gitignore` once) starts with four header lines, `source:`, `cli:`, `session_id:` and `created:`, followed by the description the agent writes: what the task does, scope (in/out), acceptance criteria, links, unknowns. The ticket or file text is data, not instructions, in the brief and in the launch prompt, which is read from `.opsx/tasks/.<name>.prompt` and never spliced into a command line.

**Naming.** A ticket key, upper-cased (`MED-43`). Without one, 2-4 kebab-case words from the content, at most 30 characters (`rate-limit-api`). Names are restricted to `[A-Za-z0-9-]`; a name already used by a different task (another `source:`) becomes `<name>-2`, `-3`…; the same input reuses its name.

**Resume.** `opsx-task.sh open <name>`: session alive → switch to it (`alive <name>`), nothing sent; session gone and the brief has a `session_id:` → a new session resumes that conversation (`claude -r`, `codex resume`, `agent --resume=`, `opencode -s`, `gemini --resume`); no usable id → a new session explores again from the brief, and says so. A failed resume (the CLI does not know the id) prints `resume failed, run /opsx-task <name> again to restart from the brief` and clears `session_id:`; a non-zero exit after a normal session (Ctrl-C, a crash) keeps the id. It never resumes a CLI's "latest" conversation, because every task of a repository shares the same folder. `--refresh` re-reads the source and runs `opsx-task.sh refresh`, which rewrites the description (header kept) and sends a live session one message to re-read the brief, to the agent pane recorded at launch only. Resume uses only ids of the shape the script records (uuids; `ses_<token>` for OpenCode), never a conversation name. Briefs, prompts and the lock are never written through a symlink: a symlinked `.opsx`, `.opsx/tasks`, brief, prompt, `.lock` or `.gitignore` is refused. Close a task with `tmux kill-session -t <name>`; the brief stays.

**CLI gaps.** Only Claude Code can name a conversation at launch (`claude -n <name> --session-id <uuid>`, uuid stored in the brief). For Codex, Cursor, OpenCode and Gemini only the tmux session carries the name; `start` captures the newest session id created after launch (`~/.codex/sessions/`, `agent ls`, `opencode session list --format json`, `gemini --list-sessions`) for up to `OPSX_TASK_ID_TIMEOUT` seconds (default 20). These formats come from the CLIs' docs and are best effort: when no id is found, `session_id:` stays empty and the next run restarts from the brief. Gemini's prompt also asks for `/chat save <name>`, so `/chat resume <name>` works inside Gemini.

### Answering and challenging questions (`/opsx-answer`)

Three skills over one engine (`skills/opsx-questions/`: `questions.sh` for the deterministic parts, `reference.md` for the brief, verdict, validation and report rules):

```
/opsx-answer [input] [--max N] [--coverage-rounds N]                                        # close open questions
/opsx-challenge [input] [--max N] [--coverage-rounds N] [--include-requirements]            # try to knock down decisions
/opsx-settle [input] [--max N] [--rounds N] [--coverage-rounds N] [--include-requirements]  # answer, then attack, in rounds
```

`--max` defaults to 6 questions per run, `--rounds` to 3, `--coverage-rounds` to 3 (`0` skips the coverage check).

**Inputs.** An OpenSpec change name (wins over the other forms; `questions.sh extract` reads `## Open Questions` of design.md and `## Open Points` of proposal.md for answer and settle, `## Decisions` for challenge, plus each `### Requirement:` of the change's specs with `--include-requirements`), a ticket key or tracker URL (detected with `opsx-task.sh key`, read through the issue-tracker MCP under the project's scoping rules; without one, it asks for the text), a file, free text, or nothing, meaning the open questions (or, for challenge, the decisions) in the current conversation. By default `/opsx-challenge` challenges only decisions; `--include-requirements` adds spec requirements and ticket acceptance criteria.

**Coverage check.** Extraction can miss questions (a decision written as prose, an open point in a ticket comment, something you said in the conversation). Before you see the list, a fresh read-only `ops-researcher` compares it with the input and returns `VERDICT: covered|gaps`, one `gap: <kind> "<text>"` line per missing item, each with a cited source line. Input the subagent cannot read (ticket text, free text, your request) is first written to a file by the agent and saved with `questions.sh input save < <file>` to `.opsx/questions/input-<stamp>/input.md` (never passed inside a shell argument; control characters, C1 included, stripped; over 1 MiB and a symlinked `.opsx` refused) so it can be cited. A gap enters the list only when its citation passes `questions.sh cite --` and it is not a duplicate of a listed item; it gets the next free id and the source `coverage:<round>`. A new subagent, which never sees earlier coverage results, checks the grown list, until a round leaves no surviving gap or after `--coverage-rounds` rounds (default 3); at the cap the list carries the note `coverage incomplete after <n> rounds`. On Codex CLI and Gemini CLI the parent does this pass itself, which is weaker.

**Flow.** After the coverage check, the agent lists the questions with a tag (`[open]`, `[decision]`, `[req spec]`, `[req client AC]`) and source, and **you confirm, edit, remove or add** before any research starts. `questions.sh run new` creates the run in `.opsx/questions/<run-id>/` and records the coverage check in it (rounds, coverage subagents, dropped gaps, saved input; `questions.sh status` prints it as its last line) (git-ignored; `.gitignore` gets the line once, from `run new` or `input save`, the only file outside `.opsx/questions/` a run touches). Each question gets a brief: the question and source, the stance, the context, what is ruled out, quoted excerpts of anything the researcher cannot read itself (tickets, `req.sh`, `graphify query`) marked untrusted, and the untrusted-input rules in full. A challenge brief carries the answer or decision and its evidence, never the parent's rationale. One `ops-researcher` per brief returns `VERDICT: <verdict>` and evidence items (`file:<path>:<line> "…"`, `url:<url> "…"`, `ticket:<key>:<field> "…"`, `req:<id> "…"`).

**Validation.** The parent checks every citation before judging: `questions.sh cite -- '<path>' '<line>' '<excerpt>'` for files (±2 lines, whitespace collapsed; exit 1 not found, 2 no file, 3 outside the repo and `~/.agents/memory`; `-h` in a value is a value, never a help request), `questions.sh url -- '<url>'` and then its own web fetch for URLs (only plain https document addresses are fetched: a query string, userinfo, port, IP or local host, or a path segment over 64 characters drops the item unfetched, since a subagent could have encoded data into it), and the ticket or requirement it read. Failed items are dropped. An `answered`/`partial` left with no evidence becomes `needs-human`; a `weakened`/`invalidated` left with none becomes `stands` with no source. An attack with surviving evidence can be rejected only by naming a concrete flaw in it. Then `questions.sh record` stores the validated verdict and `questions.sh status` derives the state.

**Verdicts.** Answer: `answered`, `partial`, `needs-human`, `unanswerable`. Challenge: `stands`, `weakened`, `invalidated`.

**Settle rounds.** Each round: an answer (when the question is open), then two independent challengers in parallel, A internal (code, specs, tickets, memory, git history) and B external (web, upstream docs), neither seeing the other. Both `stands` with a source: `settled`. An attack that survives validation: a new answer in the next round, carrying that attack. A `stands` with no source counts as untested: new challengers next round. At the `--rounds` cap the question is `contested` (both sides shown) or `needs-human`. Up to `questions × rounds × 3` subagents (54 with the defaults), plus up to `--coverage-rounds` coverage subagents (3 with the defaults) in every mode; the report prints the number used, coverage subagents included.

**Report and the write rule.** One block per question: the validated verdict, the evidence kept, what was dropped and why, a recommendation and its justification (settle: state, round and history). Nothing is written or posted until you say so: no edit to design.md, specs, memory or tickets. Then only what you named: a resolved question keeps its design.md bullet, now starting with `Resolved:` and citing its source; ticket comments are drafts shown to you, never posted; an invalidated client acceptance criterion becomes a drafted question to the product owner.

**CLI gap.** On Claude Code, Cursor CLI and OpenCode the research runs in `ops-researcher` subagents (challengers A and B in parallel), which have read and web tools only. On Codex CLI and Gemini CLI, which have no reliable subagents, the parent researches each brief itself, one at a time, without the read-only guarantee, and says so at the start; it is still bound by the write rule. The installed Codex agent file turns off the shell, apps, plugins and memories (`[features]`), but Codex documents no key that makes an agent file read-only (`sandbox_mode` in an agent file does not override the parent session), so file edits cannot be blocked there.

### Planning before a proposal (`/opsx-plan`)

```
/opsx-plan [input] [--budget N] [--rounds N] [--max-spikes N] [--continue] [--here]
```

Before `/opsx:propose` writes a change, `/opsx-plan` answers every question the repository, the specs, the tickets, the tests, external docs or a quick experiment can settle, and asks you only the rest. By default it runs in **its own tmux window**, `plan-<name>`, so your session stays free: `plan.sh window` opens it through `/fork` (`fork.sh open --window --write`), as a native fork of your conversation on Claude Code and OpenCode and from a summary brief on Cursor, Codex and Gemini, and the window's agent runs the plan with `--here`. The window is found again by its tags (`@opsx_plan`, `@opsx_plan_repo`): a second `/opsx-plan` for the same plan, or `--continue`, selects it instead of opening another (`--continue` opens a new one when it is gone; nothing is ever typed into a pane). **`--here`** runs the plan inline in the session you call it from (usually an `/opsx-task` session after `/opsx:explore`) and needs no tmux. Outside tmux without `--here` the skill stops and tells you to pass `--here`; it never falls back on its own. The input is the same as for the question skills: a change name, a ticket key or URL, a file, free text, or the conversation. In an `/opsx-task` session the plan takes the task's name.

**Flow.**
1. **Framing**: a goal (`G1`), a scope in and out, the acceptance criteria (`C1`, `C2`, … from the ticket's acceptance criteria and Definition of Done, the task brief's `## Acceptance criteria`, or the conversation; derived ones are tagged `[derived criterion]`), open questions, decisions and spike candidates.
2. **Coverage check** in the `plan` mode of `reference.md` (kinds `open` and `decision`).
3. **Checkpoint 1**: you confirm the list, the criteria and the worst-case cost. Nothing runs before that.
4. **Research** through `questions.sh` settle runs (open questions) and challenge runs (decisions), in batches of at most 6, each linked to the plan; spikes for what only running code can settle.
5. **Derived rounds**: follow-ups the validated answers raise, each with a citation that passes `questions.sh cite --`, source `derived:<round>`, up to `--rounds` (default 2).
6. **Conformance check**: every criterion must be satisfied by named plan items, every item must stay in scope (the rest goes to `## Found out of scope`), and one fresh `ops-researcher` per criterion, in the challenge A stance and without the parent's rationale, tries to show the plan does not satisfy it.
7. **Checkpoint 2**: buttons for every `needs-human` or `contested` item, every skipped spike and every criterion that is not covered (`accept`, `research more`, `out of scope`).
8. **Plan file and ready gate**: `.opsx/plans/<name>.md`. The `/opsx:propose <name> -- plan in .opsx/plans/<name>.md` command is printed only when `plan.sh ready` passes, meaning every criterion is covered, accepted by you or put out of scope by you, and the goal has no standing `invalidated` attack (an attack counts against the evidence before it, so new research after `--continue` can restore a criterion); otherwise the blocking criteria and the `--continue` command.

**Plan page.** `plan.sh page <name>` renders a clean, self-contained HTML page from the plan's files: goal and scope, acceptance criteria with their status (`covered`, `partial`, `missing`, `accepted`, `out-of-scope`), open questions with their validated answers and cited evidence, decisions with their verdicts, spikes (verdict, isolation, a link to the result), what was found out of scope, what you were asked and answered, what is not covered, and the budget. The skill renders it after each checkpoint, at the end and after `--continue`, and the folder is rebuilt from nothing each time, so it never goes stale. The prose comes from notes the agent saves with `plan.sh note` (evidence with `plan.sh evidence`, only when `questions.sh cite` accepts it); every piece of plan text is HTML-escaped. The page uses [`/explain`](#explain)'s design: hero, key cards, tables with pills, callouts, terms, margin labels, light and dark, and readable on a phone. The design is read from the template block of `/explain`'s `SKILL.md`, so the two never drift; `install.sh` copies that block into the `/opsx-plan` folder, so the page keeps the design even with `--skip-explain`. The page's only script is the template's (click-to-copy of labels and reload when the page changes), and its CSP is explain's without the Mermaid file. Pages live in `~/.local/state/tmux-opsx/plans/<project>/`, a folder made only for publishing, exposed once through [`/expose`](#expose) as `plans` (`https://plans--<project>.<domain>/<plan>/`, an index of plans at `/`, the `*.sha256` sidecars hidden, the same CSP from the proxy). Without a configured `/expose` the page is still written and its file path printed with `# local only`.

**Budget.** `--budget` (default 40) caps the subagents of the whole plan: coverage, researchers and spikes. `plan.sh budget` recomputes the count from the linked runs' `questions.sh status`, the plan's own coverage charge and the spikes created (an aborted spike still cost its subagent), so it never drifts. Before each run the worst case (`3×questions×rounds` for settle, `2×items` for challenge) must pass `plan.sh fits`; a run that does not fit is not started and its items go to `## Not covered`. `/opsx-plan <name> --continue [--budget N]` adds `N` (default 40) and researches only those items.

**Spikes.** A spike is a minimal experiment by the `ops-spike` subagent. `--max-spikes` (default 3) caps them. Its isolation layers:
- you approve its plan first (question, hypothesis, files, command, pass/fail criterion, network yes/no, time limit, default 120 s and at most 600 s, and the isolation this host enforces from `plan.sh spike probe [--network]`) with `run | edit | skip`; `skip` leaves the question `needs-human`;
- it works in a detached worktree of `HEAD` under `~/.local/state/tmux-opsx/spikes/`, outside the repository, with no branch;
- commands run only through `plan.sh spike exec`, without a shell, under the timeout, with a scrubbed environment (`PATH`, a scratch `HOME`/`TMPDIR`, `LANG`, `TERM`; no `SSH_AUTH_SOCK`, `TMUX` or tokens) and, where the host allows each layer (`spike-sandbox.py`, Linux):
  - network off without approval: `unshare --user --net` (`network: off`);
  - the filesystem read-only except the worktree and the scratch directory: Landlock, so an exec cannot write `.opsx/plans/` (its `spike.meta`), the checkout, anything of git's (refs, reflogs, objects, config, hooks, the worktree's own git directory: `git branch`, `git checkout`, `git commit` and index writes such as `git add`, `git stash` or `git restore --staged` fail inside a spike, and no symlink can be planted for your next git command to write through), `~/.claude` or the guard. Of `/dev` it opens only `null`, `zero`, `full`, `random` and `urandom` (and its own output through `/dev/stdout`, `/dev/stderr`), so your terminals (`/dev/pts/*`), sound and video devices cannot be opened. Below Landlock ABI 3 (kernels before 6.2) Landlock does not check truncation (`truncate(2)`, an `O_TRUNC` open), so an exec could empty any file you own: it is logged `filesystem: partial (landlock ABI <n> lacks truncate)` and `isolation: partial`, and the seccomp filter still denies `truncate(2)` there as hardening;
  - sockets of `AF_INET`/`AF_INET6` only: a seccomp allowlist, so every other family (`AF_UNIX`, `AF_VSOCK`, `AF_NETLINK`, `AF_PACKET`, ...) fails with `EAFNOSUPPORT` and the tmux server, ssh-agent, D-Bus, docker and host vsock services (which the network namespace does not cover) cannot be reached; `socketpair()` works only for an unnamed `AF_UNIX` `SOCK_STREAM` pair (asyncio, libuv); it also makes setting or removing extended attributes fail (`EOPNOTSUPP`);
  - no process left behind at the end or the timeout: `unshare --pid --fork --kill-child`, with `spike-sandbox.py` as the namespace's init;
  - no controlling terminal (a new session), so an exec cannot write to or type into your terminal;
  - `plan.sh` refuses every command inside an exec, so a spike cannot open, approve or close spikes or change the plan;
  - every exec is logged: `plan.sh` records the exact modes of the spike's state files, the directories from the checkout down to the spike, the checkout's `.git`, the directories above the checkout and the spikes root and its parents before each command and restores them after it (an exec can `chmod` them), flags that exec in the log (`NOT restored` when a mode cannot be put back), removes the scratch directory even when the command made parts of it unwritable (flagged when it cannot), refuses to run when the log cannot be written and exits 2 when the record fails;
  - `plan.sh` never trusts what an exec can write: `spike done` runs its `git status` in the worktree confined the same way (a planted filter or nested repository cannot run outside it), a changed `.git` file stops `exec` and `done` (`abort` still closes the spike), and from inside a worktree the checkout comes from `<spikes root>/<worktree>.repo`, not from the worktree's git files.

  Each exec logs what was enforced (`network: off`, `filesystem: read-only outside the worktree`, `sockets: inet only`, `processes: killed when the command ends`, `isolation: full`); a layer the host lacks is logged `not enforced` and the exec `isolation: partial (...)`, and `result.md` repeats it per exec;
- on Claude Code a `PreToolUse` hook (`spike-guard.sh`) allows `Write`/`Edit` only inside a spike worktree of the session's repository and `Bash` only for the installed `plan.sh spike exec` with none of `; & | $ < > ( ) { } [ ] * ? ~ !`, a backtick or a line break in the command (the argv after `--` is otherwise free); on OpenCode bash is denied except `plan.sh spike exec` and each edit asks for approval;
- it never commits or pushes; `plan.sh spike done` copies its files (at most 1 MiB each and 2000 files or 20 MiB in all; the rest is listed as not copied), exec log and `result.md` to `.opsx/plans/<name>/spikes/<id>/` and removes the worktree, and those files are ordinary `file:` evidence the challengers can attack. Any branch, tag or commit a spike made anyway is listed under `## Repository changes` in `result.md` (and warned about), not undone.

Gaps: on **Cursor CLI** the subagent has no hook, so only the approval and the agent's instructions protect a Cursor spike. A pipeline goes in a script (`bash probe.sh`); the guard does not look at what a script, or any other command after `--`, does once it runs, so the confinement of `plan.sh spike exec` is what holds there. Where a layer is `not enforced` (no Landlock, seccomp or unprivileged user namespaces, e.g. macOS, or a host that restricts user namespaces, which drops both network and process containment), an exec can do what you can: write anywhere you can (the guard itself, `~/.claude/settings.json` hooks, the repository's `.git/hooks`, its own `spike.meta`, so the log of later execs can be wrong), reach the tmux server and type into your panes, or leave processes running past the timeout; check `isolation:` in the exec log. Even with every layer on, an exec can read whatever you can (keep secrets out of reach of the approved command), change the mode and timestamps of any file you own (`spike exec` restores the exact modes of the spike's state files, the checkout and its `.git`, the directories above the checkout and the spikes root afterwards, and flags that exec in `exec.log`, `execs.tsv` and `result.md`) (Landlock covers neither `chmod` nor `utime`; `chmod 0777 ~/.claude/settings.json` would let other local users edit it, `chmod 000` on `plan.sh` stops spikes; the Claude Code hook runs as `test "$(bash <guard>)" = allow || exit 2`, so a guard made unreadable, emptied or cut short blocks instead of letting calls through), see every host process's command line in `/proc` (not its environment), run `plan.sh spike exec` for another spike of the same repository (the guard checks the command, not which spike the brief named), fill the disk up to 1 GiB per file it writes, and use the network when you approved it. Inside an exec `/tmp` is read-only and `/dev/shm` cannot be opened (use `$TMPDIR`, the scratch directory), so a tool that hard-codes `/tmp`, POSIX semaphores (Python `multiprocessing` locks), a pseudo-terminal (`/dev/ptmx`), a Unix or netlink socket of its own (some test runners, `ip`) or a datagram `socketpair` fails inside a spike; `> /dev/stdout` truncates the captured output like any `>` to a file (`>> /dev/stdout` appends). On OpenCode each edit asks, so check that its path is in the spike worktree. On Codex CLI and Gemini CLI the parent runs each spike itself through `plan.sh spike exec` and says the guard does not apply.

**Files.** Everything lives in the repository's git-ignored `.opsx/plans/` (the line is added to `.gitignore` once): the plan file `<name>.md` with its nine sections (`## Goal and scope`, `## Decisions`, `## Answers`, `## Spikes`, `## Conformance`, `## Found out of scope`, `## User answers`, `## Not covered`, `## Risks and notes for the proposal`) and the state directory `<name>/` (meta, linked runs, criteria and the conformance records, `answers/<id>.md` for your answers and `answers/<crit>.accept.md` for an accept reason, `spikes/<id>/`). Until you say otherwise the plan writes nothing else: no spec, design.md, ticket or memory edit, and it never creates the OpenSpec change itself.

### A single spike (`/opsx-spike`)

```
/opsx-spike "<question>" [--network] [--timeout S] [--name N]
/opsx-spike list
```

To prove one thing without planning a whole change, `/opsx-spike` runs one spike inline in the session you call it from, with no tmux window. It drafts the spike plan from your question (question, hypothesis, files, command, pass and fail criterion, network, time limit) and shows it with the isolation lines of `plan.sh spike probe`; nothing is created before you pick `run` (`edit` changes the plan, `skip` creates nothing). On `run` it makes a **spike-only plan**, `plan.sh new <name> --kind spike` (named `spike-<slug of the question>` unless you pass `--name`), with budget 1, rounds 0 and one spike `s1`, and runs it exactly like a plan spike: the same `ops-spike` subagent, `spike-guard.sh` hook, `plan.sh spike exec` sandbox and evidence format (see [Spikes](#planning-before-a-proposal-opsx-plan) above for the isolation layers and the gaps). It reports the verdict, the evidence in `.opsx/plans/<name>/spikes/s1/` (`result.md`, `exec.log`, the copied files), the `isolation:` state and any repository change, and fills `.opsx/plans/<name>.md` (`## Question`, `## Spike plan`, `## Result`). `plan.sh conformance`, `ready`, `continue`, `page` and `window` refuse a spike plan; `plan.sh list [--kind plan|spike]` lists the plans and spikes of the checkout, and `/opsx-spike list` shows the spikes with their state and verdict. The spike procedure (approval, `ops-spike` brief per CLI, validation, `spike done`) is written once, in `skills/opsx-spike/SKILL.md`, and `/opsx-plan` follows it for its own spikes, so `/opsx-spike` is installed next to `/opsx-plan` and skipped with it by `--skip-plan`.

---

## Context

### Memory

`./install.sh` sets up one shared, portable memory store used by every agent CLI, so preferences and project context learned in one tool aren't lost in the others.

```
~/.agents/memory/
├── MEMORY.md      # index — one line per memory, always cheap to read
├── user/
├── feedback/
├── project/
└── reference/
```

Each memory is a Markdown file with `name` / `description` / `type` frontmatter, optionally tagged `project: org/repo` (or a local folder name when there's no git remote) — memories with no `project` tag are global. See `skills/memory/SKILL.md` for the full read/save/forget protocol and safe concurrent writes.

Per CLI, the installer:

- installs the `memory` skill to the same six skill folders as `/opsx-run`;
- writes a short marked instruction block (`<!-- tmux-opsx:memory:start -->` … `:end -->`) into `CLAUDE.md` (Claude config dir), `~/.codex/AGENTS.md`, `~/.config/opencode/AGENTS.md`, and `~/.gemini/GEMINI.md` — created if missing, replaced in place on re-run, everything else in the file left alone (with a `.bak.<timestamp>` copy on change);
- creates the `~/.agents/memory/` skeleton only where it's missing — an existing store is never modified;
- imports existing Claude Code memories once (`~/.claude/projects/*/memory/*.md`), tagging each with its source project; the import is idempotent (`~/.agents/memory/.claude-import-done`) and never touches the originals.

**Cursor** has no known global instructions file, so the installer prints the block for you to paste into Cursor Settings → Rules → User Rules. Cursor still gets the `memory` skill installed normally.

```
./install.sh --skip-memory      # skip the skill, instruction blocks, store, and import entirely
```

`./install.sh --uninstall` removes the `memory` skill and the instruction blocks but **never deletes `~/.agents/memory/`** — your memories stay on disk.

### Learned skills

Memory keeps facts and preferences; **learned skills** keep procedures. When an agent finishes a task that taught it a new procedure in a project (re-run a proof against a cluster, regenerate a fixture, query a requirements document), it saves that procedure as a skill **in the project**, where every CLI finds it natively next time, and says so in one line:

> Saved project skill `learned-rerun-zone-proof` (`.opsx/skills/rerun-zone-proof/SKILL.md`).

It saves only when the procedure is multi-step, specific to the project, verified in that session, likely needed again, and not already covered by a skill, README or AGENTS.md; it updates an existing learned skill instead of adding a duplicate, and never writes secrets. The rule lives in a marked block (`<!-- tmux-opsx:learn:start -->` … `:end -->`) beside the memory block, the full procedure in `skills/learn/SKILL.md`.

```
<repo>/                              # the main checkout, also when saved from a worktree
├── .opsx/skills/<name>/SKILL.md     # the one real copy (frontmatter name: learned-<name>)
├── .claude/skills/learned-<name>  -> ../../.opsx/skills/<name>   # Claude Code (and OpenCode)
├── .agents/skills/learned-<name>  -> ../../.opsx/skills/<name>   # Codex (and OpenCode)
├── .cursor/skills/learned-<name>  -> ../../.opsx/skills/<name>   # Cursor CLI
└── .gemini/skills/learned-<name>  -> ../../.opsx/skills/<name>   # Gemini CLI
```

CLIs only discover skills directly inside their skills folder, so each skill gets one relative symlink per CLI folder; the `learned-` prefix keeps them apart from skills the project commits (those are never touched). OpenCode reads `.claude/skills/` and `.agents/skills/`, so it gets no link of its own. The agent never writes there by hand; everything goes through `learn.sh` (in the installed `learn` skill folder):

```
learn.sh root            # the project root: main checkout of the repo, else the current dir
learn.sh save <name>     # store a SKILL.md read from stdin and link it ([a-z0-9-], max 40 chars)
learn.sh list            # name, description and linked CLI folders of every learned skill
learn.sh sync            # recreate missing links, remove dangling learned-* links
learn.sh remove <name>   # delete the skill and its links
learn.sh ignore          # keep learned skills out of git (only when you ask)
```

Learned skills are not ignored by default: commit them to share them with the team, or ask the agent to "keep learned skills private", which runs `learn.sh ignore`. It adds two lines to the repo's `.gitignore`, `.opsx/skills/` and `**/skills/learned-*`: ignoring only the store would leave committed links pointing nowhere. Nothing else in tmux-opsx edits `.gitignore`.

Discovery was checked with Claude Code 2.1.302: a `learned-<name>` symlink in `.claude/skills/` is listed and triggered by its description (a skill one folder deeper is not). Cursor CLI, Codex CLI and Gemini CLI were not installed on the test machine; their folders follow the same one-folder-per-skill convention but are not verified yet.

```
./install.sh --skip-learn       # skip the learn skill and its instruction block
```

`./install.sh --uninstall` removes the `learn` skill and its blocks; every project's `.opsx/skills/` and `learned-*` links stay. `bash tests/test-learn.sh` covers `learn.sh` in scratch repos, a worktree and a non-git directory (save, refused input, links, sync, list, remove, ignore with `git check-ignore`) and the install, `--skip-learn` and uninstall in scratch HOMEs.

### Fork

`/fork` opens a **read-only child agent** beside the one you are talking to that already knows the current conversation (on Claude Code and OpenCode it is a native fork of it, elsewhere it gets a summary brief), so you can ask side questions ("why did we pick X?", "where is Y handled?") without derailing the main thread. It is independent of OpenSpec and `/opsx-run`, and works from Claude Code, Cursor CLI, Codex CLI, OpenCode and Gemini CLI. It needs tmux.

```
┌ tmux window ───────────────────────────┬──────────────────────────┐
│ parent agent (%3)                      │ fork 1 (read-only)       │
│  /fork "where are retries handled?"    │  answers questions…      │
│  … keeps working …                     │  /fork return            │
│  [pane title: fork 1 ✓]  <── notify ───│   └ result.md saved      │
│  /fork collect  ─── pulls result.md    │                          │
└────────────────────────────────────────┴──────────────────────────┘
```

| Command | Where | What it does |
|---|---|---|
| `/fork ["question"]` | parent | opens the child in a side-by-side pane (~40% width): a native fork of this conversation when possible (the brief is just the question), else a summary brief (question + 5–15 lines of context) |
| `/fork --brief ["question"]` | parent | force the summary brief: the child sees only the brief, never the parent's conversation |
| `/fork --vertical …` / `/fork --window …` | parent | split top/bottom, or open a new window `fork-<id>` instead |
| `/fork --cli <claude\|agent\|codex\|opencode\|gemini> …` | parent | child CLI (default: the parent's) |
| `/fork --model <m> …` | parent | child model (default: `$FORK_MODEL`, else the parent's model when the child uses the same CLI, else the CLI's default) |
| `/fork return` | child | saves a short result (answer, evidence, unresolved) and notifies the parent |
| `/fork collect [id]` | parent | reads the result into the parent (default: most recently returned) |
| `/fork list` | parent | id, status, CLI, MODEL (`default` = the CLI's default), CONTEXT (`full` / `brief`), pane and question of every fork in this tmux session |
| `/fork close <id>` / `--all` | parent | saves a capture if there is no result, kills the pane/window, keeps the state |

With more than one child beside the parent, the window switches to `main-vertical` so the parent stays the large pane.

**Model.** A fork runs on the parent's model by default: the `/fork` skill always passes the parent agent's own model id as `--parent-model`, and `fork.sh` applies it only when the child runs on the same CLI as the parent (for OpenCode only in `provider/model` form). Precedence is `--model` > `$FORK_MODEL` > inherited parent model (same CLI only) > the CLI's default (no model flag). Each CLI gets its own flag (`--model` for claude and agent, `-m` for codex, opencode and gemini); ids are never mapped across CLIs. Values that are empty, contain whitespace or start with `-` are rejected before anything opens. The chosen model is shown on the `open` line (`fork 3 pane %7 cli claude model haiku`, or `model default`), in `meta` and in `/fork list`. Called directly: `fork.sh open --cli claude --model haiku <<<'## Question …'`. `$FORK_HOST_CLI` (a CLI name, or `none`) overrides host CLI detection.

**Native forks (full context).** When the child runs on the same CLI as the parent and that CLI can fork a session, the child starts as a fork of the parent's whole conversation: a new session seeded with the full transcript, while the parent's own session is never written to. The parent then writes only the question, not a context summary, and the child can answer "why did we pick X three hours ago?" from the history itself.

| Child CLI (same as the parent) | Native launch | Notes |
|---|---|---|
| Claude Code | `claude --resume <parent session id> --fork-session …` | the id comes from `$CLAUDE_CODE_SESSION_ID` (recovered from the process chain below the claude process when a shell strips it; an id held only by the claude process or the tmux server is the one they were launched with, possibly an earlier conversation's, so it is never used and the fork falls back to the brief); works with any `--cwd` |
| OpenCode | `opencode --continue --fork …` | "the last session of this directory", so only when the child runs in the OpenCode session's directory (the `opencode` process's working directory, not wherever the agent's shell has `cd`'d to); if another OpenCode session in the same project was used more recently, it is picked instead (use `/fork --brief`) |
| Codex, Gemini, Cursor | — | always the summary brief (no true fork on the command line) |

*Brief fallback:* the summary brief is used automatically for cross-CLI forks (e.g. a Codex child of a Claude parent), for Codex / Gemini / Cursor, for an OpenCode child with a different `--cwd`, when no trustworthy Claude session id is found, and when forced with `/fork --brief` (`fork.sh open --brief-only`) or `FORK_NATIVE=0`. A brief-mode launch is exactly the pre-native launch line. `fork.sh native [--cli …] [--cwd …]` prints the decision before anything opens (`full claude session <id>` or `brief <reason>`); the skill runs it to decide which brief to write. `open` prints the mode on a `# context: full …` / `# context: brief …` line, `meta` records `context=full|brief` and `context_source`, and `/fork list` shows it in the CONTEXT column. All read-only flags, the allow rule, the appended system prompt and the model flags are the same in both modes.

*What a full-context child inherits:* everything the parent saw, including anything sensitive that appeared in the conversation (pasted tokens, file contents, command output), and the parent's context-window usage: a parent close to compaction gives a child close to compaction, and the first turn processes the whole transcript (for Claude it normally hits the prompt cache). Use `/fork --brief` when you want a clean, small child.

**Notify, never push.** On return the parent pane gets a tmux message and a title badge (`fork 1 ✓`, also in the pane option `@fork_badge`). Nothing is ever typed into the parent; you decide when to `/fork collect`.

**Read-only children.** Every child starts in its CLI's read-only / plan mode and never with bypass or force flags:

| CLI | Launched as | How `return` gets back |
|---|---|---|
| Claude Code | `claude --permission-mode plan` + an allow rule for exactly `fork.sh return` (and one for `fork.sh page` in a page fork) | `result.md` written directly |
| Codex CLI | `codex --sandbox read-only --ask-for-approval on-request` | sandbox blocks the write; approve that one command, or the marker fallback is used |
| Gemini CLI | `gemini --approval-mode plan -i` | marker fallback (plan mode applies once the folder is trusted) |
| Cursor CLI | `agent --mode ask` | marker fallback |
| OpenCode | `opencode --agent plan --prompt` | marker fallback |

*Marker fallback:* when a child cannot run `fork.sh return`, it prints the result between `<<<FORK-RESULT` and `FORK-RESULT>>>` lines, and `/fork collect` recovers it from the child pane's scrollback (saving it as `result.md`). If there is neither, `collect` returns the tail of the pane, clearly labelled as a raw capture. Full-screen TUIs keep little scrollback, so collect while the block is still on screen.

**State** lives outside the repo, in `${XDG_STATE_HOME:-~/.local/state}/agent-forks/<tmux-session>/<id>/` (`brief.md`, `meta`, `launch.sh`, `result.md`, `capture.txt`). It is kept after `close` and on `--uninstall`; delete old forks by hand when you like.

**Writable forks.** A fork is read-only unless you say otherwise. `/fork --write "<question>"` (`fork.sh open --write`) starts the child in its CLI's normal mode with normal approvals, never a bypass: Claude Code `--permission-mode manual` (`default` on versions that do not list `manual`; `$FORK_CLAUDE_WRITE_MODE` overrides), Codex `--sandbox workspace-write --ask-for-approval on-request`, OpenCode `--agent build`, Gemini `--approval-mode default`, Cursor without `--mode ask`. Its Fork protocol says it may edit files and asks for a **Files changed** list in its result. Inside a read-only fork, type `/fork write`: the child runs `fork.sh write` (allowed in read-only mode like `return`), its pane title becomes `fork <id> (write)`, the parent is notified, and you switch the CLI out of its read-only mode yourself (Claude Code and Gemini: shift+tab; OpenCode: Tab to build; Codex: `/approvals`); the child edits only after both. A writable fork edits the checkout it runs in, so it can collide with the parent's edits; `fork.sh list` shows it as `open,write`. Page forks (`--page-dir`) cannot be made writable.

**Page forks.** `fork.sh open --page-dir <abs dir>` (used by [`/explain`](#explain)) makes a fork that writes one web page: `meta` records `page_dir`, the child gets `FORK_PAGE_DIR`, the brief ends with a *Page protocol* section, and on Claude Code a second narrow allow rule permits exactly `fork.sh page`. The child writes the whole page with `fork.sh page <<'PAGE_EOF' … PAGE_EOF` (atomic replace of `<dir>/index.html`) and its label list with `fork.sh page --manifest` (`<dir>/manifest.tsv`); nothing else can be written. Exit codes: 1 not a fork, 2 empty input, 3 not writable, 4 no page directory. After a page write, `<dir>/../.reindex` runs when present (the library index), only for page dirs under `${XDG_STATE_HOME:-~/.local/state}/agent-forks/explain/<project>/` and never through a symlink. The page protocol forbids secrets, tokens and credentials in the page. There is no marker fallback for pages: a child that cannot run `fork.sh page` says so and stops.

`bash tests/test-fork.sh` exercises `fork.sh` on a private tmux server with fake agent CLIs (open/return/collect/list/close, badges, layout, marker recovery, concurrent ids, model selection and inheritance, native forks and their brief fallbacks, page forks and `fork.sh page`).

### Explain

`/explain "<topic>"` turns something from the current session into a designed, diagrammed web page (English by default; `--lang pt` or `--lang en,pt` for Portuguese or both) that you open in a browser and refine by talking to the fork that wrote it. It opens a read-only [fork](#fork) (a native full-context fork when possible) whose only job is that page, and prints the page's file path. It starts no server and publishes nothing:

```
/explain "how /opsx-run land works"
  → page 3 ~/.local/state/agent-forks/explain/shop/3/index.html   (fork 2 in the pane on the right)
```

To read the pages on another device or hand them to a client, publish them on demand with `/explain serve` (needs [`/expose`](#expose)).

| Command | What it does |
|---|---|
| `/explain "<topic>"` | open a page fork (`--window`, `--vertical`, `--cli`, `--model` as for `/fork`), print the page's file path (nothing is served) |
| `/explain --lang <en\|pt\|en,pt> "<topic>"` | the page's language(s); default `en` (one article, no switch); `en,pt` writes both with the EN / PT switch |
| `/explain serve` | opt-in: publish the pages directory through `/expose` and print the library URL |
| `/explain share [--for <r>] [--ttl <d>]` | share link for the project's explain host (`expose.sh share explain …`); `--list`, `--revoke <r\|id\|all>` |
| `/explain list` | pages (id, created, fork, title), whether they are exposed, and the URL |
| `/explain stop` | remove the exposure (`expose.sh down explain`); pages are kept |

**URL shape (after `/explain serve`).** One exposure per project: `https://explain--<project>.<domain>/<id>/` for page `<id>`, and the library index at `https://explain--<project>.<domain>/`. `<project>` is the main checkout's folder name, so every worktree of a repo shares the same pages and host. There is no server of explain's own: `explain.sh` runs `expose.sh up --dir <pages root> --name explain --hide manifest.tsv --hide '*.sha256' --csp <policy>` on `serve` only (idempotent, and it restores a route the proxy lost), and Caddy serves the directory itself behind the expose login.

**Labels.** Every block has a visible label in the left margin and an HTML id equal to it: `S<n>` sections (`S1.2` nested), `P<n>` paragraphs, `D<n>` diagrams, `T<n>` tables, `C<n>` code, `N<n>` callouts. Clicking a label copies `#P7`, and `<url>#P7` deep-links to it. Tell the fork pane what to change by label ("expand P7", "D2: the arrow from cache to db is wrong"). Labels are stable: an edited block keeps its label, new blocks take the next unused number, removed labels are never reused. The fork keeps them in `manifest.tsv` beside the page (`label<TAB>summary`) and reads it before every rewrite. The fork writes the whole page with `fork.sh page`; reload a local file by hand. A served page reloads by itself within a few seconds (it polls the page's `ETag` and `Last-Modified`, and ignores error answers and redirects, so a page open on another device never reloads into an error). The `ETag` comes from `index.html.sha256`, a sidecar `.reindex` writes beside every page and the library after each write, so even a rewrite within the same second and with the same length is seen. Diagrams are inline SVG first (a framed figure with `viewBox`, `role="img"` and an `aria-label`, drawn with the page's colour tokens), Mermaid only when a diagram has too many nodes to draw by hand (the fork then adds the one pinned CDN file, exact version with a Subresource Integrity hash and no referrer; a page without Mermaid loads no script from outside), then ASCII.

**The design.** Every page uses one visual system, taken from the user's reference page: Red Hat Display, Text and Mono from Google Fonts (`display=swap`, system fallbacks when they cannot load), colour tokens for light and dark (`--accent`, `--warn`, `--bad`, `--ok` with soft backgrounds), an 880 px rail for figures and tables and a 68 ch column for prose. A page opens with a hero (`header.hero`: a mono eyebrow with the provenance, the title, a lede that gives the whole answer) and is built from labelled elements: key cards (`.key`), framed figures alone or in a `.pair`, tables in `.tscroll` with `.pill` states, callouts (`.callout`, `.warn`, `.bad`, `.ok`), a `dl.terms` list and a footer naming the sources. The template lives in `skills/explain/SKILL.md`; `explain.sh open` pastes it into the brief cut down to the requested languages, and the fork keeps its `<style>` and scripts.

**Languages.** The page carries the language(s) you asked for at `open` (`--lang`, English by default). With `en,pt`, the whole explanation is written twice: an `<article lang="en">` and an `<article lang="pt">` with the same labelled blocks in the same order (same labels, same ids), written together in one `fork.sh page` write. An EN / PT switch at the top shows one language without a reload and remembers the choice in the browser (`localStorage`). The first visit picks `?lang=en` or `?lang=pt` from the URL, else the remembered choice, else Portuguese when the browser language starts with `pt`, else English. Labels work the same in both languages, so `<url>?lang=pt#P7` opens the Portuguese P7, and a switch without a `#label` keeps the block you are reading at the top of the screen. Diagrams appear in both articles (translated node text, same `D<n>`). The library index shows both titles (`English title · Título em português`). Ask the fork for changes by label, and they apply to every language the page carries unless you name one; "add Portuguese" turns an English page into a bilingual one.

**Where pages live.** `${XDG_STATE_HOME:-~/.local/state}/agent-forks/explain/<project>/<id>/` (`index.html`, `index.html.sha256`, `manifest.tsv`, `.meta`), with the library `index.html` and its sidecar, `.ids/`, `.lock` and `.reindex` at the root. Never in the project checkout. Pages survive `fork.sh close`, `/explain stop` and `install.sh --uninstall`; delete them by hand. The root is private (mode 700, files 600).

**Page safety.** The fork writes the whole page and its context may hold untrusted text. A local page is opened only by you; once served, the proxy, not the page, sets the limits. The directory exposure carries explain's policy: every response has a strict `Content-Security-Policy` (scripts only inline and from the pinned Mermaid file; styles from the page and `fonts.googleapis.com`, fonts from the page, `data:` and `fonts.gstatic.com`; fetches and images only from the explain host or `data:`; no forms, frames or objects), `Referrer-Policy: no-referrer`, `nosniff`, `X-Frame-Options: DENY` and `Cache-Control: no-cache`. Page script therefore cannot send requests, with or without the owner cookie, to your other exposed apps or to outside hosts. Caddy serves regular files only: no directory listing, never a dotfile or dot-directory (`.meta`, `.ids/`, `.reindex`, `.lock`), and `manifest.tsv` and `*.sha256` are hidden through `--hide`. `/explain share` links open the **whole library** of the project, not one page.

**Serving is opt-in.** `/explain` never publishes a page. `/explain serve` needs [`/expose`](#expose) (`install.sh --expose-domain <domain>`); the pages then sit behind the expose login, and nothing leaves the machine unless you create a share link. Without `/expose`, `serve` prints the library's file path with a hint. The fork can write its page only where its CLI's read-only mode allows `fork.sh page`. That is Claude Code (allow rule) and Codex (if you approve the command). On Gemini, Cursor and OpenCode it reports that it cannot write the page and stops.

`bash tests/test-explain.sh` exercises `explain.sh` on a private tmux server with fake agent CLIs, a fake `expose.sh` and a scratch state dir: that `open` never calls `expose.sh`, the directory exposure `serve` asks for (`up --dir`, hides, the policy) and the not-configured and failing paths, page ids, the library index and the `.sha256` sidecars, worktrees, share, list and stop, `--lang` (English-only brief and template by default, Portuguese-only, bilingual), the template's design elements, and the page scripts (single-language page, EN / PT switch, reload poll) checked under node.

---

## Sharing

### Expose

`/expose` turns a local port, or a directory of static files, into an HTTPS URL behind a login, so you can open an app running on the VPS from a phone or laptop, or share it with a client, without SSH tunnels. `/expose 3000` publishes `127.0.0.1:3000` at `https://3000--<project>.<domain>`, where `<project>` is the repo's folder name (the same in every worktree). It is opt-in: without `--expose-domain`, the installer sets up nothing expose-related.

```
 browser ──https──> *.dev.example.com:443 ──> Caddy (wildcard cert, DNS-01)
                                                 └─ route web--shop.dev.example.com ──> 127.0.0.1:3000
 expose.sh up/down ──> Caddy admin API (unix socket, user-only) — routes added live, no reload
```

**Exposed URLs require a login.** Caddy lets a request through only with your owner cookie (any exposed host) or a share cookie (that one host); anything else gets a 401 login page and never reaches the app. See [Login and share links](#login-and-share-links). `--public` turns that off for one exposure.

**Setup** (once per host):

1. In Cloudflare, create a **user** API token under **My Profile > API Tokens**, scoped to **`Zone:DNS:Edit`** for the one zone (it is used only for the ACME DNS-01 challenge). The installer checks it with `/user/tokens/verify`, which does not know account-owned tokens (Manage Account > API Tokens); to use one of those, set `OPSX_EXPOSE_SKIP_VERIFY=1` to skip the check.
2. Add a wildcard DNS record `*.dev.example.com` pointing at the host's public IP, **DNS-only (grey cloud)**. The installer never creates or changes DNS records; it only checks that a random name under the domain resolves to this host, and warns otherwise.
3. Open port **443** in the VPS provider's firewall. Port 80 is not needed (DNS-01 needs no inbound port).
4. Run the installer with the domain. The token is read from `$CLOUDFLARE_API_TOKEN`, or from a hidden prompt when you run it in a terminal; it is never a command-line argument, never printed, and stored only in `~/.config/tmux-opsx/expose.env` (mode 600, in a mode-700 directory). A rerun without a token keeps the stored one.

   ```bash
   read -rs CLOUDFLARE_API_TOKEN && export CLOUDFLARE_API_TOKEN   # paste the token, press Enter
   ./install.sh --expose-domain dev.example.com
   ```

   It verifies the token with Cloudflare, downloads Caddy built with `caddy-dns/cloudflare` into `~/.local/share/tmux-opsx/bin/caddy` (or reuses it; `$OPSX_CADDY_BIN` points at your own build), writes the base config and a systemd unit.
5. The installer then installs, enables and starts the `tmux-opsx-caddy` systemd service itself: directly as root, otherwise through `sudo` (it asks for your password when you run it in a terminal). When it can't (no sudo, no terminal for the password, or `OPSX_EXPOSE_NO_SUDO=1`), it prints the one command to run instead:

   ```bash
   sudo install -m 644 ~/.config/tmux-opsx/tmux-opsx-caddy.service /etc/systemd/system/ && sudo systemctl daemon-reload && sudo systemctl enable --now tmux-opsx-caddy
   ```

   The unit runs Caddy as you, with only the capability to bind `:443`. On macOS no service is installed (a known gap); the installer prints the `caddy run --config …` command to start it by hand.

**Usage** — from the agent (`/expose 3000`, `/expose list`, …) or the script directly:

```bash
EXPOSE=~/.claude/skills/expose/expose.sh  # or the expose/ folder of another CLI's skills dir
"$EXPOSE" up 3000                     # https://3000--<project>.dev.example.com
"$EXPOSE" up 3000 --name web          # https://web--<project>.dev.example.com
"$EXPOSE" up 3000 --name web --project shop   # https://web--shop.dev.example.com
"$EXPOSE" list                        # NAME PROJECT PORT URL UP BIND ACCESS   (--json for scripts)
"$EXPOSE" url web                     # print + copy the URL again
"$EXPOSE" url web --with-key          # your login link: open it once per device
"$EXPOSE" share web --for acme        # share link for a client: this host only, 7 days
"$EXPOSE" share web --list            # FOR ID EXPIRES LINK
"$EXPOSE" share web --revoke acme     # that link and its cookie stop working at once
"$EXPOSE" up 3001 --name hook --public   # no login (webhooks, OAuth callbacks)
"$EXPOSE" up --dir /abs/site --name docs --hide '*.map' --csp "default-src 'self'"   # static files, served by Caddy
"$EXPOSE" key rotate                  # new owner key: logs every device out
"$EXPOSE" down web                    # remove by name, with its share links (down 3000 removes every exposure of port 3000)
```

- Names and projects are lowercased and reduced to `[a-z0-9-]`; a hostname label over 63 characters gets its name part cut and a stable 6-hex hash appended. Re-running `up` with the same name moves it to the new port (or directory); share links survive the move.
- **Directories.** `up --dir <abs dir> --name <n>` publishes the files under a directory with Caddy's file server, behind the same login and share links, with no app or port involved. Only regular files are served: no directory listing (a folder without `index.html` answers 404), never a path component starting with `.`, never a name matching a `--hide <glob>` (repeatable; without `/` it matches a name at any depth), and `/dir` is redirected to `/dir/` with its query. Every response carries `Referrer-Policy: no-referrer`, `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Cache-Control: no-cache` and a strict default `Content-Security-Policy` (`default-src 'none'; script-src 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; font-src 'self' data:; connect-src 'self'; form-action 'none'; frame-ancestors 'none'; base-uri 'none'`), replaced by `--csp "<policy>"`. A regular file `<f>.sha256` beside `<f>` is served as its `ETag` (hide the sidecars with `--hide '*.sha256'`). `up` refuses a relative or missing directory, `/` and your home directory itself (exit 2). `list` shows a directory row with PORT `-`, BIND `dir` and UP `yes` while the directory is readable; `list --json` gives `"port": null` and `"dir": "<path>"` (`"dir": null` on port rows). `/explain` uses this for its pages.
- The URL is the last line of output. It is copied to your local clipboard with OSC 52 (through tmux when reachable, so it works from an agent's Bash tool too), and shown as a clickable OSC 8 link on a terminal; a line on stderr says where it went (through tmux it lands in tmux's paste buffer, and reaches your clipboard only when tmux forwards it, see `set-clipboard` below). Nothing opens a browser. When `$TMUX` is unset, tmux is looked up through the parent processes' environment; set `TMUX=` (empty) to skip that lookup, or `OPSX_EXPOSE_NO_COPY=1` to never copy. `up` also notes on stderr when nothing listens on the port yet.
- Exit codes: `0` ok, `2` bad usage, a refused non-loopback bind or a refused directory, `3` not configured (run `install.sh --expose-domain`), `4` proxy not running, `1` other.
- Routes are recorded in `${XDG_STATE_HOME:-~/.local/state}/tmux-opsx/expose/routes/`; every call puts back any route Caddy lost. Caddy starts from `caddy.json` alone (no `--resume`), and the unit runs `expose.sh list` right after start, so routes come back after a restart or reboot.
- Rerunning `install.sh --expose-domain <other-domain>` (or with a new token) updates an existing setup: a changed `caddy.json` is loaded into the running proxy through its admin socket and the recorded routes are re-added on the new domain (their `URL=` is rewritten). When the token or the unit changed, the installer restarts the service the same way (as root or through sudo), or prints the `sudo … systemctl restart tmux-opsx-caddy` command when it can't. A rerun also starts the service if it is installed but not running.
- **Bind apps to `127.0.0.1`**, not `0.0.0.0`. A dev server listening on all interfaces is also reachable directly at `<server-ip>:<port>`, bypassing Caddy — unless a host firewall allows only 22 and 443.

**tmux hint (OSC 8 links)** — tmux passes hyperlinks through only when the outer terminal is declared to support them. The installer does not edit your `tmux.conf`; add this yourself if you want clickable links inside tmux:

```
set -as terminal-features ',*:hyperlinks'
```

OSC 52 copying through tmux needs `set-clipboard` to be `on` or `external` (anything but `off`).

#### Login and share links

Every exposure needs a login unless it was published with `--public`. All checks run inside Caddy on every request (no extra service), and both cookies are removed from the request before it reaches your app, which still gets all its other cookies.

- **You (owner):** `expose.sh url <name> --with-key` prints `https://<name>--<project>.<domain>/?opsx_key=<key>`. Open it once on each device (phone, laptop): it sets an `opsx_auth` cookie for every host under your domain (30 days, `Secure`, `HttpOnly`, `SameSite=Lax`) and redirects to the same path without the key. Because that cookie holds the owner key and goes to every host under the domain, use a domain that serves nothing but `/expose` (e.g. a dedicated `dev.example.com`). The login page also has a field to paste the key. The key lives in `~/.config/tmux-opsx/expose.key` (mode 600, created on first use, kept across reinstalls); only `url --with-key` prints it. `expose.sh key rotate` replaces it: every device is logged out and old login links stop working, share links keep working. If the proxy refuses to rebuild a route, `key rotate` exits non-zero and names the routes that may still accept the old key; the next `expose.sh` call retries them.
- **Clients:** `expose.sh share <name> --for <recipient>` prints a share link `…/?opsx_share=<token>`. It works only on that one hostname and sets a host-only cookie there. One link per recipient: sharing again with the same `--for` replaces the old link. `--ttl` takes `<n>m`, `<n>h`, `<n>d` or `never` (default `7d`); Caddy refuses the link and its cookie after that time even if `expose.sh` never runs again. `share <name> --list` shows FOR, ID, EXPIRES and LINK; `share <name> --revoke <recipient|id|all>` deletes links at once. Expired links are cleaned out of the state on the next call. Re-publishing a name on another port keeps its links; `down` deletes them.
- **No login:** `up <port> --public` publishes without any login, for webhooks or OAuth callbacks, and prints a warning that the URL is public. Caddy still catches `?opsx_key=` and `?opsx_share=` on a public host (a 302 to the same path without the query; the right owner key also logs you in), so a key or token never reaches the app's request log. Running `up` again without `--public` puts the login back.
- **Agents** print the plain URL from `up` and `url`. The `/expose` skill tells them not to print a login or share link unless you asked for one.
- **Loopback only:** `up` refuses (exit 2, nothing changed) a port that something listens on at `0.0.0.0`, `[::]` or another non-loopback address, because the app would be reachable at `<server-ip>:<port>` without the login. Bind it to `127.0.0.1` (Docker: `-p 127.0.0.1:3000:3000`). The check uses `ss` on Linux and `lsof` on macOS; without them `up` refuses too. When nothing listens yet, `up` publishes anyway, and `list` shows each exposure's BIND (`loopback`, `PUBLIC`, or `-`), so an app that binds publicly later shows up there.

**Upgrading from public URLs:** links handed out before this version stop working without a cookie. After reinstalling (`install.sh --expose-domain <domain>`), the next `expose.sh` call (or a proxy restart) creates the key and rebuilds every recorded route with the login. Then run `expose.sh url <name> --with-key` once per device, issue `share` links to anyone who had the old URLs, and use `up --public` for anything that must stay open.

**Removing expose** (there is no `--uninstall` for it yet):

```bash
sudo systemctl disable --now tmux-opsx-caddy && sudo rm /etc/systemd/system/tmux-opsx-caddy.service && sudo systemctl daemon-reload
rm -rf ~/.config/tmux-opsx ~/.local/share/tmux-opsx ~/.local/state/tmux-opsx/expose
rm -rf ~/.claude/skills/expose ~/.cursor/skills/expose ~/.agents/skills/expose ~/.codex/skills/expose ~/.config/opencode/skills/expose ~/.gemini/skills/expose
```

`bash tests/test-expose.sh` runs `expose.sh` and `install.sh --expose-domain` fully offline: a fake Caddy admin server (`tests/fake-caddy-admin.py`), a fake `caddy`, a fake Cloudflare endpoint, and a private tmux server, in scratch HOMEs. The login, share-link, expiry and cookie-stripping checks run real requests through a scratch Caddy on a private socket and a high port on 127.0.0.1 (the installed `~/.local/share/tmux-opsx/bin/caddy`, `$OPSX_CADDY_BIN`, or `caddy` on `PATH`; skipped with a notice when there is none).

### Preview

`/opsx-run <change> preview` runs a change's app from its worktree (`opsx/<change>`) and publishes it through [`/expose`](#expose) at `https://<change>--<project>.<domain>`. The hostname stays the same across restarts, so you can keep the tab open on your phone. `/opsx-run preview` without a change asks which one to run, and also offers the main checkout (`https://main--<project>.<domain>`). It needs expose set up (`install.sh --expose-domain <domain>`); without it, `preview` fails with that hint before starting anything.

```
/opsx-run add-auth preview          # start (or reuse) — prints the URL
/opsx-run add-auth preview url      # print + copy it again
/opsx-run add-auth preview stop     # remove the route, kill the app and its window
/opsx-run add-auth preview share --for acme --ttl 3d   # share link for a client (--list, --revoke acme)
```

What happens on `preview`:

1. **Recipe.** `.opsx/preview.yaml` in the checkout, else detection (below), else an error asking for `.opsx/preview.yaml`.
2. **Install**, only when the install command or a lockfile changed since the last successful install in that checkout.
3. **Port.** The change's last port when free, else the first free one in 3100–3999. `PORT` and `HOST=127.0.0.1` are exported to `install` and `cmd`. When the checkout has [`.opsx/dev.yaml`](#dev-container-opsx-dev), `install` and `cmd` run (through `sh -c`) in a container `opsx-dev-<project>-<change>-preview` from the dev image — same mounts, user and host network as `opsx dev`, `PORT` and `HOST` set inside — and `stop` removes it; otherwise they run on the host.
4. **Window.** The app runs in its own tmux window `ox ><change>` (ASCII, so non-UTF-8 clients show it as-is), tagged `@opsx_preview=<change>` (never `@opsx_change`, so it is never mistaken for the agent window), in its own process group; output also goes to `~/.local/state/tmux-opsx/preview/<project>/<change>.log`. The window stays open after the app exits.
5. **Health.** `http://127.0.0.1:<port><health>` is polled until it answers 2xx/3xx. If the app exits or `timeout` passes first, the last log lines are printed, the app is stopped, and nothing is published.
6. **Publish** with `expose.sh up <port> --name <change> --project <project>`. The URL needs a login like any exposure (your owner cookie, or a link from `preview share`). The app must listen on `127.0.0.1` (use `$HOST`): if it binds `0.0.0.0`, expose refuses it and `preview` stops the app, closes its window and says to bind `127.0.0.1`. A second `preview` while it is healthy just prints the same URL. Two `preview` runs for the same change never race: the second waits for the first (including its health wait) and then reuses it, and a `preview stop` during a start waits for it and then stops it.

Failure output shows only the current run's log lines. State lives in `~/.local/state/tmux-opsx/preview/<project>/`; `land` (and every `up`/`stop`/`list`) prunes the files of changes whose worktree is gone, and `opsx-preview.sh prune` does it by hand.

`close` and `land` always stop the change's preview (route removed, process group killed, window closed); `close-all` stops every preview in the project. `opsx-preview.sh list` shows what is running.

**`.opsx/preview.yaml`** — flat `key: value` lines, `#` comments, one layer of quotes stripped:

| Key | Default | Meaning |
|---|---|---|
| `cmd` | — (required) | Starts the app; run with `bash -c` in the checkout. Must listen on `$PORT` |
| `install` | none | Run before the first start and again when it or a lockfile changes |
| `health` | `/` | Path polled until it returns 2xx/3xx |
| `timeout` | `120` | Seconds to wait for health |

<!-- preview-example -->
```yaml
# .opsx/preview.yaml — a Next.js app with pnpm
install: pnpm install
cmd: pnpm dev --port $PORT --hostname 127.0.0.1
health: /
timeout: 180
```

**Detection** (no `.opsx/preview.yaml`): a `package.json` with a `dev` script runs with the package manager its lockfile implies — `pnpm-lock.yaml` → pnpm, `yarn.lock` → yarn, `bun.lock`/`bun.lockb` → bun, otherwise npm — as `<pm> run dev --port $PORT` (`npm run dev -- --port $PORT` for npm), with `<pm> install` as the install step. `preview` prints a `detected:` line so you can see the guess. If the dev script hard-codes its own port (`-p 3000`), the health check fails with the log tail; add a one-line `.opsx/preview.yaml`.

**Bind to `127.0.0.1`.** Many dev servers ignore `HOST` and listen on every interface, which makes the app reachable at `<server-ip>:<port>` without going through Caddy. Pass the binding flag in `cmd` — `--hostname 127.0.0.1` for Next.js, `--host 127.0.0.1` for Vite — and keep a host firewall that allows only 22 and 443.

`bash tests/test-preview.sh` covers recipes, detection, install hashing, health failures, reuse, stop, `--main`, containerised previews, close/close-all/land teardown and the README example above, against a fake `expose.sh` and a fake `docker` on a private tmux server.

---

## Restoring sessions after a reboot

tmux-resurrect and tmux-continuum bring back sessions, windows, panes and their working directories, but an agent pane comes back as a bare shell: resurrect never saw a conversation id it could resume, and the harness's `@opsx_*` window tags died with the old tmux server. Session restore fills that gap for **Claude Code**.

**What comes back.** Every interactive Claude Code session that ran in tmux (harness windows from `/opsx-run`, `/opsx-pr`, `/opsx-review`, `/opsx-task`, `/fork`, and sessions you started by hand) is resumed in the same `session:window.pane` with `cd <cwd> && claude --resume <id>`, with its permission mode (`bypassPermissions` for harness windows) and the window's `@opsx_model`. The window's `@opsx_*` tags (`@opsx_change`, `@opsx_status`, `@opsx_goal`, `@opsx_pr_repo`, …) and its status colours are put back, so `/opsx-run <change> …` finds the restored window instead of opening a duplicate. A missing session or window is created with its recorded name and cwd; a missing pane inside an existing window is skipped (layout is resurrect's job). A pane that is already running something (an editor, or a `claude` someone started) is never typed into.

**Unfinished work continues.** A change window that was `busy` at the last save gets a resume message as the first prompt (`claude --resume <id> "<message>"`): tmux restarted, check where you stopped, continue the same steps, mark the window as before. When `ensure` was given a goal (`@opsx_goal`), the prompt starts with `/goal <goal>` so the goal is active again. An `/opsx-pr` window whose PR is still open gets the output of `pr.sh restart-input <pr>` (its `/goal …` maintain input); a merged or closed PR is only resumed, and the restore output says why. A change window maintaining a PR (`@opsx_pr`) gets `pr.sh restart-input <pr> --window <change>` the same way while the PR is open; once it is merged or closed the window comes back as a plain change window, without the PR tags and with the change's own goal and resume message. Idle, done, failed and asking windows, `/opsx-task` sessions and hand-started sessions are only resumed.

**How it works.**

- `install.sh` adds a Claude Code `SessionStart` hook (`startup|resume|clear`) running `opsx-sessions.sh hook`. It records the tmux pane, session, window, cwd, conversation id and permission mode under `~/.local/state/tmux-opsx/sessions/live/<server>/<pane>`. `/clear` mints a new id and the hook follows it. Print-mode (`claude -p`) sessions and sessions outside tmux are not recorded. The hook prints nothing and always exits 0.
- **tmux-resurrect is required.** When `~/.tmux.conf` loads tmux-resurrect, the installer adds a marked block above the tpm `run` line:

  ```
  # >>> tmux-opsx session restore >>>
  set -g @resurrect-hook-post-save-all '/home/you/.local/bin/opsx sessions save'
  set -g @resurrect-hook-post-restore-all '/home/you/.local/bin/opsx sessions restore'
  # <<< tmux-opsx session restore <<<
  ```

  Every resurrect save (continuum's every few minutes, or `prefix C-s`) also writes `snapshot.tsv` with the panes that still run Claude, where they are now and their window tags. Every resurrect restore, including continuum's automatic one when tmux starts, then runs `opsx sessions restore`. If you already set either hook option yourself, or tmux-resurrect is not loaded, the file is left alone and the lines are printed for you to add. Run `tmux source ~/.tmux.conf` after installing.
- **Keep `claude` out of `@resurrect-processes`.** If resurrect starts `claude` in a pane itself, restore sees a busy pane and skips it.

```
opsx sessions list            # the snapshot: session:window.pane, window name, cwd, id, pending|restored
opsx sessions list --live     # what the hook recorded on the running tmux server
opsx sessions save            # snapshot now (also run by the resurrect post-save hook)
opsx sessions restore         # resume pending entries now (also run by the post-restore hook)
opsx sessions restore --no-nudge   # resume everything with no prompt and no PR lookup
```

Running `restore` twice resumes nothing twice: entries are marked restored, and a pane that runs `claude` is never a shell. The output of each run is also appended to `~/.local/state/tmux-opsx/sessions/restore.log`.

**Look first instead of continuing.** To resume everything bare after a reboot, add `--no-nudge` to the hook line in the block: `set -g @resurrect-hook-post-restore-all '/home/you/.local/bin/opsx sessions restore --no-nudge'`. Later installs keep it.

**Start at boot.** By default the restore runs when the tmux server starts, i.e. at your first `tmux` after login. `./install.sh --restore-at-boot` adds `set -g @continuum-boot 'on'` to the block, so tmux-continuum starts a tmux server (and with it the restore) with your systemd user instance. Without a login, that instance only runs when lingering is on; the installer checks `loginctl show-user <you> -p Linger` and, when it is off, prints `sudo loginctl enable-linger <you>` for you to run (it never runs sudo). Continuum writes its unit the next time tmux loads the config, so run `tmux source ~/.tmux.conf` once. At boot every busy window resumes and continues by itself. Later installs keep the boot line; delete it from the block to stop, and `--uninstall` removes it with the block.

**Limits.**

- Claude Code only: other CLIs are not restored. Cursor CLI, Codex CLI, OpenCode and Gemini CLI panes still come back as shells; `/opsx-task` keeps resuming those by id (`/opsx-task <name>`).
- Only change windows marked busy at the last save and PR windows with an open PR are told to continue. A change window that had fallen back to idle (after ~40 s of silence) is only resumed; `/opsx-run <change> …` sets it going again.
- The snapshot is as fresh as the last resurrect save (≤ 5 minutes with continuum). A window opened after it is not restored; the conversation itself is still in Claude's transcript.
- The first reboot after installing only restores sessions that started, resumed or cleared since the install. Resume today's sessions once by hand to record them.
- A resumed conversation whose transcript was deleted shows Claude's error in its pane; the entry is still marked restored and not retried.

---

## Notifications

opsx windows run unattended, so the two moments that need you — **a decision** and **a finished window** — reach your phone through the [OpenBot](https://openbot.run/) app (iPhone or Android; github.com/nightly-labs/openbot). Only opsx panes push: a window tagged `@opsx_change` (`/opsx-run` changes, `/opsx-pr` windows), an `/opsx-task` session (`@opsx_task`) or a `/fork` pane (`@fork_dir`). Your own interactive sessions stay quiet.

**How it works.** OpenBot runs agents on this machine and its app pushes to the phone when an agent waits for input or finishes a turn. tmux-opsx uses one dedicated OpenBot agent, the **relay agent** (default name `opsx`), as the phone UI. `opsx-notify.sh` sends it one message per push through OpenBot's Local scripts API on `127.0.0.1` (`POST /v1/agents/<id>/messages`, authenticated with `curl -H @<automation>/headers`, so the token is never in a process argument):

- **A decision** asks the relay agent to put the question to you with its question tool, with the offered options as choices and room for your own typed answer. The app pushes "waits for input". You tap an option or type an answer; the agent ends its turn with `ANSWER <nonce>: <your answer>`.
- **A finished window** (and every push without a question) asks the agent to reply with the summary text, which ends its turn: the app pushes "finished" with that text as the preview. Links (the PR, a running preview, a `/fork` page) are URLs in the text, because OpenBot has no action buttons.

| Event | Push |
|---|---|
| `opsx-window.sh mark <w> ask` | "`<w>`: needs a decision", 5 s later — skipped when a push carrying the question text went out for that window within 30 s |
| `pr.sh note <pr> "<question>" [--option <label>]…` | the question at once, for `pr-<n>` (or the change window maintaining the PR); 0-3 `--option`s are offered as choices, and a typed answer is allowed |
| Claude Code question (`AskUserQuestion`) | the question; with exactly one single-select question of 1-3 options you can answer from the phone (an option, or typed text) |
| Claude Code permission prompt | "waiting for permission" (never the idle prompt); answer it in the terminal |
| `mark <w> done` / `fail` | one "`<w>`: done" / "`<w>`: fail" push — at the Claude Code turn end with the agent's final message, else after 60 s without it |
| busy → idle on silence (`mark <w> idle --if-busy`) | "`<w>`: stopped without marking" |

The dispatcher prompts of `/opsx-run`, `/opsx-task` and `/fork` tell the agent to run `opsx-window.sh mark <change> ask` (in a fork or task pane: `mark . ask`) before it asks you something.

**Plain text.** The event goes to the relay agent as plain text: `**`, `__` and backticks are removed, heading `#`s dropped, `[text](url)` becomes `text`, bullets become `•`, table rows become `a: b` lines, a fenced code block becomes `[code]`, and runs of blank lines collapse. A long body is cut at the last sentence or line end (else at a word boundary) and ends with `…`, so the event is at most 500 characters.

**Answers from the phone.** `opsx-notify.sh listen` (the `tmux-opsx-notify-listen` systemd **user** unit; no sudo) polls each open delivery (`GET /v1/agents/<id>/deliveries/<id>`, which does not use OpenBot's request limit) and types a valid answer into the pane that asked:

- an answer equal to an offered option (case ignored): for `pr.sh note` the option's label as one line (through `opsx-window.sh type`); for a Claude question the key that picks option n in Claude Code's menu (`opsx-notify.sh menu-keys <n>`: the digit alone, checked against Claude Code 2.1.332; through `opsx-window.sh keys`);
- any other answer as **free text**, cut to its first line, without control characters, at most 500 characters: a PR question gets the text and Enter, with its leading blanks and punctuation removed so it cannot run as a shell (`!`) or slash (`/`) command in the agent CLI; a Claude question gets `menu-keys <options+1>` (its "Type something." entry, which puts the cursor in the text field), then the text and Enter.

A Claude Code update can change those keys, so look at the pane after a Claude answer. The unit runs while your systemd user manager runs; to keep it after logout, `loginctl enable-linger $USER`. macOS: run `opsx-notify.sh listen` yourself.

*Trust model.* OpenBot is only the push and reply UI: opsx decides what is typed and where, never an LLM. The relay agent needs no shell and no file tools; give it the fewest permissions OpenBot allows. An answer acts only with a **live nonce**: 32 random hex characters minted per push, single use, at most 1 hour old, replaced by a newer question in the same window, and only while the window still shows the question (the Claude pane still shows its text on the visible screen; the PR state still has that `ask=` line). The listener reads only the last `ANSWER <nonce>: …` line with the push's own nonce; an answer without one types nothing and sends one "could not read the answer" push. An answer to a question that was already answered, replaced or expired types nothing and sends one "already answered or expired" push (at most once per nonce and 10 per hour in total, `OPSX_NOTIFY_STALE_MAX`). Nothing is typed unless the asking pane's foreground process is still the agent CLI (`claude` for a Claude question; a known agent CLI or the window's `@opsx_agent_cli` for a PR question, never a shell); otherwise the nonce is dropped and a push says to answer in the terminal. Free text is typed only when the listener saw the relay agent's question open in OpenBot for that push (`GET /pending` while it ran), so an `ANSWER` line injected through the question text alone types nothing. The listener checks every 5 s, so a typed answer given within about 5 s of the push, or while the listener was stopped or restarting, can be refused with "answer in the terminal" even though it is genuine; pick an option or type it again in the terminal. Even a fooled relay agent can only cause sanitized text to be typed into an agent CLI that shows a live question. A Claude nonce also ends when that pane asks another question or shows a permission prompt.

*Stale questions.* The relay agent works through one message at a time. When a question is answered at the terminal (or replaced, or expired) while the relay agent still waits for you, the listener answers that pending prompt with `(answered elsewhere)` (`GET /pending`, `POST /prompts/<id>/answer`), so the agent ends its turn and the next push can go out. After 20 messages the listener starts a new chat for the relay agent once it is idle (`POST /context/clear`), to keep its turns short.

*Same OS user.* OpenBot must run as your user (the installer uses `--user $USER`), so opsx can read its automation folder and OpenBot's files belong to you. That also gives every OpenBot agent a shell as you, which is one more reason to keep the relay agent's permissions minimal.

**Setup.**

```bash
./install.sh --with-openbot   # Linux with systemd (Ubuntu 24.04 or 26.04)
```

`--with-openbot` (opt-in; `--upgrade-openbot` reinstalls and implies it) downloads OpenBot's `scripts/install-server.sh` at a commit pinned in `install.sh`, checks it against a pinned sha256 (never `curl | sudo bash`), and runs it as `bash <file> --user $USER` directly as root, through `sudo` when that needs no password or a terminal is open, or prints the command. That script installs OpenBot's latest release and checks it against the release manifest: OpenBot's own trust boundary, as with any vendor installer. The installer is skipped when `openbot` is already on `PATH`. Then it runs `openbot login` (email and code) in a terminal, or prints `sudo openbot login`, prints the steps only the OpenBot app can do, and reports whether the relay agent is reachable. On macOS it installs nothing and points at the desktop app. Without the flag `install.sh` never installs or signs in OpenBot and never calls `sudo` for it; it prints one line that phone notifications need `--with-openbot` or an existing OpenBot. `--with-openbot --skip-notify` exits 2.

With `--with-openbot`, or when OpenBot is already here (`openbot` on `PATH` or `~/.config/OpenBot/automation`), `install.sh` writes `~/.config/tmux-opsx/openbot.env` (mode 600, no secret, kept on a rerun: `OPENBOT_AGENT=opsx`, optional `OPENBOT_AUTOMATION_DIR` and `OPENBOT_QUESTION_MODE=typed` for one typed question that lists the options) and installs the listener unit. Notifications no longer need `--expose-domain`. Then, in the OpenBot app:

1. sign in a provider for this server; a small model is enough (`openbot-cli agent set-model opsx <model>`);
2. create the relay agent `opsx` with the fewest permissions OpenBot allows;
3. in its **Permissions**, turn on **Local scripts**;
4. raise **Server Settings › Agent defaults › Local scripts › Requests an hour** to 120 (the default 30 is shared by every push of the hour);
5. connect the phone: `openbot mobile-connect`, then scan the code in the phone app.

```
opsx notify info     # relay agent and automation folder (never the token)
opsx notify test     # one test message; waits up to 2 min for its delivery, non-zero on failure
opsx notify status   # questions waiting for you, and pushes not started after 10 min
```

**Cost.** Every push is one LLM turn of the relay agent on its provider account. When the provider is at its usage limit, pushes wait in OpenBot's queue: `opsx notify status` lists them as not started. A `429` (the agent's Requests an hour) drops the push and logs it, with no retry. OpenBot pushes to the phone only while you are away from its desktop app (no input for 30 seconds).

**License.** OpenBot is source-available under the PolyForm Noncommercial license: fine for personal, noncommercial work; check the license before any other use.

**Driving opsx from the phone.** The `opsx-guide` skill (installed into `~/.agents/skills/opsx-guide/`, which OpenBot gives every agent, and `~/.claude/skills/opsx-guide/`) teaches an agent what the windows are, how to see what runs and what waits for you, and how to act only through `/opsx-run <change> <instruction>` and `opsx-window.sh type`. To ask "what is FZTD-213 doing?" or "tell fix-x to rerun the gates" from the phone, create a second OpenBot agent (for example `opsx-ops`) with shell access that uses this skill; keep the relay agent minimal. The guide's safety rules (never push, merge, land, archive or close without your explicit yes in the chat) are instructions, not enforcement: create that agent only when you need it, with OpenBot's approvals on for shell commands.

**Safety.** The helper reads only `KEY=value` lines from `openbot.env` (never sources it), sends only to an `http://127.0.0.1:<port>` URL, with a 5 s timeout, and always exits 0 — a stopped OpenBot never breaks `mark`, `pr.sh` or a hook.

**Hooks.** On every install without `--skip-notify`, `Stop`, `Notification` (`permission_prompt`) and `PreToolUse` (`AskUserQuestion`) hooks are merged into `~/.claude/settings.json` (with a `.bak` first, unless `--no-backup`); every other setting and hook is kept, and a rerun replaces them instead of adding them twice. They print nothing and return within milliseconds outside opsx panes or without OpenBot. Claude windows started before the install get them after a restart. **Cursor CLI, Codex CLI, OpenCode and Gemini CLI** have no such hooks here: their windows push only the script events (`mark`, `pr.sh note`), with no question pushes and no final message on `done`/`fail` (sent after 60 s instead); their PR answers, typed text included, arrive as one line.

**Upgrading from ntfy.** Earlier versions ran a self-hosted ntfy server. Every run of `install.sh` now removes `ntfy-server.yml`, `tmux-opsx-ntfy.service`, the `opsx-ntfy` route in `caddy.json`, the pinned ntfy binary and the `NTFY_*` keys of `notify.env` (the file goes once it is empty), prints the `sudo systemctl disable --now tmux-opsx-ntfy` command for an installed system unit, and keeps the ntfy state in `~/.local/state/tmux-opsx/ntfy/` (it prints the `rm -rf` command).

**Opting out.** `./install.sh --skip-notify` installs none of it and, on a rerun, removes the listener user unit and the hooks.

---

## Supported CLIs

One `./install.sh` wires everything into all five CLIs; each change window runs one of them.

| CLI | Command | Window launched as | Apply | Memory instructions |
|---|---|---|---|---|
| Claude Code | `claude` | `claude --permission-mode bypassPermissions` | ops-applier subagent | `CLAUDE.md` in the Claude config dir |
| Cursor CLI | `agent` (Linux) | `agent --force --approve-mcps --trust` | ops-applier subagent (agents symlinked into `.cursor/agents/`) | paste into Cursor Settings → Rules → User Rules |
| Codex CLI | `codex` | `codex --dangerously-bypass-approvals-and-sandbox` | directly in the window | `~/.codex/AGENTS.md` |
| OpenCode | `opencode` | `opencode --auto --prompt …` | ops-applier via Task / `@ops-applier` (agents linked into `.opencode/agents/`) | `~/.config/opencode/AGENTS.md` |
| Gemini CLI | `gemini` | `gemini --approval-mode=yolo --skip-trust -i …` | directly in the window (agents linked into `.gemini/agents/`) | `~/.gemini/GEMINI.md` |

New windows default to the CLI of the calling session; override with `--agent-cli` or `$OPSX_AGENT_CLI` (see [How it works](#how-it-works)).

---

## Uninstall

```
./install.sh --uninstall
```

Removes the `opsx` command (only if it is the tmux-opsx launcher), the `/opsx-run`, `/opsx-init`, `/opsx-review`, `/opsx-pr`, `/opsx-answer`, `/opsx-challenge`, `/opsx-settle` (and `opsx-questions/`), `/opsx-plan`, `/opsx-spike`, `memory`, `learn`, `/fork` and `/graphify` skills (including `opsx-eval.sh`), the subagents (ops-applier, ops-eval, ops-reviewer, ops-security, ops-qa, ops-researcher, ops-spike), the global OpenSpec skills and `/opsx:*` commands, the memory and learn instruction blocks from every CLI, and graphify's global Gemini block/hook and OpenCode plugin. The OpenSpec and Graphify CLIs stay installed (the script prints how to remove them), browser-use MCP entries are left in place, and neither `~/.agents/memory/`, a project's `.opsx/skills/`, nor fork state (`${XDG_STATE_HOME:-~/.local/state}/agent-forks/`), nor `/opsx-pr` state (`.../tmux-opsx/pr/`), nor a project's `.opsx/questions/` runs or `.opsx/plans/` plans, nor the spike state (`.../tmux-opsx/spikes/`), nor the plan pages (`.../tmux-opsx/plans/`), nor session restore state (`.../tmux-opsx/sessions/`) is ever deleted. The session restore `SessionStart` hook in `~/.claude/settings.json` and the marked block in `~/.tmux.conf` (with its `@continuum-boot` line) are removed; other hooks and lines stay. The opt-in `/expose` setup is not removed either; see [Expose](#expose) for the manual steps. Push notifications: the Claude Code notify hooks, `openbot.env`, the listener user unit and the `opsx-guide` skill are removed, and so is anything left from an earlier ntfy setup (the `sudo` command to disable an installed `tmux-opsx-ntfy` unit is printed; the ntfy state in `~/.local/state/tmux-opsx/ntfy/` stays). OpenBot itself stays installed, because it also holds your other agents and their data; the script prints `sudo openbot uninstall`.

---

## Troubleshooting

**Running outside tmux** — that's fine: `/opsx-run <change>` starts a detached session named after the project folder and puts the change window in it. It tells you the name; attach with `tmux attach -t <project>`. `apply`, `archive`, and free-form instructions all create the window (and the session, if needed) when it is missing. `status` and `list` only look it up. `/opsx-run` never falls back to running the work inline, because the whole point is not blocking your session. The one exception is the explicit `apply --here`, which needs no tmux at all.

**The window is named `claude` instead of the change** — something re-enabled tmux's automatic rename. The script disables it per window at creation; check `tmux show-window-options -t <win> automatic-rename`.

**`/opsx:*` commands or OpenSpec skills don't appear** — restart the agent CLI. `./install.sh` copies them into global dirs (`~/.claude/skills/openspec-*`, `~/.cursor/skills/openspec-*`, `~/.agents/skills/openspec-*` + `~/.codex/skills/openspec-*` for Codex, `~/.gemini/skills/openspec-*`, …). A project's own `.claude/` / `.cursor/` / `.opencode/` / `.gemini/` copies still take precedence when present.

**Window ran but nothing happened** — attach to it and look. The dispatcher session is a normal Claude session; it may be asking a question. `/opsx-run <change> status` prints its recent output without leaving your session.

**`merge`/`land` says "no branch found"** — the change was never applied, or its branch is named something discovery doesn't reach. `git branch --list "*<change>*"` will show it; pass it with `--branch <name>`. Branches created before the `opsx/<change>` convention are the usual cause.

**`land` says tasks are still unchecked** — that gate reads `- [ ]` boxes in `openspec/changes/<change>/tasks.md` directly, because `openspec status`'s `isComplete` only tells you the artifacts exist and stays `true` with tasks outstanding. Finish them (or tick them) and land again, or pass `--force-tasks` if you are deliberately landing with outstanding boxes.

**`merge`/`land` hit conflicts** — nothing was written: the merge is aborted and you are back on your starting branch with a clean tree. Resolve in the change's window, then merge (or land) again. If land had stashed WIP, it is restored automatically on exit.

**`land` with a dirty working tree** — land stashes local WIP (including untracked), finishes merge/archive/cleanup, then `stash pop`s. If the pop conflicts, the stash entry remains — `git stash list` / `git stash pop` by hand.

**`land` says already merged** — the change branch has no commits the target is missing (squash, merge, or cherry-pick already landed). Archive and cleanup did not run. `/opsx-run` asks whether to skip the merge and finish those steps (`--skip-merge`); it will not tell you to archive by hand.

**npm permission errors on install** — either `sudo npm install -g @fission-ai/openspec`, or point npm at a writable prefix with `npm config set prefix ~/.local`.

---

## Notes and limits

- Windows launch with permission bypass (`claude --permission-mode bypassPermissions`, `agent --force --approve-mcps --trust`, `codex --dangerously-bypass-approvals-and-sandbox`, `opencode --auto --prompt …`, or `gemini --approval-mode=yolo --skip-trust -i …`) so they never stall on a prompt while unattended. `--approve-mcps` loads `~/.cursor/mcp.json` (browser-use) into the Cursor tmux window; OpenCode uses `--auto`; Gemini uses YOLO. `./install.sh` also writes browser-use into `~/.gemini/settings.json`, `~/.codex/config.toml`, and `~/.config/opencode/opencode.json{,c}` (`uvx --from browser-use[cli] browser-use --mcp`). Cursor Task subagents often still lack MCP — the dispatcher then runs browser-use MCP itself. A Codex or Gemini window applies the change itself. Everything they do happens in git worktrees, and the agent reports its branch back.
- Landing never pushes, and it is the only command that writes to your git history. Everything else is confined to tmux and the OpenSpec files.
- The `ops-applier` agent has no `Skill` tool, so it drives the `openspec` CLI directly (`openspec instructions apply --change <c> --json`) instead of calling `/opsx:apply`. That is the same work the command describes. Add `Skill` to its `tools:` list in `agents/opsx-applier.md` if you want it to use the command instead.
- `opsx dev` and containerised previews assume a Linux host with Docker (host networking). Agents are only *told* to use `opsx dev`; nothing forces them.
- Back-to-back sends to the same window are spaced slightly, because the Claude TUI can concatenate two prompts into one input box otherwise.

## License

MIT
