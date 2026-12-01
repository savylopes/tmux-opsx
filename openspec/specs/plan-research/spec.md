# plan-research Specification

## Purpose

TBD - created by archiving change add-opsx-plan. Update Purpose after archive.

## Requirements

### Requirement: Plan skill entry point
The repo SHALL ship `skills/opsx-plan/SKILL.md` with the trigger `/opsx-plan [input] [--budget N] [--rounds N] [--max-spikes N] [--continue] [--here]`. `--budget` SHALL default to 40, `--rounds` to 2 and `--max-spikes` to 3. The SKILL.md SHALL locate `plan.sh`, `questions.sh`, `opsx-task.sh` and `fork.sh` in the installed skill folders of all five CLIs.

#### Scenario: Usage and defaults documented
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** its frontmatter has `name: opsx-plan` and `trigger: /opsx-plan`, and its usage names `--budget` (default 40), `--rounds` (default 2), `--max-spikes` (default 3), `--continue` and `--here`

### Requirement: Plan runs in its own window
By default the skill SHALL run the plan in its own tmux window. It SHALL open the window with `plan.sh window <plan> --open`, which goes through `fork.sh open --window --write`. On Claude Code and OpenCode the window's agent SHALL start as a native fork of the calling conversation; on the other CLIs it SHALL start from a summary brief. The brief SHALL tell that agent to run the plan now with `--here --name <plan>`. Subagents SHALL see the conversation only through briefs.

#### Scenario: Window documented
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** it says the plan runs in its own window by default, opens it with `plan.sh window <plan> --open` through `fork.sh open --window --write`, and the brief names `--here`

### Requirement: Plan window tagged and named
`plan.sh window <plan> --open` SHALL read the brief on stdin and open the window through `fork.sh open --window --write`. It SHALL name the window `plan-<plan>` and tag it `@opsx_plan=<plan>` and `@opsx_plan_repo=<checkout>`, and SHALL NOT set `@opsx_change`. It SHALL print `window <id> plan <plan> opened`.

#### Scenario: Window opened by default
- **WHEN** `plan.sh window p --open` runs with a brief in a pane of a tmux server, with no plan window for `p`
- **THEN** a new window `plan-p` exists, tagged `@opsx_plan=p` and with the checkout as `@opsx_plan_repo`, and the output has `window <id> plan p opened`

### Requirement: Plan window reused
`plan.sh window <plan>` SHALL look up a live window by its two tags, never by its name. When it finds one, it SHALL select that window and print `window <id> plan <plan> reused`, and SHALL open no other window, with or without `--open`. Inside that window it SHALL print `window <id> plan <plan> here`. With no such window and no `--open` it SHALL exit 1.

#### Scenario: Existing window reused
- **WHEN** `plan.sh window p --open` runs again while window `plan-p` is live
- **THEN** it prints `window <id> plan p reused` with the same window id, and the server has no second `plan-p` window

### Requirement: Plan window on a second call
A second `/opsx-plan` for the same plan, and `--continue`, SHALL return to the live window. `--continue` SHALL open a new window when the old one is gone. The skill SHALL never type into a pane: with `--continue` and a live window it SHALL print the command to type there.

#### Scenario: Second call documented
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** it says a second `/opsx-plan` and `--continue` select the live window, `--continue` opens one when it is gone, and nothing is typed into a pane

### Requirement: Plan runs here on request
With `--here` the skill SHALL run the plan in the current conversation. It SHALL call neither `plan.sh window` nor `fork.sh` on that path. No `plan.sh` command other than `window` SHALL run tmux, so the plan works outside tmux.

#### Scenario: Here works without tmux
- **WHEN** `plan.sh new`, `criterion add`, `note` and `page` run with `TMUX` unset and a `PATH` on which `tmux` only logs its calls
- **THEN** each command exits 0, and the log of `tmux` calls is empty

### Requirement: No tmux without here refused
Outside tmux (no `$TMUX`, or no `tmux` binary), `plan.sh window` SHALL exit 3 with a message that names `--here`, and SHALL open nothing. The skill SHALL then stop and tell the user to pass `--here`. It SHALL NOT fall back to `--here` on its own.

#### Scenario: No tmux and no here refused
- **WHEN** `plan.sh window p --open` runs with `TMUX` unset and no `tmux` on `PATH`
- **THEN** it exits 3 and its message names `--here`

### Requirement: Plan name preview
`plan.sh name <name> --source <source>` SHALL print, without writing anything, the name `plan.sh new` would give, followed by `new`. When a plan with that source already holds the name, it SHALL print the name followed by `exists`. The skill SHALL fix the plan name this way before it opens the window. When the plan exists, its window is gone and `--continue` was not given, the skill SHALL stop and name `--continue`.

#### Scenario: Name previewed
- **WHEN** plan `med-43` exists for source `ticket:MED-43`, and `plan.sh name med-43` runs with `--source ticket:MED-43` and then with `--source text:other`
- **THEN** it prints `med-43 exists`, then `med-43-2 new`, and creates nothing

### Requirement: Plan pipeline order
The skill SHALL run these steps in order: framing, coverage check, checkpoint 1, research, derived rounds, conformance check, checkpoint 2, and finally the plan file with the ready gate.

#### Scenario: Steps in order
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** its steps name framing, coverage, checkpoint 1, research, derived rounds, the conformance check, checkpoint 2 and the plan file, in that order

### Requirement: Plan input and framing
The input SHALL be resolved as in question-research: a change name, a ticket key or URL, a file, free text, or the conversation. Framing SHALL turn it into a goal, a scope (in and out), open questions, decisions and spike candidates.

#### Scenario: Framing documented
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** its framing step lists the five input forms and produces a goal, an in and out scope, open questions, decisions and spike candidates

### Requirement: Plan coverage mode
`skills/opsx-questions/reference.md` SHALL list a `plan` coverage mode whose kinds are `open` and `decision`. `/opsx-plan` SHALL use that mode for its coverage check before checkpoint 1.

#### Scenario: Plan row in the reference
- **WHEN** the coverage mode table in `skills/opsx-questions/reference.md` is read
- **THEN** it has a `plan` row whose kinds are `open` and `decision`

### Requirement: Checkpoint 1 confirms list and cost
Before any research subagent or spike starts, the skill SHALL show the goal, the scope, the criteria, the numbered items with their tag (`[open]`, `[decision]`, `[spike]`) and source, and the worst-case estimate from `plan.sh estimate`. It SHALL then wait until the user confirms, edits, removes or adds items.

#### Scenario: Nothing runs before confirmation
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** it says no research subagent and no spike starts before the user confirms the list and the estimate

