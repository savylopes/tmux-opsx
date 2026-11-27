# Proposal

## Why

Before `/opsx:propose` can write a good change, someone has to answer every question that can be answered from the repository, the specs, the tickets, the tests, external documentation or a quick experiment. Today that is done by hand: `/opsx:explore` with the user, then `/opsx-settle` and `/opsx-challenge` started one at a time, while questions that only running code can settle stay open. `/opsx-plan` runs that research as one budgeted pass. It asks the user only what the evidence cannot settle and leaves a plan file that `/opsx:propose` can start from.

## What Changes

- **New `/opsx-plan [input] [--budget N] [--rounds N] [--max-spikes N]` skill** (`skills/opsx-plan/SKILL.md`). It runs **inline** in the session that calls it, usually an `/opsx-task` session after `/opsx:explore`. Its steps:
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
  8. Write `.opsx/plans/<name>.md`. The `/opsx:propose` command is printed only when `plan.sh ready` passes, meaning every acceptance criterion is covered, accepted or put out of scope by the user, and the goal is not invalidated. Otherwise the plan prints the blocking criteria and the `--continue` command.

  The research follows `opsx-questions/reference.md` (the same briefs, validation and `ops-researcher`). The plan does not start the confirmation steps of `/opsx-settle` and `/opsx-challenge` a second time.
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
  - names (`new`, `open`);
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
  - a new section, "Planning before a proposal" (`/opsx-plan`);
  - an overview tree line;
  - an install table row.
- **Tests:** `tests/test-plan.sh` covers `plan.sh` (budget, linking, spike lifecycle in a scratch repo, guard decisions, `--continue`) and the install in a scratch HOME.

Out of scope:
- changing `/opsx:propose` (it is OpenSpec's upstream skill);
- writing to tickets, design.md or specs;
- running spikes in the dev container (a later option).

## Capabilities

### New Capabilities
- `plan-research`: the `/opsx-plan` skill. It covers:
  - the inline pipeline and its two user checkpoints;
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
  - `skills/opsx-plan/SKILL.md`, `skills/opsx-plan/plan.sh` and `skills/opsx-plan/spike-guard.sh`;
  - `agents/opsx-spike.md`;
  - `tests/test-plan.sh`.
- Changed:
  - `skills/opsx-questions/reference.md` (the `plan` coverage row);
  - `install.sh`: install and uninstall of the skill and the agent, `--skip-plan`, and the guard templating in `install_claude_agent`, which must also match `spike-guard.sh`;
  - `agents/models.conf` (`claude.spike`; Cursor and OpenCode `inherit`);
  - `skills/opsx-run/opsx-window.sh` (`models --all` lists the `spike` role for claude, agent and opencode);
  - `openspec/config.yaml` (the context names `ops-spike` and `tests/test-plan.sh`);
  - `README.md`.
- Runtime: plans live in the repository's git-ignored `.opsx/plans/`, and spike worktrees in `${XDG_STATE_HOME:-~/.local/state}/tmux-opsx/spikes/`.
- Risk: a spike runs code the agent wrote. Several limits contain this: per-spike approval, the worktree-only write guard, `plan.sh spike exec` as the only shell, the timeout, no network by default, and no commit or push. Cursor CLI's subagent cannot be guarded by a hook, so there the protection is the approval and the agent's instructions only.
