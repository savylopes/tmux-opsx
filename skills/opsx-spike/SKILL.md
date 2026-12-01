---
name: opsx-spike
description: "Run one spike (a proof of concept: one minimal, user-approved experiment that settles a question only running code can answer) inline in the current session, without a plan and without a tmux window: draft the spike plan (question, hypothesis, files, command, pass and fail criterion, network, time limit), show it with the host's isolation lines, and only after the user picks run create a spike-only plan (plan.sh new --kind spike) and run it in a disposable detached worktree through ops-spike and plan.sh spike exec (sandboxed, network off unless approved). Reports the verdict, the evidence in .opsx/plans/<name>/spikes/s1/, the isolation state and any repository change. Holds the shared Spike procedure that /opsx-plan follows too. /opsx-spike list shows earlier spikes. Works from Claude Code, Cursor CLI, Codex CLI, OpenCode and Gemini CLI. Use when the user types /opsx-spike, or asks to 'do a spike', 'prove that ...', 'build a proof of concept', 'try this quickly'. Trigger: /opsx-spike"
trigger: /opsx-spike
---

# /opsx-spike

Settle one question that only running code can answer, with one small experiment the user approves first. It is the spike step of `/opsx-plan` without the plan around it: no framing, no coverage check, no budget beyond the single spike. The evidence lands where a plan spike's does, in the same format.

## Usage

```
/opsx-spike "<question>" [--network] [--timeout S] [--name N]
/opsx-spike list
/opsx-spike "can the export stream rows instead of buffering them?"
/opsx-spike "does the API accept gzip bodies?" --network --timeout 300
```

- `"<question>"`: the question the spike settles. Without one, take it from the conversation and confirm it with the user.
- `--network`: the spike may use the network (off by default; the user still approves it in the plan).
- `--timeout S`: the time limit per exec, default 120 s, at most 600 s.
- `--name N`: the spike's name. Default: `spike-` plus a slug of the question (lowercase, `[a-z0-9-]`, at most 24 characters, no leading or trailing `-`).
- `list`: the spikes of this checkout, see "List".

It **runs in the calling session**, inline, without a window: no tmux is needed and no window is opened. A spike lasts at most 600 s of exec time and needs your approval before it runs, so a separate window would only add a hop. On Claude Code the `ops-spike` subagent runs in the foreground.

## Files

The skill uses the installed `/opsx-plan` helper, `plan.sh`, which sits next to this skill's folder: `<this folder>/../opsx-plan/plan.sh`. Resolve it once:

```bash
SPK=$(ls ~/.claude/skills/opsx-spike/SKILL.md ~/.cursor/skills/opsx-spike/SKILL.md \
  ~/.agents/skills/opsx-spike/SKILL.md ~/.codex/skills/opsx-spike/SKILL.md \
  ~/.config/opencode/skills/opsx-spike/SKILL.md ~/.gemini/skills/opsx-spike/SKILL.md 2>/dev/null | head -n1)
PL=$(dirname "$SPK")/../opsx-plan/plan.sh
[ -f "$PL" ] && PL=$(cd "$(dirname "$PL")" && pwd -P)/plan.sh
```

When `$PL` is not a file (for example after `install.sh --skip-plan`), stop and tell the user: "/opsx-spike needs the /opsx-plan helper plan.sh next to it; rerun ./install.sh without --skip-plan." Do nothing else. Run `"$PL" --help` for every `plan.sh` command.

Untrusted text (the question, conversation turns, subagent output, command output) never goes inside a shell argument, an `echo`/`printf` or a heredoc: write it to a scratch file with your file-write tool. Values you pass as arguments (the name, the source) are single-quoted with every `'` written as `'\''`; the source is `spike:` plus the question on one line, at most 200 characters.

## Steps

1. **Draft the spike plan.** Read the question, and the repository where the plan needs it (the files the experiment touches, how to run them). Draft the plan fields of the Spike procedure below. Create nothing yet: no plan, no worktree, no subagent.
2. **Approve.** Show the plan with the isolation lines and offer `run | edit | skip`, as the procedure says. **`plan.sh new` and `spike new` run only after the user chose `run`.** On `skip`, create nothing and report that the spike was skipped.
3. **Create the spike-only plan** on `run`:

   ```bash
   "$PL" new '<name>' --kind spike --source 'spike:<question>'
   ```

   It prints the name to use (`-2`, `-3` when another source holds it). It has budget 1, rounds 0 and one spike, `s1`. The same question again (same source) is refused: show the earlier result (`"$PL" status '<name>'` and `.opsx/plans/<name>/spikes/s1/result.md`), or offer `--name` with a new name.
