# Proposal

## Why

Before `/opsx:propose` can write a good change, someone has to answer every question that can be answered from the repository, the specs, the tickets, the tests, external documentation or a quick experiment. Today that is done by hand: `/opsx:explore` with the user, then `/opsx-settle` and `/opsx-challenge` started one at a time, while questions that only running code can settle stay open. `/opsx-plan` runs that research as one budgeted pass. It asks the user only what the evidence cannot settle and leaves a plan file that `/opsx:propose` can start from.

## What Changes

- **New `/opsx-plan [input] [--budget N] [--rounds N] [--max-spikes N] [--continue] [--here]` skill** (`skills/opsx-plan/SKILL.md`).
  - **Its own tmux window by default.** The skill names the plan, then `plan.sh window` opens a window tagged for that plan (`plan-<name>`) through `fork.sh open --window --write`. On Claude Code and OpenCode the window's agent is a native fork of the calling conversation; on Cursor CLI, Codex CLI and Gemini CLI it starts from a summary brief, exactly as `/fork` does. The window's agent runs the plan with `--here`. A second `/opsx-plan` for the same plan, or `--continue`, selects the live window instead of opening another; `--continue` opens a new one when the window is gone.
  - **`--here`** runs the plan in the calling conversation itself (usually an `/opsx-task` session after `/opsx:explore`) and needs no tmux: no tmux command runs on that path. Outside tmux and without `--here`, the skill stops and tells the user to pass `--here`; it never falls back silently.

  The steps (run by the window's agent, or inline with `--here`):
  1. Frame the input (change name, ticket key or URL, file, free text, or the current conversation) into a goal, a scope, open questions, decisions and spike candidates.
  2. Run the existing coverage check in a new `plan` mode, which looks for open questions and decisions.
  3. Checkpoint 1: the user confirms the list and the cost estimate.
  4. Research the list:
     - open questions through `questions.sh` settle runs;
     - decisions through challenge runs;
     - questions that only running code can settle through spikes.
  5. Add follow-up questions that the validated answers raise, for up to `--rounds` derived rounds.
  6. Conformance check: verify the conclusion against the task.
     - Every acceptance criterion (and the goal) must be satisfied by named plan items.
     - Every item must stay in scope. Items that do not go to `## Found out of scope`.
     - A fresh `ops-researcher` per criterion tries to show the plan does not satisfy it.
  7. Checkpoint 2: the user answers the residue with buttons: `needs-human`, `contested`, and criteria that are not covered (`accept`, `research more` or `out of scope`).
  8. Write `.opsx/plans/<name>.md` and publish the plan page. The `/opsx:propose` command is printed only when `plan.sh ready` passes, meaning every acceptance criterion is covered, accepted or put out of scope by the user, and the goal is not invalidated. Otherwise the plan prints the blocking criteria and the `--continue` command.

  The research follows `opsx-questions/reference.md` (the same briefs, validation and `ops-researcher`). The plan does not start the confirmation steps of `/opsx-settle` and `/opsx-challenge` a second time.
- **A plan page, always.** `plan.sh page <plan>` renders a self-contained HTML page from the plan's state and its narrative notes: goal, scope, acceptance criteria with their conformance status, open questions with their validated answers and cited evidence, decisions with their verdicts and evidence, spikes, the residue asked of the user, and the budget used.
  - The skill regenerates it at each checkpoint and at the end, so it never goes stale.
  - Every piece of plan text is untrusted and HTML-escaped. The page uses `/explain`'s design (hero, key cards, tables with pills, callouts, terms, light and dark, readable on a phone), read from the template block of `skills/explain/SKILL.md` so the two designs share one source. `install.sh` copies that block into `/opsx-plan`'s folder, so the page keeps explain's design even when `/explain` is not installed. It uses explain's CSP without the Mermaid file. Its only script is the template's (click-to-copy of labels and reload on change).
  - Narrative prose (answers, the scope) is kept in plan files: `plan.sh note` writes it, and `plan.sh evidence` stores evidence only after `questions.sh cite` checks it.
  - The page is published through `/expose`'s static-directory mode, as `/explain` publishes its pages. One directory per project, made only for publishing, is exposed once as `plans` (`https://plans--<project>.<domain>/<plan>/`, with an index of plans). Each render rebuilds the plan's folder from nothing, so no stale file is left. Without a configured `/expose`, the page is still written and its file path is printed with a `# local only` note.
- **Fixed budget with `--continue`.** `--budget` (default 40) caps the subagents of the whole plan, including coverage, researchers and spikes. `--rounds` (default 2) caps the derived rounds and `--max-spikes` (default 3) caps the spikes.
  - Before any research the plan shows a worst-case estimate.
  - A run that does not fit the remaining budget is not started. Its items go to `## Not covered`.
  - `/opsx-plan <name> --continue [--budget N]` resumes the same plan with a new budget and researches only the items that were not covered.
- **Spikes (proofs of concept).** A new agent, **`ops-spike`** (`agents/opsx-spike.md`), writes and runs one minimal experiment in a disposable detached git worktree. Before each spike:
  - The user approves its plan (hypothesis, command, pass/fail criterion, network yes/no, time limit) with `run | edit | skip` buttons. `skip` leaves the question `needs-human`.
  - Commands run only through `plan.sh spike exec`, which applies the timeout. When the spike plan says no network, it runs the command without network access, or records `network: not enforced` where the host cannot.
  - A Claude Code `PreToolUse` hook (`spike-guard.sh`) limits `Write`/`Edit` to the spike's worktree and `Bash` to `plan.sh spike exec`.
  - The spike never commits or pushes. Its files, exit code and output are copied to `.opsx/plans/<name>/spikes/<id>/` and the worktree is removed. The spike's output then becomes ordinary `file:` evidence for `questions.sh cite`, which the challengers can attack.
- **`skills/opsx-plan/plan.sh`** handles the deterministic parts:
  - names (`new`, `name`, `open`);
  - the plan window (`window`);
  - the plan page (`note`, `evidence`, `page`);
  - linking `questions.sh` runs to the plan;
  - budget accounting and the fits-the-budget check (`budget`, `fits`);
  - the spike lifecycle (`spike new | exec | done | abort`);
  - user answers saved as citable files (`answer`);
  - task criteria, the conformance matrix, scope marks and the ready gate (`criterion add`, `cover`, `scope`, `conformance`, `accept`, `ready`);
  - the plan file skeleton and its `## Not covered` list (`status`);
  - `--continue`.
- **`reference.md` coverage modes** gain a `plan` row (kinds `open` and `decision`).
- **`install.sh`**:
  - installs `opsx-plan` into the six skill folders;
  - converts `ops-spike` for every CLI. Its Claude Code guard is templated like `monitor-guard.sh`. On Cursor CLI the subagent has no hook, and the README says so. OpenCode allows bash only for `plan.sh spike exec`.
  - On Codex CLI and Gemini CLI the parent runs each spike itself through `plan.sh spike exec`, after saying once that the guard does not apply there.
  - Adds `--skip-plan` and the uninstall steps.
- **README:**
  - a new section, "Planning before a proposal" (`/opsx-plan`), covering the plan window, `--here` and the plan page;
  - an overview tree line;
  - an install table row.
- **Tests:** `tests/test-plan.sh` covers:
  - `plan.sh`: budget, linking, the spike lifecycle in a scratch repo, guard decisions and `--continue`;
  - the plan window on a private `tmux -L` server, and `--here` and the refusal without tmux;
  - the page: every section, escaping, a clean rebuild, and publishing through a stub `expose.sh` or the local-only path;
  - the install in a scratch HOME.

Out of scope:
- changing `/opsx:propose` (it is OpenSpec's upstream skill);
- writing to tickets, design.md or specs;
- running spikes in the dev container (a later option).

## Capabilities

### New Capabilities
- `plan-research`: the `/opsx-plan` skill. It covers:
  - the plan window (default) and `--here`;
  - the pipeline and its two user checkpoints;
  - the plan page and its publication;
  - the conformance check against the task's goal, scope and acceptance criteria, and the ready gate;
  - the plan file and its sections;
  - the subagent budget, the worst-case estimate and `--continue`;
  - derived rounds;
  - the spike lifecycle and its guard;
  - the `ops-spike` agent per CLI;
  - `plan.sh`;
  - installation and documentation.

### Modified Capabilities
(none: the question-research engine is used as it is. The new `plan` coverage mode is a row in `reference.md`, which plan-research specifies.)

## Impact

- New:
  - `skills/opsx-plan/SKILL.md`, `skills/opsx-plan/plan.sh`, `skills/opsx-plan/plan-page.py` and `skills/opsx-plan/spike-guard.sh`;
  - `agents/opsx-spike.md`;
  - `tests/test-plan.sh`.
- Changed:
  - `skills/opsx-questions/reference.md` (the `plan` coverage row);
  - `install.sh`: install and uninstall of the skill and the agent, `--skip-plan`, and the guard templating in `install_claude_agent`, which must also match `spike-guard.sh`;
  - `agents/models.conf` (`claude.spike`; Cursor and OpenCode `inherit`);
  - `skills/opsx-run/opsx-window.sh` (`models --all` lists the `spike` role for claude, agent and opencode);
  - `openspec/config.yaml` (the context names `ops-spike` and `tests/test-plan.sh`);
  - `README.md`.
- Runtime:
  - plans live in the repository's git-ignored `.opsx/plans/`;
  - spike worktrees live in `${XDG_STATE_HOME:-~/.local/state}/tmux-opsx/spikes/`;
  - published plan pages live in `${XDG_STATE_HOME:-~/.local/state}/tmux-opsx/plans/<project>/`;
  - the plan window's fork state lives under `/fork`'s state directory.
- Uses, unchanged: `skills/fork/fork.sh` (`open --window --write`, `native`) and `skills/expose/expose.sh` (`up --dir`).
- Risk: a spike runs code the agent wrote. Several limits contain this: per-spike approval, the worktree-only write guard, `plan.sh spike exec` as the only shell, the timeout, no network by default, and no commit or push. Cursor CLI's subagent cannot be guarded by a hook, so there the protection is the approval and the agent's instructions only.
