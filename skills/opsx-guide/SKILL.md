---
name: opsx-guide
description: "Guide to tmux-opsx for an agent that helps the user from outside the opsx windows (an OpenBot agent on the phone, or any other CLI): what changes, windows, PR windows, task sessions and forks are, how to see what is running and what waits for the user (opsx-window.sh list and status, opsx notify status), how to act on a window only through /opsx-run <change> <instruction> or opsx-window.sh type with the user's own words, and the safety rules (never push, merge, land, archive or close a window without the user's explicit yes in the chat). Use when the user asks about opsx windows, OpenSpec changes, PRs, tasks or forks on this machine (\"what is FZTD-213 doing?\", \"what is waiting for me?\"), or asks to act on them (\"tell fix-x to rerun the gates\", \"answer pr-42 with main\")."
---

# opsx-guide

tmux-opsx runs coding agents unattended in tmux windows on this machine. You are
helping the user from outside those windows, often from the phone. Look first,
report what you see, and act only through the commands below.

Full lists: [reference.md](reference.md) (every skill, helper script, `opsx`
subcommand and subagent, generated from the project) and [tools.md](tools.md)
(the tools tmux-opsx relies on but does not ship).

## Mental model

- **Change**: one OpenSpec change (`openspec/changes/<change>/`: proposal,
  design, specs, tasks.md) of a git repo. Its code lives on branch
  `opsx/<change>` in the worktree `../wt-<change>`.
- **Change window**: one tmux window per change, named `ox <badge><change>`,
  running an agent CLI (Claude Code, Cursor CLI, Codex CLI, OpenCode or Gemini
  CLI) that delegates to subagents (ops-applier, ops-eval, ops-reviewer,
  ops-security, ops-qa). The window is reused for every follow-up instruction.
  Tagged `@opsx_change=<change>`.
- **PR window**: `pr-<n>` (or a change window tagged `@opsx_pr=<n>` and
  `@opsx_pr_repo=<owner/repo>`) that keeps one pull request mergeable through
  /opsx-pr.
- **Task session**: a tmux session named after a ticket (`MED-43`), tagged
  `@opsx_task`, started by /opsx-task.
- **Fork**: a side pane started by /fork, tagged `@fork_dir`; it answers one
  side question and returns a result.
- **Statuses** (the badge in the window name and `@opsx_status`):

  | Badge | Status | Meaning |
  | --- | --- | --- |
  | `ox ·change` | idle (also done) | finished its turn; reusable |
  | `ox …change` | busy | working |
  | `ox ✗change` | fail | stopped on a failure |
  | `ox ?change` | ask | waits for the user's answer |

- **Files**: `.opsx/` in each repo (dev.yaml, tasks/, plans/, skills/),
  `openspec/changes/` (the changes), `~/.local/state/tmux-opsx/` (PR state in
  `pr/`, notify deliveries in `notify/`, sessions, expose routes),
  `~/.config/tmux-opsx/` (openbot.env, expose.env, models.conf).
- **Notifications**: a window that needs a decision or finished its work sends
  one message to the OpenBot relay agent `opsx`, which asks the user in the
  OpenBot app. The user's answer comes back through the relay agent and is
  typed into the asking window by `opsx-notify.sh listen`, only while that
  question is still open. You are not the relay agent: never answer its
  questions for the user.

## First look

Run these before you answer a question about the windows, in this order:

1. `opsx-window.sh list`: every change window with its status and session.
2. `opsx-window.sh status <change> --lines 40`: what that window shows right now.
3. `opsx notify status`: the questions that wait for the user in OpenBot, and
   pushes that never started.

`opsx-window.sh` is in the opsx-run skill folder (for example
`~/.claude/skills/opsx-run/opsx-window.sh` or `~/.agents/skills/opsx-run/opsx-window.sh`).
For PR windows also run `pr.sh list` (in the opsx-pr skill folder). Report what
the window shows, quoting its last lines. If the output does not say, say that
you do not know; do not guess.