### Requirement: Research reuses the question engine
The plan SHALL research open questions through `questions.sh run new settle` runs and decisions through `questions.sh run new challenge` runs. It SHALL follow `reference.md` for briefs, the untrusted-input rules, validation and recording. It SHALL NOT repeat the coverage check or the confirmation of `/opsx-settle` and `/opsx-challenge`.

#### Scenario: Engine reuse documented
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** it creates settle runs for open questions and challenge runs for decisions, and points to `reference.md` for briefs and validation

### Requirement: Runs are linked to the plan
Every `questions.sh` run the plan creates SHALL be linked to it with `plan.sh link <plan> <run-id>` right after it is created. `link` SHALL refuse a run id that does not exist under `.opsx/questions/`.

#### Scenario: Runs are linked
- **WHEN** `plan.sh link <plan> <run-id>` is run for a run that exists under `.opsx/questions/`
- **THEN** it exits 0, and `plan.sh status <plan>` lists that run id

#### Scenario: Unknown run refused
- **WHEN** `plan.sh link <plan> no-such-run` is run
- **THEN** it exits non-zero and the plan's run list is unchanged

### Requirement: Plan names and state
`plan.sh new <name> --source <source> [--budget N] [--rounds N] [--max-spikes N]` SHALL create `.opsx/plans/<name>/` (state) and `.opsx/plans/<name>.md` (the plan file skeleton). It SHALL add `.opsx/plans/` to the repository `.gitignore` once, and print the name. Names SHALL match `[A-Za-z0-9-]{1,30}`.

#### Scenario: New plan
- **WHEN** `plan.sh new med-43 --source ticket:MED-43 --budget 40 --rounds 2 --max-spikes 3` runs in a scratch git repo
- **THEN** it prints `med-43`, `.opsx/plans/med-43.md` exists, and `.gitignore` contains `.opsx/plans/` exactly once after a second plan is created

#### Scenario: Unsafe name refused
- **WHEN** `plan.sh new '../x' --source text:x` runs
- **THEN** it exits 2 and creates nothing

### Requirement: Plan name collisions
A name that already belongs to another source SHALL get `-2`, `-3`, and so on. `plan.sh new` with the same name and the same source SHALL refuse to overwrite and point to `--continue`.

#### Scenario: Other source gets a suffix
- **WHEN** `plan.sh new med-43 --source text:other` runs after a plan `med-43` with source `ticket:MED-43` exists
- **THEN** it prints `med-43-2`

#### Scenario: Same source again
- **WHEN** `plan.sh new med-43 --source ticket:MED-43` runs a second time
- **THEN** it exits non-zero with a message naming `--continue`, and the existing plan is unchanged

### Requirement: Budget accounting
`plan.sh budget <plan>` SHALL print `budget=<b> used=<u> left=<l>`. `used` SHALL be the sum of:
- the `subagents=` of the question lines and of the `coverage` line of every linked run's `questions.sh status`;
- the amounts recorded with `plan.sh charge <plan> <n>`;
- the number of spikes created with `plan.sh spike new`, since each starts a subagent, also when it is aborted before any exec.

#### Scenario: Used sums linked runs and spikes
- **WHEN** a plan has one linked run whose status lines sum to `subagents=5` with coverage `subagents=2`, one `plan.sh charge <plan> 3`, and one finished spike
- **THEN** `plan.sh budget <plan>` prints `used=11`

### Requirement: Worst-case estimate
`plan.sh estimate settle|challenge --questions N [--rounds R]` SHALL print the worst-case number of subagents: `3*N*R` for settle and `2*N` for challenge.

#### Scenario: Estimate
- **WHEN** `plan.sh estimate settle --questions 4 --rounds 2` runs
- **THEN** it prints `24`

### Requirement: Budget fit check
`plan.sh fits <plan> <n>` SHALL exit 0 when `<n>` is at most `left`, and 1 otherwise. The skill SHALL NOT start a run or a spike that `fits` rejects. It SHALL instead record the items with `plan.sh uncovered <plan> <item-id> <reason>`.

#### Scenario: Run over budget is refused
- **WHEN** `plan.sh fits <plan> 30` runs on a plan with `left=12`
- **THEN** it exits 1

#### Scenario: Not covered listed
- **WHEN** `plan.sh uncovered p Q5 'budget: needs 18, left 7'` runs
- **THEN** `plan.sh status p` lists `Q5` as not covered with that reason

### Requirement: Derived follow-ups
After a research round, the skill MAY add follow-up questions or decisions that the validated answers raise. A follow-up SHALL enter the list only with an evidence item that passes `questions.sh cite --`, and SHALL carry the source `derived:<round>`. Spike candidates among the follow-ups SHALL go through spike approval. Other follow-ups SHALL be listed in the final report.

#### Scenario: Follow-up rule documented
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** it defines the `derived:<round>` source and the `cite --` check for follow-ups

### Requirement: Derived rounds stop
The skill SHALL stop deriving when a round adds no surviving item, after `--rounds` derived rounds, or when the next run does not fit the budget.

#### Scenario: Stop conditions documented
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** it names the three stop conditions of the derived rounds

### Requirement: Task criteria recorded at framing
During framing the skill SHALL record the goal as `G1` and every acceptance criterion as `C1`, `C2`, ... with `plan.sh criterion add <plan> <crit-id> <source>`, the text on stdin. `plan.sh criterion add` SHALL refuse any other id with exit 2.

#### Scenario: Criteria stored
- **WHEN** `printf 'Rate limit is per API key' | plan.sh criterion add p C1 ticket:MED-43` runs
- **THEN** `plan.sh conformance p` lists `C1` with state `missing` and that text

#### Scenario: Bad criterion id
- **WHEN** `printf x | plan.sh criterion add p X1 text` runs
- **THEN** it exits 2 and stores nothing

### Requirement: Criteria sources
Criteria SHALL come from the ticket's acceptance criteria and Definition of Done, the `/opsx-task` brief's `## Acceptance criteria`, or the conversation. When the input has none, the skill SHALL derive criteria from the goal and scope, tag them `[derived criterion]`, and have the user confirm them at checkpoint 1.

#### Scenario: Derived criteria documented
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** it names the criteria sources and the `[derived criterion]` tag confirmed at checkpoint 1

