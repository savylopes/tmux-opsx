---
name: opsx-plan
description: "Plan a change before /opsx:propose, in its own tmux window by default (a native fork of this conversation on Claude Code and OpenCode, a summary brief elsewhere, through /fork), or inline in the current session with --here (no tmux needed): frame the task into a goal, scope, acceptance criteria, open questions, decisions and spike candidates; research them within a fixed subagent budget through questions.sh settle and challenge runs (read-only ops-researcher) and user-approved spikes (ops-spike, a proof of concept in a disposable worktree); check the conclusion against every criterion and the scope; ask the user only the residue; write .opsx/plans/<name>.md and a clean HTML plan page published through /expose (plan.sh page), printing the /opsx:propose command only when plan.sh ready passes. Resume with --continue. Works from Claude Code, Cursor CLI, Codex CLI, OpenCode and Gemini CLI. Use when the user types /opsx-plan, or asks to 'plan this before proposing', 'research this task', 'do a spike'. Trigger: /opsx-plan"
trigger: /opsx-plan
---

# /opsx-plan

Research everything about a task that the repository, the specs, the tickets, the tests, external documentation or a quick experiment can settle, within a fixed budget, and ask the user only what the evidence cannot settle. The result is a plan file that `/opsx:propose` can start from. You orchestrate; `plan.sh` and `questions.sh` keep the numbers; the user decides at two checkpoints and approves every spike.

## Usage

```
/opsx-plan [input] [--budget N] [--rounds N] [--max-spikes N] [--continue] [--here]
/opsx-plan                                   # the task of this conversation, in its own window
/opsx-plan --here                            # the same, inline in this conversation (no tmux needed)
/opsx-plan MED-43 --budget 60
/opsx-plan "can we stream the export instead of buffering it?" --max-spikes 1
/opsx-plan med-43 --continue --budget 20     # resume: research only what was not covered
```

- `--budget` defaults to 40: the cap on subagents for the whole plan, coverage, researchers and spikes together.
- `--rounds` defaults to 2: the cap on derived rounds (follow-ups the validated answers raise).
- `--max-spikes` defaults to 3: the cap on spikes.
- `--continue` reopens an existing plan, adds `--budget` (default 40) to its budget and researches only the items that were not covered.
- A second `/opsx-plan` for the same plan selects its live window instead of opening another one.
- `--continue` also selects the live window when there is one, and `--continue` opens a new window when the old one is gone.
- Nothing is typed into a pane: with `--continue` and a live window you print the command to type there.
- `--here` runs the plan inline in this conversation instead of its own window. It needs no tmux.
- `--name <plan>` is internal: the brief of a plan window passes it so the window's agent uses the name its window was opened for.

## Runs in its own window

By default the plan runs in **its own tmux window**, named `plan-<name>`, so this session stays free and the plan has a place to return to. With **`--here`** it runs inline in this conversation instead, from step 1 below, and **no tmux command runs**: never call `plan.sh window` or `fork.sh` on that path. Either way the conversation that came before (for example `/opsx:explore` in an `/opsx-task` session) is the plan's context, and subagents see it only through the briefs you write.

Without `--here`:

1. **Name the plan** as step 1 says (`"$TK" find` in an `/opsx-task` session, else 2-4 kebab-case words, or the name given with `--continue`), then fix it without creating anything: `"$PL" name '<name>' --source '<source>'` prints `<name> new` or `<name> exists`. Use the name it prints.
2. **Return to a live window**: `"$PL" window '<name>'`.
   - `window <id> plan <name> reused`: the plan's window is live and now selected. Tell the user and stop. With `--continue`, also print the command to type there, `/opsx-plan <name> --continue --budget <N> --here`. Never type into a pane yourself.
   - `window <id> plan <name> here`: you are the plan window; go on with `--here`.
   - Exit 3 (not in tmux, or no tmux): stop and tell the user to run `/opsx-plan … --here` to plan in this conversation. **Never fall back to `--here` on your own.**
   - Exit 1 (no window): go on.
