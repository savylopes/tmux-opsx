# Design

## Context

See proposal.md for the motivation. Today's spike pieces:

- `skills/opsx-plan/plan.sh spike probe|new|exec|done|abort`: the lifecycle, which is heavily hardened.
  - `exec` runs under namespaces, Landlock and seccomp through `spike-sandbox.py`, with mode restoring and logging.
  - `done` distrusts the worktree, caps the copy and reports ref changes.
  - Spike state lives in `.opsx/plans/<plan>/spikes/<id>/`. The worktree is `~/.local/state/tmux-opsx/spikes/<project>-<plan>-<id>/`.
  - `spike new` enforces the plan's `max_spikes`.
- `skills/opsx-plan/spike-guard.sh`: the Claude Code `PreToolUse` hook of `ops-spike`. It allows Bash only as `<plan.sh next to the guard> spike exec ...`.
- `skills/opsx-plan/SKILL.md` step 4 "Spikes": the only written spike procedure.
- `openspec/specs/plan-research`: 25 spike requirements, most of them about `plan.sh` behaviour.

## Goals / Non-Goals

**Goals**
- Run one spike with one command, with the same approval, isolation and evidence as inside a plan.
- One written spike procedure that both skills follow.
- No change to the sandbox, the guard or the evidence format.

**Non-Goals**
- Spikes outside a disposable worktree: no access to the real checkout or branch, no runs longer than 600 s, no persistent state. That is a different safety model (the "execution" option B from the exploration) and a later change.
- A tmux window for `/opsx-spike`.
- An HTML page for a spike.

## Decisions

### D1. Reuse plan.sh with a spike-only plan instead of moving the machinery
`/opsx-spike` creates a plan of kind `spike` and runs the existing `plan.sh spike` subcommands on it.
- The sandbox, the guard (which accepts only `plan.sh spike exec`), the exec log, the evidence copy and their 25 requirements keep working unchanged.
- A standalone spike's evidence lands in the same place and format as a plan spike: `.opsx/plans/<name>/spikes/s1/`, with `result.md`, `exec.log` and the copied files.

*Rejected:* moving the lifecycle into a new `skills/opsx-spike/spike.sh` and making `plan.sh spike` a wrapper. That rewrites the most security-sensitive code, the guard's path rule and two dozen requirements, with no change in behaviour for the user. *Rejected:* a standalone spike state directory such as `.opsx/spikes/`. It would need its own safe-directory, meta and copy code, or a second root in `plan.sh`.

### D2. The procedure lives in opsx-spike, and opsx-plan follows it
`skills/opsx-spike/SKILL.md` gets a `## Spike procedure` section in plan-neutral terms (`<plan>`, `<id>`, `$PL` = the installed `opsx-plan/plan.sh`). It covers:
- the plan fields;
- the probe lines and what to say about `isolation: partial`;
- `run | edit | skip`, and that nothing runs without `run`;
- `spike new`;
- the `ops-spike` brief per CLI: Claude Code, Cursor CLI and OpenCode use the subagent with the absolute `plan.sh` exec line; Codex CLI and Gemini CLI run it themselves after a one-time guard notice;
- validating the `VERDICT` against `exec.log`;
- `spike done` and `spike abort`, and showing the `## Repository changes` section.

`skills/opsx-plan/SKILL.md` step 4 "Spikes" becomes:
1. check `fits <plan> 1`;
2. follow the Spike procedure of `/opsx-spike` (it gives the path of that file next to `opsx-plan/` in the skill root), with this plan and the item id as `<id>`;
3. on `skip`, the item stays `needs-human` with the reason `spike skipped`;
4. cite the copied files as evidence.

A test checks that the plan skill no longer restates the procedure. It looks for the brief's exec-line wording, so the two copies cannot drift apart.

### D3. Spike-only plans
`plan.sh new <name> --kind spike --source spike:<question>`:
- meta `kind=spike`, budget 1, rounds 0, max-spikes 1;
- an explicit `--budget`, `--rounds` or `--max-spikes` with another value exits 2;
- the skeleton `.opsx/plans/<name>.md` has `## Question`, `## Spike plan` and `## Result`, which the skill fills from the approved plan and from `result.md`.

`conformance`, `ready`, `continue`, `page` and `window` exit 2 on a spike plan with "<name> is a spike (made by /opsx-spike); this command is for plans". `status` adds `kind=spike`. `spike new` on a spike plan accepts only the id `s1`. Plans without a `kind` line are `kind=plan`, so nothing existing changes.

Names: `--name N` or a slug of the question (lowercase, `[a-z0-9-]`, at most 24 characters) with a `spike-` prefix. `plan.sh new` already adds `-2`, `-3` when another source holds the name. The same question again (same source) is refused, as for plans. The skill then offers `--name` with a new name, or shows the earlier result.

### D4. `plan.sh list`
`plan.sh list [--kind plan|spike]` prints one line per plan of the checkout, newest first: `<name> <kind> <created> <source>`. For a spike it adds `state=<open|done|aborted|none> verdict=<v|->`. It reads only `meta` and `spike.meta` through the existing safe-directory checks, and refuses inside a spike exec like every other `plan.sh` command. `/opsx-spike list` runs `list --kind spike`.

### D5. Inline, no window
`/opsx-spike` runs in the calling session. A spike lasts at most 600 s of exec time, and the user must approve it before it runs, so a separate window would only add a hop. The `ops-spike` subagent runs in the foreground. *Rejected:* a window through `/fork` like `/opsx-plan`. That machinery exists for long multi-round research.

### D6. Install and the guard path
`install.sh` copies `skills/opsx-spike/SKILL.md` into each skill root (the same roots as `opsx-plan`, through `questions_skill_roots`) when the plan skill is installed. The skill finds `plan.sh` as `<its own folder>/../opsx-plan/plan.sh`, and refuses with a clear message when that file is missing (for example after `--skip-plan`). The `ops-spike` hook keeps `opsx-plan/spike-guard.sh` and its rule (only that `plan.sh`), so the guard stays as it is.

## Risks / Trade-offs

- [The name "plan" for a single spike is a little odd: spike-only plans sit in `.opsx/plans/`.] → `kind=spike`, the short skeleton, `list --kind`, and refusals that name `/opsx-spike` keep the two apart. A rename can come later without changing behaviour.
- [`/opsx-plan` now depends on another skill's file for its procedure.] → Both are installed and removed together. `test-spike.sh` checks that the reference from the plan skill resolves in an installed scratch HOME.
- [A standalone spike has no budget beyond its single spike.] → Fixed at max-spikes 1 per spike plan. Each `/opsx-spike` call still needs an explicit `run`.

## Migration Plan

Rerun `./install.sh`. Existing plans are read as `kind=plan` and are unchanged. Rollback: reinstall the previous version; spike plans already created stay readable as files.