### Requirement: Conformance matrix
For each criterion the skill SHALL record which plan items satisfy it, with `plan.sh cover <plan> <crit-id> <item-id> covered|partial`. `plan.sh conformance <plan>` SHALL print one line per criterion: `<crit-id> covered|partial|missing items=<ids|-> <text>`. The state SHALL be:
- `covered` when a `covered` item is recorded and no later attack succeeded on it;
- `partial` when only `partial` items count, or a later `weakened` attack caps a `covered` item;
- `missing` otherwise.

#### Scenario: Matrix from cover records
- **WHEN** a plan has criteria `C1` and `C2`, and `plan.sh cover p C1 Q2 covered` and `plan.sh cover p C2 Q4 partial` run
- **THEN** `plan.sh conformance p` prints `C1 covered items=Q2` and `C2 partial items=Q4`

### Requirement: Conformance attacks downgrade criteria
`plan.sh attack <plan> <crit-id> weakened|invalidated` SHALL record a successful attack on a criterion. `weakened` SHALL make it at most `partial`, and `invalidated` SHALL make it `missing`.

#### Scenario: Invalidated criterion
- **WHEN** `C1` has a `covered` item and `plan.sh attack p C1 invalidated` runs
- **THEN** `plan.sh conformance p` prints `C1 missing`

### Requirement: Attacks apply to earlier cover records
An attack SHALL apply only to the cover records made before it. A cover record made after the attack, for example from `research more` and `--continue`, SHALL count in full, so new research can restore the criterion.

#### Scenario: Covered after an attack
- **WHEN** `C1` has a `covered` item `Q1`, `plan.sh attack p C1 invalidated` runs, and then `plan.sh cover p C1 Q9 covered` runs
- **THEN** `plan.sh conformance p` prints `C1 covered items=Q1,Q9`

### Requirement: Independent conformance check
After research, one fresh `ops-researcher` per criterion, in the `challenge A (internal)` stance, SHALL try to invalidate the claim "the plan satisfies <criterion> through <items>". The brief SHALL hold the plan file path, the criterion and the task input, and SHALL NOT hold the parent's rationale. The checks SHALL run as one linked challenge run. Each validated `weakened` or `invalidated` SHALL be recorded with `plan.sh attack`.

#### Scenario: Conformance documented
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** it describes one challenge-A check per criterion without the parent's rationale, and that a successful attack is recorded with `plan.sh attack`

### Requirement: Scope check
For each item the skill SHALL record whether its conclusion stays in scope, with `plan.sh scope <plan> <item-id> in|out <reason>`. An item marked `out` SHALL be listed in the plan's `## Found out of scope` section and SHALL NOT feed the proposal.

#### Scenario: Out-of-scope item set aside
- **WHEN** `plan.sh scope p Q6 out 'billing is out of scope in MED-43'` runs
- **THEN** `plan.sh status p` lists `Q6` under found out of scope with that reason

### Requirement: Ready gate
`plan.sh ready <plan>` SHALL exit 0 only when `G1` exists and every `C` criterion is `covered`, accepted with `plan.sh accept <plan> <crit-id>`, or out of scope. `accept` takes the user's reason on stdin and saves it as a citable answer file. Otherwise `ready` SHALL exit 1 and print each blocking criterion.

#### Scenario: Missing criterion blocks
- **WHEN** a plan has `G1`, `C1` covered and `C2` missing
- **THEN** `plan.sh ready p` exits 1 and prints `C2`

#### Scenario: Accepted criterion passes
- **WHEN** the user's reason is piped to `plan.sh accept p C2` on that plan
- **THEN** `plan.sh ready p` exits 0

### Requirement: Out-of-scope criterion resolved
`plan.sh scope <plan> <crit-id> out <reason>` on a `C` criterion SHALL resolve it at the ready gate, like `accept`, and `plan.sh conformance` SHALL append ` [out of scope: <reason>]` to its line. The last scope record for the criterion SHALL win. `G1` SHALL NOT be scoped out.

#### Scenario: Out-of-scope criterion passes
- **WHEN** a plan has `G1`, `C1` covered and `C2` missing, and `plan.sh scope p C2 out 'user said out of scope'` runs
- **THEN** `plan.sh ready p` exits 0, and `plan.sh conformance p` prints `C2 missing items=- <text> [out of scope: user said out of scope]`

### Requirement: Goal must not be invalidated
`G1` need not be covered, but an `invalidated` attack on it with no `covered` record after it SHALL block `plan.sh ready` until the user accepts `G1` or new research covers it.

#### Scenario: Invalidated goal blocks
- **WHEN** a plan has `G1` and every `C` criterion covered, and `plan.sh attack p G1 invalidated` runs
- **THEN** `plan.sh ready p` exits 1 and prints `G1`

### Requirement: Propose command only when ready
The skill SHALL print `/opsx:propose <name> -- plan in .opsx/plans/<name>.md` only after `plan.sh ready` passes. When it fails, the skill SHALL print the blocking criteria and the `--continue` command instead.

#### Scenario: Gate documented
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** it prints the propose command only after `plan.sh ready` exits 0, and otherwise the blocking criteria and `--continue`

### Requirement: Checkpoint 2 resolves the residue
After research and the conformance check, the skill SHALL ask the user, with buttons where the CLI has a question tool, about:
- every `needs-human` or `contested` item;
- every skipped spike;
- every `partial` or `missing` `C` criterion, offering `accept`, `research more` or `out of scope`;
- the goal `G1` while an `invalidated` attack stands on it, offering `accept` or `research more`.

User answers SHALL NOT be challenged.

#### Scenario: Residue documented
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** checkpoint 2 covers `needs-human`, `contested`, skipped spikes and uncovered criteria with `accept`, `research more` and `out of scope`

### Requirement: User answers are citable
`plan.sh answer <plan> <item-id>` SHALL read the answer on stdin (written by the parent to a scratch file first), write `.opsx/plans/<plan>/answers/<item-id>.md`, and print its path. Item ids SHALL match `[A-Za-z0-9-]{1,20}`.

#### Scenario: Answer saved as a file
- **WHEN** `printf 'Use Postgres.' | plan.sh answer med-43 Q3` runs
- **THEN** `.opsx/plans/med-43/answers/Q3.md` contains `Use Postgres.`, and `questions.sh cite -- '.opsx/plans/med-43/answers/Q3.md' 1 'Use Postgres.'` exits 0

#### Scenario: Unsafe item id refused
- **WHEN** `plan.sh answer med-43 '../Q3'` runs
- **THEN** it exits 2 and writes nothing

### Requirement: Spike approval
Before each spike, `/opsx-plan` SHALL check that one more subagent fits the budget, then follow the `## Spike procedure` of `skills/opsx-spike/SKILL.md` with the plan's name and the item id. That procedure shows the spike plan and offers `run`, `edit` and `skip`. No spike SHALL run without `run`. In a plan, `skip` SHALL leave the question `needs-human` with the reason `spike skipped`.