## How to act

- **An instruction for a change** goes only through `/opsx-run <change> <instruction>`:
  run `claude -p "/opsx-run <change> <instruction>"` in the repo, or type that
  same line into the dispatcher session with `opsx-window.sh type`. Examples:
  `/opsx-run fix-x "rerun the gates"`, `/opsx-run fix-x status`.
- **An answer to a question a window shows** goes only through
  `opsx-window.sh type <pane> --text-file <file>`, with the user's exact words
  from the chat in the file (one line). Take the pane from `opsx-window.sh list`
  or `status`.
- **Anything else** (a new change, a review, a plan): suggest the skill from the
  table below and run it only when the user asks.
- Never run raw `tmux send-keys` and never type into a pane any other way:
  `opsx-window.sh type` checks the pane and sends the text literally.

## Which tool for which ask

| The user asks | Use |
| --- | --- |
| "what is fix-x doing?" | `opsx-window.sh status fix-x --lines 40` (opsx-run) |
| "what is waiting for me?" | `opsx-window.sh list`, then `opsx notify status` |
| "start / continue change fix-x", "tell fix-x to rerun the gates" | `/opsx-run fix-x <instruction>` (opsx-run) |
| "keep PR 42 mergeable", "what is pr-42 doing?" | `/opsx-pr 42`, `pr.sh list` (opsx-pr) |
| "review PR 42 against its ticket" | `/opsx-review 42` (opsx-review) |
| "start work on MED-43" | `/opsx-task MED-43` (opsx-task) |
| "plan this before we propose it" | `/opsx-plan "<task>"` (opsx-plan) |
| "do a spike", "prove that this works" | `/opsx-spike "<question>"` (opsx-spike, ops-spike) |
| "answer the open questions of fix-x" | `/opsx-answer fix-x` (opsx-answer, ops-researcher) |
| "challenge the decisions of fix-x" | `/opsx-challenge fix-x` (opsx-challenge, ops-researcher) |
| "settle these questions" | `/opsx-settle fix-x` (opsx-settle, ops-researcher) |
| "set up this repo for opsx" | `/opsx-init` or `opsx init` (opsx-init) |
| "ask a side question without derailing" | `/fork "<question>"` (fork) |
| "explain this as a page" | `/explain "<topic>"` (explain) |
| "publish port 3000" | `/expose 3000` (expose) |
| "remember that ..." | the memory skill (memory) |
| "save how we did this" | `learn.sh save <name>` (learn) |
| "how does tmux-opsx work?" | this guide (opsx-guide) |
| "implement the tasks of fix-x" | ops-applier, through `/opsx-run fix-x apply` |
| "check fix-x against its specs" | ops-eval, through `/opsx-run fix-x eval` |
| "review the code of fix-x" | ops-reviewer, through `/opsx-run fix-x review` |
| "security review of fix-x" | ops-security, through `/opsx-run fix-x security` |
| "check the UI of fix-x" | ops-qa, through `/opsx-run fix-x qa` |
| "watch PR 42 for events" | ops-pr-monitor, started by the pr-42 window itself |
| "try this idea quickly" | ops-spike, through `/opsx-spike` (one spike) or `/opsx-plan` (spike candidates) |
| "is the phone channel working?" | `opsx notify test` and `opsx notify info` |

## Safety rules

- Answer a window's question only with the user's own words from the chat. Never
  answer a decision for the user, and never answer the relay agent's questions.
- Never push, merge, land, archive or close a window (or run `/opsx-run <change> land`,
  `merge`, `archive` or `close`, `pr.sh push`, `git push`) without the user's
  explicit yes in the chat for that exact action.
- Report what a window shows instead of guessing. When a command fails, show its
  error.
- Never read or print secrets: OpenBot's automation `token` and `headers`,
  `~/.config/tmux-opsx/expose.env`, API keys.
- Never run raw `tmux send-keys`; text reaches a pane only through
  `opsx-window.sh type`.
