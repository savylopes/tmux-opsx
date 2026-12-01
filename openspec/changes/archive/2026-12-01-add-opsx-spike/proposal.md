# Proposal

## Why

A spike (a proof of concept: one minimal experiment that settles a question only running code can answer) can run today only inside `/opsx-plan`. To prove one thing, the user goes through framing, the coverage check, checkpoint 1 and a plan budget. The alternative is driving `plan.sh new` / `spike new` / `ops-spike` / `spike done` by hand. The spike procedure itself (approval, isolation probe, `ops-spike`, verdict check, evidence copy) is written only inside the `/opsx-plan` skill, so nothing else can reuse it.

## What Changes

- **New `/opsx-spike "<question>" [--network] [--timeout S] [--name N]` skill** (`skills/opsx-spike/SKILL.md`). It runs inline in the calling session, with no tmux window, because a spike is short and needs the user's approval anyway. Its steps:
  1. Read the question, and the repository where needed, and draft the spike plan: question, hypothesis, files, command, pass and fail criterion, network, time limit.
  2. Show the plan with the host's isolation lines (`plan.sh spike probe`). The user picks `run | edit | skip`; nothing runs without `run`.
  3. On `run`: create a **spike-only plan**, then run the spike (worktree, `ops-spike`, validation, `spike done`).
  4. Report the verdict, the evidence path (`.opsx/plans/<name>/spikes/s1/`), the isolation state, and any repository change.
- **One spike procedure, used by both skills.** `skills/opsx-spike/SKILL.md` gets a `## Spike procedure` section that becomes the only description of how a spike runs: plan fields, probe, approval, `spike new`, the `ops-spike` brief per CLI, result validation, `spike done` and `spike abort`. `/opsx-plan` step 4 "Spikes" keeps only what is specific to plans and points to that procedure for everything else. The plan-specific parts are the `fits` check, `skip` making the item `needs-human`, and citing the copied files as evidence.
- **Spike-only plans in `plan.sh`.** The spike machinery is reused unchanged: the sandbox, the guard and the evidence copy stay in `plan.sh`, `spike-sandbox.py` and `spike-guard.sh`.
  - `plan.sh new <name> --kind spike` records `kind=spike` in the meta. It sets budget 1, rounds 0 and max-spikes 1, rejects other values for those, and writes a short skeleton (`## Question`, `## Spike plan`, `## Result`).
  - `conformance`, `ready`, `continue`, `page` and `window` refuse a spike plan with a message that names `/opsx-spike`. `status` prints `kind=spike`.
  - New `plan.sh list [--kind plan|spike]` lists the plans of the checkout: name, kind, source, and for spikes the state and verdict. `/opsx-spike list` uses it.
- **`ops-spike` serves both skills.** Its description and brief wording name `/opsx-spike` and `/opsx-plan`. The tools, hook and limits do not change.
- **Install.** `install.sh` installs `skills/opsx-spike/` into every skill root next to `opsx-plan`, because it calls the installed `opsx-plan/plan.sh`. `--skip-plan` skips both, and `--uninstall` removes both. `skills/opsx-guide/reference.md` is regenerated, and the README component tree gains `/opsx-spike`.

## Capabilities

### New Capabilities

- `spike-run`: the standalone `/opsx-spike` skill, the shared spike procedure, spike-only plans and `plan.sh list`.

### Modified Capabilities

- `plan-research`:
  - "Spike approval" now points to the shared procedure in `skills/opsx-spike/SKILL.md`;
  - "Plan file sections" applies to plans of kind `plan`;
  - "Spike agent" names both skills.

## Impact

- `skills/opsx-spike/SKILL.md` (new); `skills/opsx-plan/SKILL.md` (the Spikes section is shortened and points to the procedure); `skills/opsx-plan/plan.sh` (`--kind`, `list`, refusals); `agents/opsx-spike.md` (description).
- `install.sh` (install and uninstall of the new skill folder); `tests/test-plan.sh` (spike-plan cases); a new `tests/test-spike.sh` for the skill text checks; `skills/opsx-guide/reference.md` (regenerated); the README.
- No change to the sandbox, the guard or the evidence format. Plans created before this change have no `kind` line and are read as `kind=plan`.