#### Scenario: Approval documented
- **WHEN** `skills/opsx-plan/SKILL.md` and `skills/opsx-spike/SKILL.md` are read
- **THEN** the spike procedure lists the spike plan fields, the `run | edit | skip` choice, and that no spike runs without `run`; the plan skill points to that procedure and keeps the `fits` check and the `needs-human` rule for `skip`

### Requirement: Spike worktree creation
`plan.sh spike new <plan> <spike-id> [--network] [--timeout S]` SHALL create a detached git worktree of `HEAD` under `${XDG_STATE_HOME:-~/.local/state}/tmux-opsx/spikes/<project>-<plan>-<spike-id>/` and print its path. It SHALL refuse when the plan's spike count already equals its `max-spikes`.

#### Scenario: Spike cap
- **WHEN** a plan created with `--max-spikes 1` already has one spike and `plan.sh spike new p S2` runs
- **THEN** it exits non-zero and creates no worktree

### Requirement: Spike results kept, worktree removed
`plan.sh spike done <plan> <spike-id> --verdict confirmed|refuted|inconclusive` SHALL copy every file the spike added or changed, git-ignored files included, and its exec log, to `.opsx/plans/<plan>/spikes/<spike-id>/`, write `result.md` there, and remove the worktree. `plan.sh spike abort` SHALL remove the worktree without copying. A spike SHALL NOT create a branch or a commit.

#### Scenario: Spike round trip
- **WHEN** in a scratch repo `plan.sh spike new p S1` creates a worktree, a file `probe.sh` is written in it, `plan.sh spike exec p S1 -- bash probe.sh` runs, and `plan.sh spike done p S1 --verdict confirmed` runs
- **THEN** `.opsx/plans/p/spikes/S1/probe.sh` and `result.md` exist, `result.md` records the verdict and the exit code, the worktree path is gone from disk and from `git worktree list`, and `git branch` and `git log` are unchanged

### Requirement: Spike repository changes reported
`plan.sh spike done` SHALL compare the repository's refs with those recorded at `spike new`, and the worktree's `HEAD` with the spike's base. It SHALL list every ref created, changed or deleted, and a moved `HEAD`, under `## Repository changes` in `result.md`, and warn on stderr. It SHALL NOT undo them. When `refs.before` cannot be read, `plan.sh spike done` SHALL exit 2 and leave the spike open rather than report no change.

#### Scenario: Ref made during a spike is reported
- **WHEN** spike S1 is open, `git branch evil` runs in the main checkout (as an exec on a host without Landlock, or another session, would), and then `plan.sh spike done p S1 --verdict inconclusive` runs
- **THEN** `result.md` lists `ref created: refs/heads/evil` under `## Repository changes`

#### Scenario: Unreadable refs.before stops spike done
- **WHEN** the spike's `refs.before` is replaced by a directory and `plan.sh spike done p S1 --verdict confirmed` runs
- **THEN** it exits 2 naming `refs.before`, writes no `result.md`, and the spike stays open

### Requirement: Spike exec runs the command
`plan.sh spike exec <plan> <spike-id> -- <command...>` SHALL run the command without a shell, with the spike worktree as its working directory, under the spike's timeout. It SHALL append the command, its exit code and its output (capped at 64 KiB) to the spike's exec log, and exit with the command's exit code, or 124 on timeout.

#### Scenario: Timeout
- **WHEN** a spike with `--timeout 1` runs `plan.sh spike exec p S1 -- sleep 5`
- **THEN** it exits 124 and the exec log records the timeout

### Requirement: Spike network off by default
When the spike was created without `--network`, `plan.sh spike exec` SHALL run the command without network access where the host allows an unprivileged network namespace, and log `network: off`. Otherwise it SHALL run the command and log `network: not enforced`.

#### Scenario: Network state recorded
- **WHEN** a spike without `--network` runs `plan.sh spike exec p S1 -- true`
- **THEN** the exec log records either `network: off` or `network: not enforced`

### Requirement: Spike exec confinement
`plan.sh spike exec` SHALL run the command with a scrubbed environment: `PATH`, a scratch `HOME` and `TMPDIR` outside the worktree and `.opsx/plans/`, `LANG`, `TERM` and `OPSX_SPIKE_EXEC=1`, and nothing else. Where the host allows it, the filesystem SHALL be read-only except the worktree and the scratch directory; nothing of git's (refs, reflogs, objects, config, hooks, the worktree's own git directory) SHALL be writable.

#### Scenario: Exec cannot rewrite its spike meta
- **WHEN** an exec runs a script that edits `spike.meta` to `network=yes`, writes a file in `.git/hooks/` and changes the checkout's `README.md`, on a host with Landlock
- **THEN** `spike.meta`, the hooks and `README.md` are unchanged and the exec log has `filesystem: read-only outside the worktree`

#### Scenario: Exec cannot write git refs or reflogs
- **WHEN** an exec runs a script that runs `git branch evil` and replaces the main checkout's `.git/logs/HEAD` with a symlink to a scratch file, on a host with Landlock, and then `git commit --allow-empty` runs in the main checkout
- **THEN** the exec exits non-zero, `refs/heads/evil` does not exist, `.git/logs/HEAD` is a regular file and the scratch file is unchanged

#### Scenario: Environment scrubbed
- **WHEN** `plan.sh spike exec p S1 -- env` runs with `SSH_AUTH_SOCK`, `TMUX` and a token in the caller's environment
- **THEN** none of them is printed and `HOME` is a scratch directory removed after the exec

### Requirement: Spike exec sockets and processes
Where the host allows it, `plan.sh spike exec` SHALL let the command create sockets of the `AF_INET` and `AF_INET6` families only (every other family, `AF_UNIX` and `AF_VSOCK` included, fails, and `socketpair()` works only for an `AF_UNIX` `SOCK_STREAM` pair), log that as `sockets: inet only`, and SHALL kill every process of the exec when the command ends or the timeout fires.

#### Scenario: No host Unix socket from a spike
- **WHEN** a spike runs `tmux -S <socket of a private tmux server> new-window -d '<command>'`, on a host with seccomp
- **THEN** no window is created, the command does not run, and the exec log has `sockets: inet only`

#### Scenario: No vsock socket from a spike
- **WHEN** a spike runs a command that calls `socket(AF_VSOCK, SOCK_STREAM)`, `socket(AF_NETLINK, SOCK_RAW)` and `socket(AF_INET, SOCK_STREAM)`, on a host with seccomp
- **THEN** the first two fail with `EAFNOSUPPORT`, whether or not vsock is loaded, and the third succeeds