3. When `name` said `exists`, `--continue` was not given and no window is live, stop: tell the user to resume it with `/opsx-plan <name> --continue`.
4. **Open the window.** Ask fork.sh which brief to write, exactly as `/fork` does: `"$FK" native`. It prints `full …` (Claude Code, OpenCode: the window's agent is a native fork of this conversation) or `brief <reason>` (Cursor, Codex, Gemini, or no session id: it knows only the brief). Then pipe the brief (a quoted heredoc, or a scratch file for untrusted text) to:

   ```bash
   "$PL" window '<name>' --open --parent-model <your own model id> < <brief file>
   ```

   The brief:

   ```
   ## Question
   Run /opsx-plan now, in this window, with: <input> --here --name <name> [--budget N] [--rounds N] [--max-spikes N] [--continue]

   ## Context            (only for a `brief …` answer: goal, source, what the exploration found, 5-15 lines)

   ## Role
   You are the plan window of /opsx-plan for plan <name>. Run the plan with --here: do not open another window.
   ```

   It opens a **writable** fork (`fork.sh open --window --write`) in the repository root, names the window `plan-<name>`, tags it `@opsx_plan` / `@opsx_plan_repo` and prints `window <id> plan <name> opened` with the fork's `# context:` line. Tell the user where the plan runs and stop: the window does the rest.

## Files

Resolve the helpers once (they sit in the installed skill folders):

```bash
PL=$(ls ~/.claude/skills/opsx-plan/plan.sh ~/.cursor/skills/opsx-plan/plan.sh \
  ~/.agents/skills/opsx-plan/plan.sh ~/.codex/skills/opsx-plan/plan.sh \
  ~/.config/opencode/skills/opsx-plan/plan.sh ~/.gemini/skills/opsx-plan/plan.sh 2>/dev/null | head -n1)
QS=$(ls ~/.claude/skills/opsx-questions/questions.sh ~/.cursor/skills/opsx-questions/questions.sh \
  ~/.agents/skills/opsx-questions/questions.sh ~/.codex/skills/opsx-questions/questions.sh \
  ~/.config/opencode/skills/opsx-questions/questions.sh ~/.gemini/skills/opsx-questions/questions.sh 2>/dev/null | head -n1)
REF=$(dirname "$QS")/reference.md
FK=$(ls ~/.claude/skills/fork/fork.sh ~/.cursor/skills/fork/fork.sh ~/.agents/skills/fork/fork.sh \
  ~/.codex/skills/fork/fork.sh ~/.config/opencode/skills/fork/fork.sh ~/.gemini/skills/fork/fork.sh 2>/dev/null | head -n1)
TK=$(ls ~/.claude/skills/opsx-task/opsx-task.sh ~/.cursor/skills/opsx-task/opsx-task.sh \
  ~/.agents/skills/opsx-task/opsx-task.sh ~/.codex/skills/opsx-task/opsx-task.sh \
  ~/.config/opencode/skills/opsx-task/opsx-task.sh ~/.gemini/skills/opsx-task/opsx-task.sh 2>/dev/null | head -n1)
```

**Read `reference.md` now.** It defines the brief fields, the untrusted-input rules (section 3), the verdict and evidence format, validation (section 5) and recording. This file adds the plan around it. Run `"$PL" --help` for every `plan.sh` command.

Untrusted text (ticket text, free text, conversation turns, subagent output, user answers) never goes inside a shell argument, an `echo`/`printf` or a heredoc: write it to a scratch file with your file-write tool and pass the file on stdin (`"$PL" answer <plan> <id> < <file>`, `"$QS" input save < <file>`). Values you pass as arguments (ids, a reason, a cited path, line or excerpt) are single-quoted with every `'` written as `'\''`.

## Steps

### 1. Framing

Resolve the input as in question-research (reference section 1), one of five forms:

1. **An OpenSpec change name** (`openspec/changes/<name>/`): `"$QS" extract '<name>' --mode answer` and `--mode challenge` give its open questions and decisions.
2. **A ticket key or tracker URL**: detected with `"$TK" key '<input>'`, read through the issue-tracker MCP under the project's tracker scoping rules. Without a tracker MCP, say so and ask for the text.
3. **A file**: read it.
4. **Free text**: use it as given.
5. **Nothing**: the task of the current conversation (in an `/opsx-task` session, its brief `.opsx/tasks/<name>.md` and the exploration so far).

Turn it into:

- a **goal**, one sentence;
- a **scope**: what is in, and what is out;
- **criteria**: the goal as `G1` and every acceptance criterion as `C1`, `C2`, ... Criteria come from the ticket's acceptance criteria and Definition of Done, the `/opsx-task` brief's `## Acceptance criteria`, or the conversation. When the input has none, derive them from the goal and scope and tag each `[derived criterion]`; the user confirms them with the list in step 3;
- **open questions** (`[open]`), **decisions** already taken (`[decision]`) and **spike candidates** (`[spike]`: a question only running code can settle), each with its source.

**Name the plan.** In a plan window (`--name <plan>` given), use that name as is; when `plan.sh new` prints another name, tell the user. In an `/opsx-task` session pass the task's source to `"$TK" find --source '<source>'`: the plan name equals the task name (for example `MED-43`). Otherwise propose 2-4 kebab-case words, checked with `"$TK" name '<name>' --source '<source>'`. Then create the plan:

```bash
"$PL" new '<name>' --source '<source>' --budget <N> --rounds <N> --max-spikes <N>
```

It prints the name to use (a name another source owns gets `-2`, `-3`). The same name and source again is refused: use `--continue`. Store each criterion, the text on stdin from a scratch file:

```bash
"$PL" criterion add '<plan>' G1 '<source>' < <file>
"$PL" criterion add '<plan>' C1 'ticket:MED-43' < <file>
```

### 2. Coverage check

Run the coverage loop of reference section 1 once, in mode **`plan`** (kinds `open` and `decision`), with at most 3 rounds. Make the input citable first (`"$QS" input save < <file>` for a ticket, free text or the conversation). A gap enters the list only with evidence that passes `"$QS" cite -- '<path>' '<line>' '<excerpt>'`; its source is `coverage:<round>`. Then charge what it cost, once:

```bash
"$PL" charge '<plan>' <coverage subagent runs, retries included>
```

The runs you create later get `--coverage-rounds-run 0 --coverage-subagents 0 --coverage-dropped 0`, so nothing is counted twice. On Codex CLI and Gemini CLI you do the coverage pass yourself (charge 0).

### 3. Checkpoint 1

Show the goal, the scope (in and out), the criteria (with `[derived criterion]` where you derived them), and the numbered items with their tag (`[open]`, `[decision]`, `[spike]`) and source. Show the worst-case cost:

```bash
"$PL" estimate settle --questions <open questions> --rounds 3     # 3*N*R
"$PL" estimate challenge --questions <decisions>                  # 2*N
"$PL" estimate challenge --questions <criteria>                   # the conformance check
```

plus one per spike, against `"$PL" budget '<plan>'`. The user confirms, edits, removes or adds items and criteria. **No research subagent and no spike starts before the user confirms the list and the estimate.**

Then write the plan's prose and publish the plan page (see "Plan page"): `"$PL" note '<plan>' summary`, `scope-in` and `scope-out` (text on stdin from a scratch file), then `"$PL" page '<plan>'`, and show the URL it prints.

### 4. Research

Research the confirmed list through the question engine. Do not invoke `/opsx-settle` or `/opsx-challenge` (their coverage check and confirmation would run again); call `questions.sh` directly and follow `reference.md` for briefs, the untrusted-input rules, validation and recording:

- **Open questions**: settle runs, `"$QS" run new settle --questions-file <tsv> --rounds <R> --coverage-rounds-run 0 --coverage-subagents 0 --coverage-dropped 0`, then the answer and challenge rounds of `/opsx-settle`.
- **Decisions**: challenge runs, `"$QS" run new challenge --questions-file <tsv> --coverage-rounds-run 0 --coverage-subagents 0 --coverage-dropped 0`, then the challenge briefs of `/opsx-challenge`.
- **Spike candidates**: the spike lifecycle below.

Batches hold at most 6 items (`questions.sh run new` refuses more). For each batch:

1. Estimate it (`"$PL" estimate ...`) and check `"$PL" fits '<plan>' <estimate>` **before** creating the run. When it does not fit, first try a smaller batch, then settle with fewer rounds (`--rounds` down to 1), and only then record each item that is left with `"$PL" uncovered '<plan>' '<item>' 'budget: needs <n>, left <l>'`. Never start a run or a spike that `fits` rejects.
2. Create the run, then link it right away: `"$PL" link '<plan>' <run-id>`. `plan.sh budget` counts the subagents from every linked run's `questions.sh status`, so a run you forget to link escapes the budget.
3. Run the rounds, validate and record as `reference.md` says.

**Subagents per CLI.** Claude Code, Cursor CLI and OpenCode: every research brief goes to an `ops-researcher` subagent. Codex CLI and Gemini CLI: say once that this CLI has no reliable subagents and the read-only guarantee does not hold, then research each brief yourself, one at a time.

#### Spikes

A spike settles a question only running code can answer. Before each spike, check `"$PL" fits '<plan>' 1` and show its plan:

- the question and the hypothesis;
- the files it will write;
- the command (run through `plan.sh spike exec`);
- the pass and fail criterion;
- network: no (default) or yes;
- the time limit: default 120 s, at most 600 s;
- the isolation this host enforces: the lines `"$PL" spike probe [--network]` prints (`--network` when the plan asks for network). With `isolation: partial (...)` say plainly which layer is missing and what the command could then do outside its worktree.

Then offer `run | edit | skip` (buttons where the CLI has a question tool). **No spike runs without `run`.** `edit` changes the plan and asks again. `skip` leaves the question `needs-human` with the reason `spike skipped`, and it comes back to the user in step 7.

On `run`:

1. `"$PL" spike new '<plan>' '<id>' [--network] [--timeout S]` creates a detached worktree of `HEAD` outside the repository and prints its path. It refuses past `--max-spikes`.
2. **Claude Code, Cursor CLI, OpenCode**: start one `ops-spike` subagent with a brief: the approved spike plan, the worktree path, and the exact exec line `<plan.sh> spike exec <plan> <id> -- <command...>`. On Claude Code the `plan.sh` in that line is the absolute path of `~/.claude/skills/opsx-plan/plan.sh` (the guard allows only the plan.sh next to it). On Cursor CLI no hook guards the subagent: only the approval and its instructions do. **Codex CLI, Gemini CLI**: say once that the spike guard does not apply here, then run the spike yourself: write the planned files in the worktree and run the command only through `"$PL" spike exec '<plan>' '<id>' -- <command...>`.
3. Validate the result: `VERDICT: confirmed|refuted|inconclusive`, its files and exit codes, against the exec log `.opsx/plans/<plan>/spikes/<id>/exec.log`. Each exec there records what was enforced (network, filesystem, sockets, processes, `isolation: full|partial`); with `partial` the spike could have acted outside its worktree, so tell the user. If a spike `.git` file was changed, `spike done` refuses: use `spike abort` and treat the spike as suspect.
4. `"$PL" spike done '<plan>' '<id>' --verdict <verdict>` copies the files, the exec log and a `result.md` to `.opsx/plans/<plan>/spikes/<id>/` and removes the worktree. Its `## Repository changes` section lists any branch, tag or other ref created, changed or deleted during the spike and any commit in the worktree (also warned about on stderr); it does not undo them. Where Landlock works git is read-only inside an exec, so `git branch`, `git checkout`, `git add` or `git stash` there fails. Show any such change to the user and treat the spike's verdict with suspicion. `"$PL" spike abort '<plan>' '<id>'` removes it without copying. A spike never commits or pushes.

The copied files are ordinary `file:` evidence: cite them with `"$QS" cite --`, and a settle run's challengers can attack the answer a spike gave like any other.

### 5. Derived rounds

After a research round, the validated answers may raise follow-up questions or decisions. A follow-up enters the list only with an evidence item that passes `"$QS" cite -- '<path>' '<line>' '<excerpt>'` (or the ticket comparison), the same rule as a coverage gap, and it carries the source `derived:<round>`. A follow-up that is a spike candidate goes through spike approval; other follow-ups do not stop for the user: they are researched within budget and listed in the final report.

Stop deriving when any of these holds:

1. a round adds no surviving item;
2. `--rounds` derived rounds have run;
3. the next run does not fit the budget (`plan.sh fits` fails): record its items with `plan.sh uncovered`.

### 6. Conformance check

Check the conclusion against the task before it can be ready:

1. **Cover.** For each criterion, record which items satisfy it: `"$PL" cover '<plan>' <crit> '<item>' covered|partial`.
2. **Scope.** For each item, record whether its conclusion stays in scope: `"$PL" scope '<plan>' '<item>' in|out '<reason>'`. An `out` item goes to `## Found out of scope` and does not feed the proposal.
3. **Independent check.** You filled the matrix, so you would be grading your own work. Create one challenge run with one item per criterion (kind `decision`, text "the plan satisfies <criterion> through <items>"; more than 6 criteria: batches of 6, each linked), check `fits` first, and link it. For each criterion start one **fresh** `ops-researcher` in the `challenge A (internal)` stance, with the plan file path, the criterion and the task input (its saved path), and **without your rationale**. Validate each result as `reference.md` section 5 says, and record each validated `weakened` or `invalidated` with `"$PL" attack '<plan>' <crit> weakened|invalidated`. An attack applies to the cover records made before it: `weakened` caps them at `partial`, `invalidated` discards them. A `cover` recorded after the attack (new research, for example after `research more` and `--continue`) counts in full and can restore the criterion.
4. `"$PL" conformance '<plan>'` prints the matrix: `<crit> covered|partial|missing items=<ids|-> <text>`, with ` [out of scope: <reason>]` after a criterion the user put out of scope.

When the budget runs out before this step, record it with `"$PL" uncovered '<plan>' conformance 'budget: ...'`; `--continue` runs it.

### 7. Checkpoint 2

Ask the user, with buttons where the CLI has a question tool, about the residue:

- every `needs-human` or `contested` item (show both sides of a contested one);
- every skipped spike;
- every `partial` or `missing` `C` criterion, with `accept`, `research more` or `out of scope`;
- the goal `G1` when an `invalidated` attack stands on it, with `accept` or `research more` only (the goal cannot be out of scope).

Save each answer as a citable file: write it to a scratch file, then `"$PL" answer '<plan>' '<item>' < <file>`; for `accept`, `"$PL" accept '<plan>' <crit> < <file>` with the user's reason. `research more` records the item with `plan.sh uncovered` for `--continue`; the criterion comes back once a later `cover` records it as covered. `out of scope` marks it with `"$PL" scope '<plan>' <crit> out '<the user's reason>'`, which resolves the criterion at the ready gate like `accept`. User answers are not challenged.

Then regenerate the plan page: `"$PL" page '<plan>'`, and show its URL.

### 8. Plan file and ready gate

Fill `.opsx/plans/<name>.md` (the skeleton `plan.sh new` wrote; keep its headings and their order):

- **Header**: the source, the linked runs (from `"$PL" status '<plan>'`) and the `"$PL" budget '<plan>'` line.
- `## Goal and scope`: the goal, the scope in and out, and the criteria.
- `## Decisions` and `## Answers`: each item with its validated state (from `questions.sh status`) and the evidence kept.
- `## Spikes`: each spike with its hypothesis, command, exit code, verdict and the copied files (`spikes/<id>/`).
- `## Conformance`: the `plan.sh conformance` matrix, with any accepted or out-of-scope criteria and their reasons.
- `## Found out of scope`, `## User answers` (with the answer file paths), `## Not covered` (each item with its reason) and `## Risks and notes for the proposal`.

Then run `"$PL" ready '<plan>'`. It passes when `G1` exists and has no standing `invalidated` attack (or is accepted), and every `C` criterion is `covered`, accepted or out of scope. Only when it exits 0, print:

```
/opsx:propose <name> -- plan in .opsx/plans/<name>.md
```

When it exits 1, print the blocking criteria it listed and the command to resume, `/opsx-plan <name> --continue`, instead of the propose command.

Finally render the plan page once more, from the final state: `"$PL" page '<plan>'`.

### 9. Report

End with:

- the plan path and the `plan.sh budget` line;
- the spikes run (verdict, network and `isolation:` state from the exec log; say so plainly when it is `partial`) and the spikes skipped;
- the conformance matrix and the `plan.sh ready` result;
- every not-covered item with its reason, and the `/opsx-plan <name> --continue [--budget N]` command;
- the follow-ups the derived rounds added;
- the plan page: the URL `plan.sh page` printed last (or its file path with the `# local only` note);
- the propose command, when ready.

## Continue a plan

`/opsx-plan <name> --continue [--budget N]`: run `"$PL" continue '<name>' --budget <N>` (default 40). It adds `N` to the budget and prints the not-covered items (`<item>\t<reason>`), clearing them from the list (a copy stays in `.opsx/plans/<name>/uncovered.last`, so a session that dies mid-continue can pick them up from there). Research only those items, from step 4 on, then the conformance check, checkpoint 2, the plan file and the plan page again. Without `--here`, `--continue` first goes to the plan's window (see "Runs in its own window"): a live window is selected and you print the command to type there; a window that is gone is opened again with a brief that names `--continue`. A `contested` item is re-researched only when the user names it.

## Plan page

`"$PL" page '<plan>'` renders one self-contained HTML page from the plan's files and publishes it; you never write HTML. Run it after checkpoint 1, after checkpoint 2, at the end and after `--continue`. Every render rebuilds the plan's folder from nothing, so the page never goes stale and no old file survives.

- **Sections**, always in this order: goal and scope, acceptance criteria (`covered`, `partial`, `missing`, `accepted`, `out-of-scope`), open questions (state, answer, cited evidence), decisions (verdict, evidence), spikes (verdict, isolation, a link to the result), found out of scope, asked of the user (with the user's answers), not covered, budget.
- **Prose comes from notes**, written to a scratch file and passed on stdin: `"$PL" note '<plan>' <key> < <file>`. Keys: `summary`, `scope-in`, `scope-out`, `risks`, a criterion id (`G1`, `C<n>`), `<run>:<qid>` (the validated answer to a question, or the case for a decision) and `spike:<id>`. Write the answer note for each item once it is validated. A small Markdown subset is rendered: paragraphs, `-` lists, `` `code` ``, `**bold**`.
- **Design**: `/explain`'s, from one source: the page takes the fonts, the `<style>` and the reload script of the `<!-- explain-page-template -->` block of `/explain`'s `SKILL.md`, which `install.sh` copies into this skill's folder as `page-template.md` (with `--skip-explain` too), so the page always has explain's design.
  - The hero holds the plan name and the goal, followed by key cards for the status, criteria met, open residue, budget and spikes.
  - Pill tables show the criteria and the decision verdicts; callouts show the residue, what blocks the proposal and partial isolation.
  - The CSP is explain's, without Mermaid.
- **Evidence** is recorded per question or decision only when it cites: `"$PL" evidence '<plan>' '<run>:<qid>' '<path>' '<line>' '<excerpt>'` runs `questions.sh cite` and refuses evidence that does not match.
- **Never put secrets in a note**: no keys, tokens, passwords, cookies, connection strings or environment values, not even partly. Name the setting instead. The page may be shared beyond the user. Exec output is never published.
- **Where it goes**: `${XDG_STATE_HOME:-~/.local/state}/tmux-opsx/plans/<project>/<plan>/`, a folder made only for publishing, exposed once through `/expose` as `plans`: `https://plans--<project>.<domain>/<plan>/`, with the index of plans at `/`. `page` prints that URL as its last line. Without a configured `/expose` it prints `# local only` and the page's file path: show that path.
- **When something fails**: a linked run that cannot be read (its `questions.sh status` fails, or its files are missing or symlinked) does not stop the page. The page marks that run `run unreadable` and leaves it out of the budget, and `page` prints `# run unreadable: <run>`. Tell the user which run it is and go on; `"$PL" budget` and `"$PL" status` still fail on it until it is fixed or the user drops it. A `# note: this replaces the page of plan …` line means a plan of the same name from another checkout had that page. When `page` itself exits non-zero, the page was not updated: show its message, say the plan file is still the record, and go on without retrying it in a loop. A plan that holds a symlink is refused by every command: tell the user to remove the link.

## Write only on command

Until the user commands otherwise, write nothing outside `.opsx/plans/`, `.opsx/questions/`, the spike worktrees, the plan pages folder and the plan window's `/fork` state (the one exception: `plan.sh new` adds `.opsx/plans/` and `questions.sh` adds `.opsx/questions/` to the repository `.gitignore`, once each). Do not edit specs, design.md, proposal.md, tickets or memory, and do not create an OpenSpec change: never run `openspec new change` or `/opsx:propose` yourself. The user runs the propose command you print.