4. **Run the spike** with the Spike procedure, with `<plan>` = that name and `<id>` = `s1`.
5. **Fill the plan file** `.opsx/plans/<name>.md` (`"$PL" open '<name>'` prints its path) with your file-write tool: `## Question` (the question), `## Spike plan` (the approved plan, isolation lines included) and `## Result` (the verdict, the exec lines and exit codes, the copied files and any `## Repository changes`, from `.opsx/plans/<name>/spikes/s1/result.md`).
6. **Report** (see "Report").

## Spike procedure

The only written description of running a spike; `/opsx-plan` follows it too, with its plan's name and the item id. Below, `$PL` is the installed `opsx-plan/plan.sh`, `<plan>` the plan and `<id>` the spike id.

**Plan fields.** Show the spike plan:

- the question and the hypothesis;
- the files it will write;
- the command (run through `plan.sh spike exec`);
- the pass and fail criterion;
- network: no (default) or yes;
- the time limit: default 120 s, at most 600 s;
- the isolation this host enforces: the lines `"$PL" spike probe [--network]` prints (`--network` when the plan asks for network). With `isolation: partial (...)` say plainly which layer is missing and what the command could then do outside its worktree.

**Approval.** Then offer `run | edit | skip` (buttons where the CLI has a question tool). **No spike runs without `run`.** `edit` changes the plan and asks again. `skip` runs nothing; what it means for the caller is the caller's rule.

On `run`:

1. `"$PL" spike new '<plan>' '<id>' [--network] [--timeout S]` creates a detached worktree of `HEAD` outside the repository and prints its path. It refuses past the plan's `max-spikes` (a spike-only plan accepts only `s1`).
2. **Claude Code, Cursor CLI, OpenCode**: start one `ops-spike` subagent with a brief: the approved spike plan, the worktree path, and the exact exec line `<plan.sh> spike exec <plan> <id> -- <command...>`. On Claude Code the `plan.sh` in that line is the absolute path of `~/.claude/skills/opsx-plan/plan.sh` (the guard allows only the plan.sh next to it). On Cursor CLI no hook guards the subagent: only the approval and its instructions do. **Codex CLI, Gemini CLI**: say once that the spike guard does not apply here, then run the spike yourself: write the planned files in the worktree and run the command only through `"$PL" spike exec '<plan>' '<id>' -- <command...>`.
3. Validate the result: `VERDICT: confirmed|refuted|inconclusive`, its files and exit codes, against the exec log `.opsx/plans/<plan>/spikes/<id>/exec.log`. Each exec there records what was enforced (network, filesystem, sockets, processes, `isolation: full|partial`); with `partial` the spike could have acted outside its worktree, so tell the user. A verdict the exec log does not back (no exec, other exit codes, other files) is `inconclusive`. If a spike `.git` file was changed, `spike done` refuses: use `spike abort` and treat the spike as suspect.
4. `"$PL" spike done '<plan>' '<id>' --verdict <verdict>` copies the files, the exec log and a `result.md` to `.opsx/plans/<plan>/spikes/<id>/` and removes the worktree. Its `## Repository changes` section lists any branch, tag or other ref created, changed or deleted during the spike and any commit in the worktree (also warned about on stderr); it does not undo them. Where Landlock works git is read-only inside an exec, so `git branch`, `git checkout`, `git add` or `git stash` there fails. Show any such change to the user and treat the spike's verdict with suspicion. `"$PL" spike abort '<plan>' '<id>'` removes it without copying (also when the subagent failed or the user stops the spike). A spike never commits or pushes.

## Report

End with:

- the verdict (`confirmed`, `refuted` or `inconclusive`) and the decisive output in one or two lines;
- the evidence path `.opsx/plans/<name>/spikes/s1/` (`result.md`, `exec.log` and the copied files) and the plan file `.opsx/plans/<name>.md`;
- the isolation state: the network and `isolation:` lines from the exec log; say so plainly when it is `partial`, and which layer was missing;
- the repository changes `spike done` listed under `## Repository changes`, or that there were none;
- on `skip`: that the spike was skipped and nothing was created.

## List

`/opsx-spike list` runs `"$PL" list --kind spike` and shows its lines: `<name> spike <created> <source> state=<open|done|aborted|none> verdict=<v|->`, newest first. A spike left `open` (a session that died mid-spike) is closed with `"$PL" spike abort '<name>' s1`.

## Write only on command

Until the user commands otherwise, write nothing outside `.opsx/plans/` and the spike worktree (the one exception: `plan.sh new` adds `.opsx/plans/` to the repository `.gitignore` once). Do not edit the checkout, specs, tickets or memory, and do not commit or push.