#### Scenario: No process outlives the exec
- **WHEN** a spike with `--timeout 3` runs `setsid -f bash -c 'sleep 2; echo survived > f'`, and then a command that leaves a background child and times out, on a host with unprivileged user and PID namespaces
- **THEN** neither child writes its file and the exec log has `processes: killed when the command ends`

### Requirement: Spike isolation recorded
`plan.sh spike exec` SHALL log, per exec, what was enforced: the network line, `filesystem:`, `sockets:`, `processes:` and `isolation: full`, or `not enforced` for a layer the host lacks and `isolation: partial (...)`. `result.md` SHALL list that state per exec, not the value in `spike.meta`. A layer the sandbox was asked for and cannot apply SHALL stop the exec before the command runs.

#### Scenario: Isolation recorded per exec
- **WHEN** a spike runs `plan.sh spike exec p S1 -- true` and `plan.sh spike done`
- **THEN** `execs.tsv` has the isolation field, and `result.md` shows each exec's network and isolation state

### Requirement: Spike exec devices and output
Where the host has Landlock, an exec SHALL be able to open, of `/dev`, only `null`, `zero`, `full`, `random` and `urandom`, so the user's terminals (`/dev/pts/*`) cannot be opened. It SHALL be able to re-open its own output through `/dev/stdout` and `/dev/stderr`.

#### Scenario: Host terminal out of reach
- **WHEN** the caller opens a pseudo-terminal and a spike exec tries to open its slave `/dev/pts/<n>` for reading, on a host with Landlock
- **THEN** the open fails with `EACCES` and the terminal's modes are unchanged

#### Scenario: Output re-opened
- **WHEN** a spike runs `plan.sh spike exec p S1 -- sh -c 'echo hi > /dev/stdout; echo rc=$?'`
- **THEN** the exec prints `hi` and `rc=0`

### Requirement: Spike filesystem below Landlock ABI 3
Below Landlock ABI 3, which does not check truncation, `plan.sh spike exec` SHALL log `filesystem: partial (landlock ABI <n> lacks truncate)` and `isolation: partial (...)` naming the filesystem, with or without seccomp.

#### Scenario: ABI 2 logged partial
- **WHEN** an exec runs with Landlock ABI 2
- **THEN** the exec log has `filesystem: partial (landlock ABI 2 lacks truncate)` and an `isolation: partial` line that names the filesystem

### Requirement: Spike exec always logged
`plan.sh spike exec` SHALL restore the modes of the spike's state files (`refs.before` included) after the command, and flag that exec in the exec log, `execs.tsv` and `result.md`. It SHALL refuse to run the command when the exec log cannot be written, and SHALL exit 2 when the record of an exec that ran cannot be written.

#### Scenario: Exec chmods its logs
- **WHEN** an exec runs `chmod 444` on its own `exec.log` and `execs.tsv`, another exec runs, and `plan.sh spike done` runs
- **THEN** both execs are in `exec.log`, `execs.tsv` and `result.md`, and the exec log records the restored modes

#### Scenario: Exec chmods its refs.before
- **WHEN** branch `feature` exists, an exec runs `chmod 000` on its spike's `refs.before`, `feature` is deleted in the main checkout, and `plan.sh spike done p S1 --verdict confirmed` runs
- **THEN** `result.md` lists `ref deleted: refs/heads/feature` under `## Repository changes`, and `execs.tsv` and `result.md` flag exec 1 with `warning: modes restored`

### Requirement: Spike exec exact modes restored
Before the command, `plan.sh spike exec` SHALL record the exact modes of the spike's state files, of the directories from the checkout down to the spike, of the checkout's `.git`, of the directories above the checkout and of the spikes root and its parents. After it, it SHALL restore each changed one, flag the exec in the exec log, `execs.tsv` and `result.md`, and write `NOT restored` for a mode it cannot put back.

#### Scenario: Exec chmods a directory above the checkout
- **WHEN** an exec runs `chmod 000` on a directory above the checkout
- **THEN** that directory has its old mode again, the exec is in `exec.log` and `execs.tsv`, and both have `warning: modes restored after the command: <directory>`

#### Scenario: Mode that cannot be restored
- **WHEN** an exec changes the mode of a directory above the checkout and `plan.sh` cannot change it back
- **THEN** `exec.log` and `execs.tsv` have `<directory> (NOT restored: was <mode>)` and stderr says to fix it by hand

#### Scenario: Exact modes restored
- **WHEN** execs run `chmod 0666` on `spike.meta` and `exec.log`, `chmod 0777` on the checkout, `chmod 000` on the checkout's `.git` and `chmod 000` on the parent of the spikes root
- **THEN** each of those has its old mode after its exec, and `execs.tsv` flags each exec with `warning: modes restored`

### Requirement: Spike exec scratch removed
`plan.sh spike exec` SHALL remove the exec's scratch directory before it writes the exec's record, even when the command made parts of it unwritable, SHALL flag the exec in the exec log and `execs.tsv` when it cannot, and SHALL exit with the logged exit code.

#### Scenario: Scratch directory made unwritable
- **WHEN** an exec runs `sh -c 'mkdir $TMPDIR/a && echo leak > $TMPDIR/a/f && chmod 555 $TMPDIR/a'`
- **THEN** the scratch directory is gone, `plan.sh` exits 0, and the exec log has `exit: 0`

### Requirement: Spike isolation shown before approval
`plan.sh spike probe [--network]` SHALL print the network, `filesystem:`, `sockets:`, `processes:` and `isolation:` lines an exec on this host would be logged with. The skill SHALL show them with the spike plan before `run | edit | skip`.

#### Scenario: Probe before approval
- **WHEN** `plan.sh spike probe` runs, with no plan
- **THEN** it exits 0 and prints five lines, the last `isolation: full` or `isolation: partial (...)`

### Requirement: Spike hook fails closed
The `ops-spike` hook command SHALL allow a tool call only when the guard prints `allow` and exits 0, so a guard that is missing, unreadable, emptied or cut short blocks the call with exit 2.

#### Scenario: Emptied guard blocks
- **WHEN** the installed `spike-guard.sh` is emptied and the installed hook command runs on a `Bash` call
- **THEN** it exits 2

### Requirement: Spike meta checked on read
`plan.sh spike exec` SHALL refuse with exit 2, without running the command, when the timeout in `spike.meta` is not 1-600 or the network value is not `yes` or `no`. `spike exec` and `spike done` SHALL refuse when the worktree's `.git` file no longer names the gitdir recorded at `spike new`; `spike abort` SHALL still close such a spike.

