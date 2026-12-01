# spike-run Specification

## Purpose

TBD - created by archiving change add-opsx-spike. Update Purpose after archive.

## Requirements

### Requirement: Standalone spike command
The repo SHALL ship `skills/opsx-spike/SKILL.md` with the trigger `/opsx-spike "<question>" [--network] [--timeout S] [--name N]`. It SHALL run inline in the calling session, without opening a tmux window, and SHALL work from Claude Code, Cursor CLI, Codex CLI, OpenCode and Gemini CLI.

#### Scenario: Usage documented
- **WHEN** `skills/opsx-spike/SKILL.md` is read
- **THEN** its usage names the question argument, `--network`, `--timeout`, `--name` and `list`, and says it runs in the calling session without a window

### Requirement: Spike plan drafted before anything runs
`/opsx-spike` SHALL draft a spike plan from the question before creating anything: the question, the hypothesis, the files, the command, the pass and fail criterion, the network need and the time limit (default 120 s, at most 600 s). It SHALL create no plan, worktree or subagent before the user answers `run`.

#### Scenario: Nothing created before run
- **WHEN** `skills/opsx-spike/SKILL.md` is read
- **THEN** it says `plan.sh new` and `spike new` run only after the user chose `run`

### Requirement: Shared spike procedure
`skills/opsx-spike/SKILL.md` SHALL hold a `## Spike procedure` section that is the only written description of running a spike. It SHALL cover:
- the plan fields and the `plan.sh spike probe` isolation lines;
- the `run | edit | skip` choice, with no spike running without `run`;
- `spike new`, and the `ops-spike` brief with the exact `spike exec` line per CLI;
- validating the verdict against `exec.log`, then `spike done` or `spike abort`, and showing repository changes.

#### Scenario: Procedure complete
- **WHEN** the `## Spike procedure` section is read
- **THEN** it names the plan fields, `spike probe`, `run | edit | skip`, `spike new`, the `ops-spike` brief for Claude Code, Cursor CLI and OpenCode, the self-run path for Codex CLI and Gemini CLI, `exec.log`, `spike done`, `spike abort` and `## Repository changes`

### Requirement: Spike-only plan
`plan.sh new <name> --kind spike` SHALL create a plan whose meta has `kind=spike`, budget 1, rounds 0 and max-spikes 1. It SHALL exit 2 when `--budget`, `--rounds` or `--max-spikes` is given with another value. It SHALL write a skeleton plan file with the headings `## Question`, `## Spike plan` and `## Result`, in that order.

#### Scenario: Spike plan created
- **WHEN** `plan.sh new spike-stream --kind spike --source 'spike:can the export stream?'` runs in a scratch repo
- **THEN** the meta has `kind=spike`, `budget=1`, `rounds=0` and `max_spikes=1`, and the plan file has the three headings in order

#### Scenario: Conflicting limits refused
- **WHEN** `plan.sh new s --kind spike --source spike:x --max-spikes 2` runs
- **THEN** it exits 2 and creates no plan

#### Scenario: Existing plans unchanged
- **WHEN** a plan made before this change has no `kind` line and `plan.sh status` runs on it
- **THEN** it reports the plan as `kind=plan` and behaves as before

### Requirement: Plan-only commands refuse spike plans
`plan.sh conformance`, `ready`, `continue`, `page` and `window` SHALL exit 2 on a plan of kind `spike`, with a message naming `/opsx-spike`. `plan.sh status` SHALL include `kind=spike`. On a spike plan, `plan.sh spike new` SHALL accept only the spike id `s1`.

#### Scenario: Ready refused
- **WHEN** `plan.sh ready spike-stream` runs on a spike plan
- **THEN** it exits 2 and the message contains `/opsx-spike`

#### Scenario: Second spike refused
- **WHEN** `plan.sh spike new spike-stream s2` runs on a spike plan
- **THEN** it exits non-zero and creates no worktree

### Requirement: List plans and spikes
`plan.sh list [--kind plan|spike]` SHALL print one line per plan of the checkout, newest first, with its name, kind, creation time and source. A spike plan's line SHALL add its spike state and verdict. `plan.sh list` SHALL be refused inside a spike exec, like every other `plan.sh` command.

#### Scenario: Spike listed with its verdict
- **WHEN** one plan and one spike plan whose spike finished `confirmed` exist and `plan.sh list --kind spike` runs
- **THEN** it prints exactly one line, for the spike plan, containing `verdict=confirmed`

### Requirement: Spike result reported
After the spike, `/opsx-spike` SHALL fill the spike plan file from the approved plan and `result.md`. It SHALL report the verdict, the evidence path `.opsx/plans/<name>/spikes/s1/`, the `isolation:` state from the exec log (saying plainly when it is `partial`), and any repository change listed by `spike done`. On `skip` it SHALL create nothing and report that the spike was skipped.

#### Scenario: Report documented
- **WHEN** `skills/opsx-spike/SKILL.md` is read
- **THEN** its report step names the verdict, the evidence path, the isolation state, the repository changes and the skip case

### Requirement: Spike skill installed with the plan skill
`install.sh` SHALL install `skills/opsx-spike/` into every skill root that receives `opsx-plan`. `--skip-plan` SHALL skip both, and `--uninstall` SHALL remove both. The skill SHALL locate `plan.sh` as `../opsx-plan/plan.sh` from its own folder, and SHALL stop with a message naming `install.sh` when that file is missing.

#### Scenario: Installed next to opsx-plan
- **WHEN** `./install.sh` runs in a scratch HOME
- **THEN** `~/.claude/skills/opsx-spike/SKILL.md` and `~/.claude/skills/opsx-plan/plan.sh` both exist

#### Scenario: Skipped with the plan skill
- **WHEN** `./install.sh --skip-plan` runs in a fresh scratch HOME
- **THEN** no `opsx-spike` folder exists in any skill root
