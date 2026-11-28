## 1. Window lookup helper

- [ ] 1.1 Add `opsx-window.sh find <change>`:
  - prints the id from `find_change_window_quiet` and exits 0;
  - prints nothing and exits 1 when the result is empty or `tmux` is missing;
  - never creates a session;
  - has a line in the usage/`--help` block.

  Create `tests/test-run-here.sh` (private tmux server via `tmux -L`, scratch HOME, never the live session) with three cases: "Window found" (a tagged window in the project session, called from outside tmux), "No window" (exit 1, no new session) and "No tmux" (a `PATH` without `tmux`). Verify with `bash tests/test-run-here.sh` and `shellcheck skills/opsx-run/opsx-window.sh`.

## 2. SKILL.md: flag, preconditions, refusal

- [ ] 2.1 In `skills/opsx-run/SKILL.md`, add the usage lines `/opsx-run <change> apply --here` and `/opsx-run <change> apply --validate --here`.
- [ ] 2.2 Change the tmux precondition to name `apply --here` as its only exception.
- [ ] 2.3 Add an `apply --here` row to the actions table.
- [ ] 2.4 Add the rule that any other action given `--here` is refused before anything runs.
- [ ] 2.5 Verify 2.1–2.4 with SKILL.md contract checks in `tests/test-run-here.sh` (grep for the usage lines, the precondition exception and the apply-only refusal).

## 3. SKILL.md: the `--here` section

- [ ] 3.1 Add a `### apply --here — this session is the dispatcher` section after the `apply --validate` section. It must say:
  - first run `opsx-window.sh find <change>`, and refuse on exit 0 (any status) with the window id and `/opsx-run <change> close`;
  - then run `openspec status`, `detect-cli`, `detect-model` and `models` as for `apply`, with model flags applying to this run only;
  - follow the `apply` or `validate` template with the D1 substitutions: no `ensure`/`send`/`/goal`/`mark`, and `PREVIEW_URL: none — --here runs without tmux previews`;
  - foreground subagents on Claude Code, Cursor CLI and OpenCode; in-session work on Codex CLI and Gemini CLI;
  - end condition: every gate `PASS`/`SKIP` with no leftover P0/P1, or apply failed;
  - the final `opsx-notify.sh send --status done|fail finished here:<change> …` call;
  - the report: branch, worktree, each gate's verdict, fix rounds;
  - the context-cost note, recommending the window for long runs and saying the user may set `/goal` by hand.

  Verify with contract checks in `tests/test-run-here.sh` for each requirement scenario: "No window calls", "Pipeline by reference", "Per-CLI behaviour documented", "Refusal documented", "Preview fallback documented", "Final push documented", "Report documented" and "Cost note".

## 4. README and install

- [ ] 4.1 Add `apply --here` and `apply --validate --here` to the `/opsx-run` usage in `README.md`, with a short paragraph on the busy session, the context growth, the window recommendation and the refusal when a window owns the change.

  Verify with the README part of the "Cost note" check.
- [ ] 4.2 Run `./install.sh` in a scratch HOME. Verify that the installed `~/.claude/skills/opsx-run/SKILL.md` contains `--here` and that `opsx-window.sh find` is present. Then run `bash tests/test-run-here.sh` and `openspec validate opsx-run-here --strict`, and verify both pass.