#### Scenario: Changed spike meta refused
- **WHEN** `spike.meta` is edited to `timeout=601` and `plan.sh spike exec p S1 -- true` runs
- **THEN** it exits 2 naming the invalid timeout, and the command does not run

### Requirement: Spike done does not trust the worktree
`plan.sh spike done` SHALL run git in the spike worktree confined like an exec where the host allows it, with the gitdir and common dir recorded at `spike new`, and SHALL say in `result.md` whether it ran confined. Called from inside a spike worktree, `plan.sh` SHALL find the checkout from a record in the spikes root, not from the worktree's git files.

#### Scenario: Planted filter does not run
- **WHEN** an exec creates a nested repository with a clean filter that writes a marker file outside the worktree, and `plan.sh spike done` runs
- **THEN** the marker file does not exist and `result.md` has a `done: git status ran` line

### Requirement: Plan commands refused inside a spike exec
`plan.sh` SHALL refuse every command except `--help` when it runs inside a spike exec, so a spike cannot create, approve or close spikes or change the plan.

#### Scenario: Nested spike new refused
- **WHEN** `plan.sh spike exec p S1 -- <plan.sh> spike new p S2 --network` runs
- **THEN** the nested call exits 2, no spike `S2` or its worktree exists, and `S1` is still open

### Requirement: Spike copy caps
`plan.sh spike done` SHALL copy at most 1 MiB per file and at most 2000 files or 20 MiB in total, and SHALL list the files left out under "Not copied" in `result.md`, with one line counting those over the total cap.

#### Scenario: Total cap
- **WHEN** a spike worktree holds more files than the cap and `plan.sh spike done` runs
- **THEN** only the cap is copied and `result.md` says how many more files were not copied

### Requirement: Spike guard on Claude Code
The repo SHALL ship `skills/opsx-plan/spike-guard.sh`, a `PreToolUse` hook for `ops-spike`. It SHALL allow `Read`, `Glob` and `Grep`, and it SHALL allow `Write` and `Edit` only when the resolved `file_path` is inside an existing spike worktree under the spikes state directory whose `.git` gitdir lies in the git common directory of the session's repository. It SHALL deny any other call with a reason, and SHALL deny when the hook input cannot be parsed.

#### Scenario: Write outside the worktree denied
- **WHEN** `spike-guard.sh` receives a `Write` with `file_path` set to the repository's `README.md`
- **THEN** it denies the call with a reason

#### Scenario: Write inside the worktree allowed
- **WHEN** `spike-guard.sh` receives a `Write` with `file_path` inside an existing spike worktree
- **THEN** it allows the call

#### Scenario: Write into another repository's spike worktree denied
- **WHEN** `spike-guard.sh` receives a `Write` whose `cwd` is repository A and whose `file_path` is inside a spike worktree of repository B
- **THEN** it denies the call with a reason

### Requirement: Spike guard Bash rule
`spike-guard.sh` SHALL allow a `Bash` call only for one command that starts with the installed `plan.sh` (by absolute path) followed by `spike exec`, with none of the shell metacharacters `;` `&` `|` `` ` `` `$` `<` `>` `(` `)` `{` `}` `[` `]` `*` `?` `~` `!` and no line break anywhere in the command. The argv after `--` is not otherwise restricted.

#### Scenario: Other Bash denied
- **WHEN** `spike-guard.sh` receives `Bash` with `git push origin main`, or with `<plan.sh> spike exec p S1 -- true; rm -rf ~`
- **THEN** it denies both calls

### Requirement: Spike agent
The repo SHALL ship `agents/opsx-spike.md`, named `ops-spike`, whose Claude Code tools are exactly `Read`, `Glob`, `Grep`, `Write`, `Edit` and `Bash`, and whose frontmatter carries the `spike-guard.sh` hook. Its description SHALL name both `/opsx-spike` and `/opsx-plan`. Its instructions SHALL limit it to the worktree in its brief and to `plan.sh spike exec`, and SHALL forbid commits, pushes, unnamed package installs and unapproved network use.

#### Scenario: Agent definition
- **WHEN** `agents/opsx-spike.md` is read
- **THEN** its name is `ops-spike`, its tools are the six above, its hook names `spike-guard.sh`, its description names `/opsx-spike` and `/opsx-plan`, and its instructions carry those limits

### Requirement: Spike agent result
`ops-spike` SHALL return `VERDICT: confirmed|refuted|inconclusive`, followed by the files it wrote and the exit code of each exec.

#### Scenario: Verdict line documented
- **WHEN** `agents/opsx-spike.md` is read
- **THEN** it defines the `VERDICT: confirmed|refuted|inconclusive` line followed by files and exit codes

### Requirement: Spike agent on Claude Code and Cursor
`install.sh` SHALL install `ops-spike` for Claude Code with the guard path templated to the installed `spike-guard.sh`, and with its model from `agents/models.conf` key `claude.spike` (default `sonnet`). For Cursor CLI it SHALL install the agent without a hook. The README SHALL state that only the approval and the instructions protect a Cursor spike.

#### Scenario: Installed for Claude and Cursor
- **WHEN** `./install.sh` runs in a scratch HOME
- **THEN** `~/.claude/agents/opsx-spike.md` names the absolute path of the installed `spike-guard.sh` and a `model:` from `models.conf`, and `~/.cursor/agents/opsx-spike.md` exists

### Requirement: Spike on OpenCode, Codex and Gemini
`install.sh` SHALL install `ops-spike` for OpenCode with edit set to ask (not allowed, which would cover the project checkout), task denied, and bash allowed only for `plan.sh spike exec*`. On Codex CLI and Gemini CLI the SKILL.md SHALL have the parent run each spike itself through `plan.sh spike exec`, after saying once that the guard does not apply there.

#### Scenario: OpenCode permissions
- **WHEN** `./install.sh` runs in a scratch HOME
- **THEN** the OpenCode `ops-spike.md` denies bash except `plan.sh spike exec*` and sets `edit: ask`

### Requirement: Plan file sections
For a plan of kind `plan` (the default), `plan.sh new` SHALL write a skeleton `.opsx/plans/<name>.md` whose headings come in this order: `## Goal and scope`, `## Decisions`, `## Answers`, `## Spikes`, `## Conformance`, `## Found out of scope`, `## User answers`, `## Not covered`, `## Risks and notes for the proposal`.

