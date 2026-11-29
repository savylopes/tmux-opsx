# run-here Specification

## Purpose

TBD - created by archiving change opsx-run-here. Update Purpose after archive.

## Requirements

### Requirement: Here flag on apply
`/opsx-run` SHALL accept `--here` on the `apply` action, with or without `--validate`, and after the default action. `skills/opsx-run/SKILL.md` SHALL list `/opsx-run <change> apply --here` and `/opsx-run <change> apply --validate --here` in its usage.

#### Scenario: Usage lines
- **WHEN** `skills/opsx-run/SKILL.md` is read
- **THEN** its usage block contains `/opsx-run <change> apply --here` and `/opsx-run <change> apply --validate --here`

### Requirement: Here is apply-only
`--here` SHALL apply only to `apply`. Any other action given `--here` (`eval`, `review`, `security`, `qa`, `archive`, `status`, `close`, `merge`, `land`, `preview`, free-form text) SHALL be refused with a message saying `--here` works only with `apply`, before any window is created or any prompt is sent.

#### Scenario: Refusal documented
- **WHEN** `skills/opsx-run/SKILL.md` is read
- **THEN** it says `--here` works only with `apply` and that other actions given `--here` are refused before anything runs

### Requirement: Here runs in the calling session
With `--here`, the calling session SHALL act as the dispatcher. It SHALL run the steps of the `apply` prompt template, or of the `validate` template with `--validate`, itself, and SHALL NOT call `opsx-window.sh ensure` or `send`. It SHALL NOT create a tmux window or session, and SHALL NOT set a `/goal`.

#### Scenario: No window calls
- **WHEN** the `--here` section of `skills/opsx-run/SKILL.md` is read
- **THEN** it says the calling session runs the dispatcher steps itself, and that `ensure`, `send` and `/goal` are not used

### Requirement: Here runs the same pipeline
With `--validate --here`, the session SHALL run the gates in the order and with the fix rounds of the window validate pipeline: ops-applier, then ops-eval, ops-reviewer, ops-security and ops-qa, each fixed by ops-applier verbatim and re-run until it returns `PASS` or `SKIP`, or until apply fails. It SHALL use the same `<MODELS>` block, the `opsx/<change>` branch and the `../wt-<change>` worktree. Plain `apply --here` SHALL run ops-applier only.

#### Scenario: Pipeline by reference
- **WHEN** the `--here` section of `skills/opsx-run/SKILL.md` is read
- **THEN** it points to the `apply` and `validate` prompt templates for the steps, names the gate order, and says plain `apply --here` runs ops-applier only

### Requirement: Here gates run in the foreground
On Claude Code, Cursor CLI and OpenCode, the session SHALL start each gate as a subagent in the foreground (`run_in_background: false`) and SHALL NOT do a gate's work itself. On Codex CLI and Gemini CLI, the session SHALL do the applier, eval, review, security and QA work itself in the worktree, as their windows do.

#### Scenario: Per-CLI behaviour documented
- **WHEN** the `--here` section of `skills/opsx-run/SKILL.md` is read
- **THEN** it names foreground subagents for Claude Code, Cursor CLI and OpenCode, and in-session work for Codex CLI and Gemini CLI

### Requirement: Here needs no tmux
`--here` SHALL work when `tmux` is not installed and when the session is not inside tmux. The tmux precondition of `skills/opsx-run/SKILL.md` SHALL name `--here` as its only exception to "never fall back to running the work inline".

#### Scenario: Precondition exception
- **WHEN** the preconditions of `skills/opsx-run/SKILL.md` are read
- **THEN** the tmux precondition names `apply --here` as the only case that runs without tmux

### Requirement: Window lookup helper
`opsx-window.sh find <change>` SHALL print the window id and exit 0 when a window tagged `@opsx_change=<change>` exists in the caller's tmux session, or in the project session when the caller is outside tmux. It SHALL exit 1 and print nothing when there is no such window, no project session, or no `tmux` on `PATH`. It SHALL never create a session or window.

#### Scenario: Window found
- **WHEN** on a private tmux server a window is tagged `@opsx_change=demo` in the project session and `opsx-window.sh find demo` runs outside tmux from the project directory
- **THEN** it prints that window's `@<n>` id and exits 0

#### Scenario: No window
- **WHEN** `opsx-window.sh find demo` runs and no window carries that tag
- **THEN** it prints nothing, exits 1, and `tmux list-sessions` shows no new session

#### Scenario: No tmux
- **WHEN** `opsx-window.sh find demo` runs with a `PATH` that has no `tmux`
- **THEN** it prints nothing and exits 1

### Requirement: Refuse when a window owns the change
Before anything else runs, `apply --here` SHALL run `opsx-window.sh find <change>`. When that exits 0, it SHALL stop with a message naming the window and telling the user to close it first (`/opsx-run <change> close`). It SHALL do this whatever the window's status.

#### Scenario: Refusal documented
- **WHEN** the `--here` section of `skills/opsx-run/SKILL.md` is read
- **THEN** it runs `opsx-window.sh find <change>` first and refuses when it exits 0, naming `/opsx-run <change> close`, for a window in any status

### Requirement: Here QA preview fallback
With `--validate --here`, the session SHALL NOT start a preview. It SHALL pass ops-qa `PREVIEW_URL: none — --here runs without tmux previews`, so ops-qa starts the app itself.

#### Scenario: Preview fallback documented
- **WHEN** the `--here` section of `skills/opsx-run/SKILL.md` is read
- **THEN** it passes `PREVIEW_URL: none` to ops-qa and does not call `opsx-preview.sh`

### Requirement: Here has no window side effects
With `--here`, the session SHALL NOT call `opsx-window.sh mark` or set any `@opsx_*` tmux option. At the end it SHALL send one `finished` notification with status `done` or `fail` through `opsx-notify.sh send`, which does nothing when notifications are not configured.

#### Scenario: Final push documented
- **WHEN** the `--here` section of `skills/opsx-run/SKILL.md` is read
- **THEN** it says no `mark` is used and that one `opsx-notify.sh send --status done|fail finished` call ends the run

### Requirement: Here report
At the end, `apply --here` SHALL report:
- the branch and worktree;
- each gate's last `VERDICT:` line with any leftover findings;
- the number of fix rounds per gate;
- whether apply failed.

With `--validate`, the run SHALL end only when every gate returned `PASS` or `SKIP` with no leftover P0 or P1 findings, or when apply failed.

#### Scenario: Report documented
- **WHEN** the `--here` section of `skills/opsx-run/SKILL.md` is read
- **THEN** it lists the branch, the worktree, each gate's verdict, the fix rounds and the end condition

### Requirement: Here context cost documented
`skills/opsx-run/SKILL.md` and `README.md` SHALL say that `--here` keeps the session busy until the run ends and that every gate report and fix round grows the conversation. They SHALL recommend the window for long `--validate` runs, and say that the user can set a `/goal` by hand.

#### Scenario: Cost note
- **WHEN** `skills/opsx-run/SKILL.md` and `README.md` are read
- **THEN** both mention `--here`, the busy session, the context growth and the window recommendation
