# Design

## Context

See proposal.md for the motivation. Today, `skills/opsx-run/SKILL.md` makes every `apply` a window action:
- the caller runs `detect-cli`, `detect-model` and `models`, writes the `apply` or `validate` prompt, and calls `opsx-window.sh ensure` (with `--goal-file` for `--validate`);
- the window is the dispatcher and spawns the gate subagents;
- the tmux precondition says "Never fall back to running the work inline".

`opsx-window.sh` already has `find_change_window_quiet`, which returns the change's window id from the caller's session, or from the project session when the caller is outside tmux, without creating anything. It is not exposed as a subcommand.

## Goals / Non-Goals

**Goals**
- One flag that moves the existing dispatcher steps into the calling session, with no second copy of the pipeline to maintain.
- Never two dispatchers on one worktree.

**Non-Goals**
- `--here` for other actions.
- Previews without tmux.
- A goal or continuation mechanism for the inline run.

## Decisions

### D1. The prompt templates stay the single source of the steps
The `--here` section does not restate the eleven validate steps. It tells the caller to follow the `apply` or `validate` template under "Window prompts", with these substitutions:
- "this window" means this session;
- skip the goal paragraph and every `opsx-window.sh mark` call;
- skip step 9's preview commands and pass `PREVIEW_URL: none — --here runs without tmux previews`;
- end with the final push and the report.

**Why:** the window and `--here` cannot drift apart. A fix to a template applies to both.

**Alternative rejected:** a separate `here` template. It would duplicate eleven steps that change often.

### D2. The refusal comes first, and uses a new `find` subcommand
`opsx-window.sh find <change>` wraps `find_change_window_quiet`:
- it prints the id and exits 0;
- an empty result exits 1;
- with no `tmux` on `PATH`, it exits 1.

The refusal does not depend on the window's status (decision A from explore): even an idle window can receive a prompt later and start writing to the same worktree.

**Why a subcommand:** the SKILL.md must not parse `list` output or call tmux itself (the project rule is "go through `opsx-window.sh`"), and `find` is easy to test on a private server.

**Scope:** like every other lookup, only the caller's session, or the project session when outside tmux. A window of the same change in an unrelated tmux session of another project is not found. That matches how `send` and `status` resolve windows today.

### D3. No goal, no continuation
The inline loop runs inside one turn. Subagents run in the foreground, so the session blocks on each gate and continues by itself. The SKILL.md mentions that the user may set `/goal` by hand. The model cannot set a goal on Claude Code, and other CLIs with goal tools would be adding behaviour this change does not specify.

### D4. Notification through the stable `send` interface
At the end the session calls:

```
opsx-notify.sh send --status done|fail finished here:<change> "<change>: <verdict line>" -
```

`send` is the caller interface that the in-flight `replace-ntfy-with-openbot` change keeps, so this works before and after that change. With no settings, `send` exits 0 and does nothing.

The `<window-label>` argument becomes `here:<change>`, because there is no window id. No `--window` is passed, so the dedupe and "ask" logic keyed on window ids stays out of the way.

### D5. Model flags work as they do today
`--here` runs `opsx-window.sh models <change> [--agent-cli <cli>] [flags]` as the window flow does. Without a window, nothing is remembered: the `window` source never appears, and `--<agent>-model` flags apply to this run only. The SKILL.md says so in one line.

## Risks / Trade-offs

- [The conversation's context grows with every gate and fix round, and a long run can be compacted mid-pipeline] → The SKILL.md and README recommend the window for long `--validate` runs. The worktree and branch hold the state, so after a compaction the user can re-run `apply --validate --here`, and the applier reuses the existing branch.
- [The user starts `--here` and then opens a window for the same change from another session] → Not prevented, because the check runs once at the start. This is documented. The window flow has the same exposure today with two `/opsx-run` callers.
- [The QA gate is weaker without a preview URL] → It is the existing documented fallback: ops-qa starts the app itself.

## Migration Plan

This change is purely additive. Without `--here` nothing changes. `./install.sh` installs the updated SKILL.md and `opsx-window.sh`.