#### Scenario: Skeleton sections
- **WHEN** `plan.sh new` creates a plan
- **THEN** `.opsx/plans/<name>.md` contains those nine headings in that order

### Requirement: Plan file content
The skill SHALL fill the plan file:
- a header with the source, the linked runs and the `plan.sh budget` line;
- the goal, scope and criteria;
- each decision and answer with its validated state and kept evidence;
- each spike with its hypothesis, command, exit code, verdict and copied files;
- the `plan.sh conformance` matrix with any accepted criteria and their reasons.

#### Scenario: Content documented
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** its plan-file step names the header, the evidence per item, the spike fields and the conformance matrix

### Requirement: Continue a plan
`/opsx-plan <name> --continue [--budget N]` SHALL reopen the plan, add `N` (default 40) to its budget with `plan.sh continue <plan> --budget N`, and research only the not-covered items. `contested` items SHALL be re-researched only when the user names them. `plan.sh continue` SHALL print the items it hands back, clear them from the not-covered list, and exit non-zero for a plan that does not exist.

#### Scenario: Budget grows
- **WHEN** `plan.sh continue p --budget 20` runs on a plan with `budget=40`
- **THEN** `plan.sh budget p` prints `budget=60`

#### Scenario: Missing plan
- **WHEN** `plan.sh continue nope --budget 20` runs
- **THEN** it exits non-zero

### Requirement: Plan page rendered
`plan.sh page <plan>` SHALL render one self-contained HTML page from the plan's files. It SHALL hold these nine sections in this order, each present even when empty: goal and scope, acceptance criteria, open questions, decisions, spikes, found out of scope, the residue asked of the user, not covered, and the budget used.

#### Scenario: Page sections in order
- **WHEN** `plan.sh page p` runs on a plan that has only a goal
- **THEN** the page holds the nine section headings in that order

### Requirement: Plan page section content
The page SHALL show:
- each criterion as `covered`, `partial`, `missing`, `accepted` or `out-of-scope`;
- each open question with its state, answer and cited evidence;
- each decision with its verdict and evidence;
- each spike with its verdict, isolation and a link to its result;
- the residue with the user's answers.

#### Scenario: Page has every item
- **WHEN** `plan.sh page p` runs on a plan with a criterion, a linked run, a note, cited evidence and a closed spike
- **THEN** the page holds the criterion's status, the run's question with its state, the note, the evidence and a link to the spike's result page inside the published folder

### Requirement: Plan page notes and evidence
The page SHALL take its prose from plan files. `plan.sh note <plan> <key>` SHALL save the text on stdin (sanitized like `answer`) as `notes/<key>.md`. The keys are `summary`, `scope-in`, `scope-out`, `risks`, a criterion id, `<run>:<qid>` and `spike:<id>`; any other key SHALL exit 2. `plan.sh evidence <plan> <run>:<qid> <path> <line> <excerpt>` SHALL record the evidence only when the run is linked, holds `<qid>` and `questions.sh cite` accepts it, and SHALL exit non-zero otherwise.

#### Scenario: Evidence must cite
- **WHEN** `plan.sh evidence` runs once with an excerpt that is in the file and once with one that is not
- **THEN** the first is recorded in `evidence.tsv`, the second exits non-zero and is not recorded

### Requirement: Plan page escapes plan text
Every piece of plan text on the page SHALL be HTML-escaped, in text and in attributes alike. No link or attribute SHALL be built from plan text. The only script SHALL be the design's own, and the only external resource its fonts stylesheet. The page SHALL carry a `Content-Security-Policy` meta tag, which is `/explain`'s policy without the Mermaid file. It SHALL never show exec output or the environment.

