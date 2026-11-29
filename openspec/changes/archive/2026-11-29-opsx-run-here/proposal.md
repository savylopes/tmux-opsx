# Proposal

## Why

`/opsx-run <change> apply [--validate]` always hands the work to a tmux window. That keeps the calling session free, but it also has costs:
- tmux has to be installed;
- the run needs a dispatcher window with its own `/goal`;
- every permission prompt and question appears in a window the user may not be watching. A recent `apply --validate` run sat for more than a day on one unanswered prompt in its window.

Sometimes the user wants the opposite: to run the change in the conversation they are in, watch it, and answer prompts there.

## What Changes

- **New opt-in flag `--here` for the `apply` action only:**
  - `/opsx-run <change> apply --here`
  - `/opsx-run <change> apply --validate --here`
  - `--here` is also accepted after the default action (`/opsx-run <change> --validate --here`).

  With `--here`, the current session is the dispatcher. It runs the same steps as the window prompts, `apply` or `validate`:
  - ops-applier, and for `--validate` ops-eval, ops-reviewer, ops-security and ops-qa;
  - the same fix rounds and the same `<MODELS>` block;
  - the same `opsx/<change>` branch and `../wt-<change>` worktree.

  No tmux window or session is created, and no `/goal` is set. The loop runs inside the turn.
- **No tmux required.** `--here` works when `tmux` is not installed or the session is outside tmux. The "never fall back to running the work inline" precondition gains this single, explicit exception.
- **Refuse when a window owns the change.** If a window tagged `@opsx_change=<change>` exists in this project, the action stops before anything runs. The refusal says to close the window first (`/opsx-run <change> close`). A new read-only `opsx-window.sh find <change>` helper answers that check. It prints the window id and exits 0, or exits 1 when there is no window, no project session or no tmux.
- **No window side effects.** There is no `mark`, no title badge and no `@opsx_*` tags.
  - QA gets `PREVIEW_URL: none — --here runs without tmux previews` and starts the app itself, which is the existing fallback.
  - When notifications are configured, one `finished` push is sent at the end through `opsx-notify.sh send`, with status `done` or `fail`. Without configuration it does nothing.
- **Codex CLI and Gemini CLI** do the applier, eval, review, security and QA work themselves in this conversation, as their windows do today.
- **Docs and tests:**
  - `skills/opsx-run/SKILL.md`: the usage lines, the exception in the preconditions, the `apply --here` row in the actions table, the refusal, and a short section on the context cost and on setting a `/goal` by hand.
  - `README.md`: the `/opsx-run` usage.
  - `tests/test-run-here.sh`: `find` on a private tmux server and without tmux, plus SKILL.md contract checks.

Out of scope:
- `--here` for `eval`, `review`, `security`, `qa`, `archive`, `status`, `close` or free-form text: they stay window-only.
- Previews without tmux.
- Changing the window flow.

## Capabilities

### New Capabilities
- `run-here`: running `/opsx-run`'s `apply` and `apply --validate` pipeline in the calling session. It covers:
  - the `--here` flag and where it is accepted;
  - running without tmux;
  - the refusal when a window owns the change, and the `opsx-window.sh find` helper;
  - which gates and fix rounds run;
  - the QA preview fallback;
  - the final notification and the absence of window side effects;
  - documentation.

### Modified Capabilities
(none: the window pipeline in `opsx-validate-pipeline` is unchanged. `run-here` reuses its gate order and fix rules by reference.)

## Impact

- `skills/opsx-run/SKILL.md`: usage, preconditions, actions table, a new "`--here`" section, and the inline dispatcher steps, which reuse the `apply` and `validate` prompt templates.
- `skills/opsx-run/opsx-window.sh`: a new `find <change>` subcommand over the existing `find_change_window_quiet` lookup, plus its `--help` line.
- `README.md`: the `/opsx-run` usage and a note in the "apply --validate" text.
- `tests/test-run-here.sh` (new).
- `./install.sh` copies the changed files. No installer logic changes.
- Risk: a long `--validate` run grows this conversation's context with every gate report and fix round. The SKILL.md says so and recommends the window for long runs.