#### Scenario: Hostile text escaped
- **WHEN** a criterion, a note, a question and an accept reason hold `<script>`, `"><img src=x onerror=…>` and `</textarea>`
- **THEN** the page holds one `<script` (the design's own), no `<script>alert`, no `<img` or `<textarea`, and shows the text as `&lt;script&gt;`

### Requirement: Plan page strips invisible characters
Control characters and invisible format characters (zero-width, bidi embeddings, overrides and isolates) SHALL be removed from plan text before it is shown, so plan text cannot make one id or verdict look like another.

#### Scenario: Bidi and zero-width characters removed
- **WHEN** a criterion text and a note hold U+202E, U+200B and U+2066 … U+2069
- **THEN** the page holds the text without them

### Requirement: Plan page uses explain's design
The plan page and the index of plans SHALL use `/explain`'s page design from one source of truth: the `<!-- explain-page-template -->` block of `skills/explain/SKILL.md`. The page SHALL take its fonts `<link>`, its `<style>` and its trailing reload script unchanged.

#### Scenario: Template installed with the skill
- **WHEN** `install.sh` runs
- **THEN** every installed `opsx-plan` folder holds `page-template.md` with the `<!-- explain-page-template -->` block

### Requirement: Plan page always in explain's design
`install.sh` SHALL copy the template block into every installed `opsx-plan` folder as `page-template.md`, also with `--skip-explain`, so the page is always written in explain's design wherever `/opsx-plan` is installed. `plan.sh page` SHALL use `page-template.md` next to it, else `../explain/SKILL.md`.

#### Scenario: Page without explain's template
- **WHEN** `install.sh --skip-explain` installed the skills and `plan.sh page p` runs from the installed `opsx-plan` folder
- **THEN** it exits 0, the page is written, and its `<style>` block, fonts link and reload script are the template's

### Requirement: Plan page reads only the plan
The page SHALL be built only from files inside the plan's folder and the linked runs. Text given to `criterion add` SHALL stay one field of its `criteria.tsv` row: a literal `\n` or `\t` in it SHALL NOT start a new row or field. A criterion id, note key, answer file name or evidence key SHALL be checked against its id pattern before any file is opened for it, also when it comes from a file.

#### Scenario: Criterion text cannot forge rows
- **WHEN** `criterion add p C1` gets a source and a text holding a literal `\n`, `\t` and an absolute path to a `.md` file outside the plan, and `plan.sh page p` runs
- **THEN** `criteria.tsv` has one row for `C1`, no row whose id is a path, the goal is unchanged, and the page holds nothing from that file

### Requirement: Plan files are never symlinks
Every `plan.sh` command that opens a plan's folder SHALL refuse the plan when that folder holds a symlink anywhere (its files, `notes/`, `answers/`, `spikes/` and what they hold). The renderer SHALL open no plan file or folder through a symlink.

#### Scenario: Symlinked plan files refused
- **WHEN** `notes`, `answers` or `criteria.tsv` in the plan's folder is a symlink to a place outside it and `plan.sh page p` runs
- **THEN** it exits non-zero naming the symlink, and nothing behind the link is published

### Requirement: Plan page with an unreadable run
A linked run that cannot be read (its `questions.sh status` fails, or its folder or files are missing or symlinked) SHALL NOT stop `plan.sh page`. The page SHALL mark that run `run unreadable`, leave it out of the budget count and say the count is incomplete, and `page` SHALL print `# run unreadable: <run>`. `plan.sh budget` and `plan.sh status` SHALL still fail on it. The skill SHALL say what to do when `page` reports an unreadable run or exits non-zero.

#### Scenario: Failing linked run
- **WHEN** a plan links two runs, the `meta` of one is removed, and `plan.sh page p` runs
- **THEN** it exits 0, prints `# run unreadable: <run>`, the page marks that run `run unreadable` and still shows the other run's questions

### Requirement: Plan page built from explain's elements
The page SHALL be built from the template's elements: `header.hero`, `.key` cards, `.tscroll` tables with `.pill` states, `.callout` variants, `dl.terms`, a footer naming the sources, and `data-label` labels. It SHALL follow light and dark mode and set a viewport for phones.

#### Scenario: Same design as explain
- **WHEN** `plan.sh page p` renders a plan
- **THEN** the page's `<style>` block equals the template's, it has the template's fonts link and `location.reload()` script, and its `Content-Security-Policy` equals `EXPLAIN_CSP` of `skills/explain/explain.sh` without the Mermaid URL

### Requirement: Plan page rebuilt clean
Each render SHALL rebuild the plan's published folder whole: it SHALL be written into a temporary directory and swapped in, so no file from an earlier render that the current state does not produce is left. The index of plans SHALL be rebuilt from each published folder's `.meta`. A render SHALL NOT remove another plan's folder.

#### Scenario: No stale files
- **WHEN** a stray file is put in the plan's published folder and `plan.sh page p` runs again
- **THEN** the stray file is gone, no temporary directory is left, another plan's folder is kept, and the index lists both plans

### Requirement: Plan page published through expose
The pages directory SHALL be `${XDG_STATE_HOME:-~/.local/state}/tmux-opsx/plans/<project>/`, a folder made only for publishing. `plan.sh page` SHALL run `expose.sh up --dir <pages dir> --name plans --project <project> --hide '*.sha256' --csp <policy>` with a strict policy. It SHALL print the page URL `<base>/<plan>/` as its last line. `expose.sh` SHALL be `$OPSX_EXPOSE_SH` when that is set, else the one next to the skill, else the one on `PATH`.

#### Scenario: Published through expose
- **WHEN** `plan.sh page p` runs with `OPSX_EXPOSE_SH` set to a stub that logs its arguments and prints `https://plans--shop.example.test`
- **THEN** the stub got `up --dir <pages dir> --name plans --project <project> --hide *.sha256 --csp <policy>` with a policy starting `default-src 'none';`, and the last line is `https://plans--shop.example.test/p/`

### Requirement: Plan page local only
When `expose.sh` is missing or exits 3, `plan.sh page` SHALL still write the page and exit 0. It SHALL print a `# local only` note and the page's file path as its last line.

#### Scenario: Local only without expose
- **WHEN** `plan.sh page p` runs with `OPSX_EXPOSE_SH` pointing to a missing file
- **THEN** it exits 0, prints `# local only`, and its last line is the path of the page, which exists

### Requirement: Plan page regenerated
The skill SHALL run `plan.sh page` after checkpoint 1, after checkpoint 2, at the end and after `--continue`, and SHALL show the URL it prints. No other `plan.sh` command SHALL render or publish a page. Notes SHALL never hold secrets.

#### Scenario: Page regeneration documented
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** it runs `plan.sh page` at both checkpoints and at the end, and says notes never hold secrets

### Requirement: Plan writes only its own files
Until the user commands otherwise, the plan SHALL write nothing outside `.opsx/plans/`, `.opsx/questions/`, the spike worktrees, the plan pages directory, the plan window's `/fork` state, and the one `.gitignore` line each for `.opsx/plans/` and `.opsx/questions/`. It SHALL NOT edit specs, design.md, proposal.md, tickets or memory, and SHALL NOT create an OpenSpec change.

#### Scenario: Write rule documented
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** it states the write rule and that it never runs `openspec new change` or `/opsx:propose` itself

### Requirement: Plan report
At the end the skill SHALL report:
- the plan path and the budget line;
- the spikes run and skipped;
- the conformance matrix and the `plan.sh ready` result;
- every not-covered item with its reason and the `--continue` command;
- the plan page URL (or its file path when local only);
- the propose command, when ready.

#### Scenario: Report documented
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** its report step names the plan path, the budget line, the spikes, the conformance matrix, the not-covered items with `--continue`, the plan page and the propose command

### Requirement: Plan installation
`install.sh` SHALL install `skills/opsx-plan/` (`SKILL.md`, `plan-page.py`, executable `plan.sh` and `spike-guard.sh`) into the six skill folders the question skills use, unless `--skip-plan` is given. With `--skip-plan` it SHALL install neither the skill nor `ops-spike`.

#### Scenario: Install
- **WHEN** `./install.sh` runs in a scratch HOME
- **THEN** `~/.claude/skills/opsx-plan/plan.sh` is executable

#### Scenario: Skip flag
- **WHEN** `./install.sh --skip-plan` runs in a scratch HOME
- **THEN** no `opsx-plan` folder and no `ops-spike` agent file is installed

### Requirement: Plan uninstall
Uninstall SHALL remove the `opsx-plan` folders and every `ops-spike` agent file. It SHALL keep a project's `.opsx/plans/`, the spikes state directory and the plan pages directory.

#### Scenario: Uninstall
- **WHEN** `./install.sh` and then `./install.sh --uninstall` run in a scratch HOME
- **THEN** `~/.claude/skills/opsx-plan/` and `~/.claude/agents/opsx-spike.md` are gone

### Requirement: Plan documentation
`README.md` SHALL have a "Planning before a proposal" section, an overview tree line and an install table row for `/opsx-plan`.

#### Scenario: README entries
- **WHEN** `README.md` is read
- **THEN** it has the section heading, the overview line and the install row naming `/opsx-plan`

### Requirement: Plan skill does not restate the spike procedure
`skills/opsx-plan/SKILL.md` SHALL NOT restate the steps of the shared spike procedure, so the two skills cannot drift apart.

#### Scenario: Procedure not duplicated
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** it does not contain the `ops-spike` brief wording of the procedure (the per-CLI exec line instructions)
