# Design

## Context

See proposal.md for the motivation. The pieces this change builds on:

- `skills/opsx-questions/questions.sh` and `reference.md`, the engine behind `/opsx-answer`, `/opsx-challenge` and `/opsx-settle`:
  - extraction, the coverage check, `cite` and `url`;
  - runs under `.opsx/questions/<run-id>/`;
  - `record` and `status` (per-question `subagents=` and a `coverage` line).
- `agents/opsx-researcher.md` (`ops-researcher`): read-only, with no shell. That is why a proof of concept needs a new agent.
- `skills/opsx-task/opsx-task.sh`: `key`, `name` and `find`, and the `/opsx-task` session where `/opsx:explore` happens.
- `install.sh`:
  - `install_claude_agent`, which templates a guard path into a hook `command:` that matches `(monitor|webfetch)-guard.sh`;
  - `install_cursor_agent`, `install_opencode_agent`, `install_codex_agent` and `install_gemini_readonly_agent`;
  - `questions_skill_roots`, the six skill roots.
- `skills/opsx-pr/monitor-guard.sh`, which works as an allow-list `PreToolUse` guard for one Bash command shape.
- `skills/fork/fork.sh`:
  - `open --window --write` opens a writable child agent in a new tmux window, as a native fork of the conversation on Claude Code and OpenCode and from a summary brief elsewhere;
  - `native` says which of the two `open` will do.
- `skills/explain/SKILL.md`, whose `<!-- explain-page-template -->` block is the page design, and the `EXPLAIN_CSP` policy of `skills/explain/explain.sh`.
- `skills/expose/expose.sh up --dir <dir> --name <name> --hide … --csp …`, which publishes a static directory behind the expose login.

## Goals / Non-Goals

**Goals**
- One pass that leaves a plan file `/opsx:propose` can start from. It runs in its own tmux window by default, or inline with `--here`.
- A plan page that explains the plan and its decisions, regenerated from the plan's state and published through `/expose`.
- A hard, inspectable subagent budget, enforced by `plan.sh fits` before every run and spike.
- Spikes that cannot write outside their worktree or run arbitrary shell on Claude Code.

**Non-Goals**
- A new research engine or new verdict vocabularies: the plan reuses settle and challenge runs.
- Dev-container spikes, spikes with a branch, or spikes that persist.
- Writing back to tickets or OpenSpec artifacts.

## Decisions

### D1. Orchestrate the engine, not the skills
The plan does its own framing, one coverage check (mode `plan`) and one confirmation. It then calls `questions.sh run new settle|challenge` directly and follows `reference.md` for briefs and validation. It does not invoke `/opsx-settle` or `/opsx-challenge`.
- **Why:** invoking the skills would run their coverage check and their confirmation again for every batch, and their `--max 6` per run would surface as repeated prompts.
- **Alternative:** nest the skills. Rejected for the duplicate checkpoints and because the budget could not see inside them.
- **How batches work:** a list of more than 6 items is split into runs of at most 6, each linked to the plan.

### D2. Budget comes from the runs, not from the skill's memory
`plan.sh budget` recomputes `used` every time:
- the `subagents=` of every question line and the `coverage` line of each linked run's `questions.sh status`;
- `plan.sh charge` entries;
- one per spike created (each starts a subagent, also when it is aborted before any exec).

The plan's own coverage check is charged once with `plan.sh charge`. The runs it then creates are made with `--coverage-rounds-run 0 --coverage-subagents 0`, so nothing is counted twice. (`questions.sh run new` accepts 0 for both, which is its default when no coverage ran.)
- **Why:** the skill is an LLM, and a counter it keeps in its head drifts. The numbers `questions.sh` already records are the ground truth.
- **Alternative:** a running counter that the skill increments. Rejected because it drifts.

### D3. Worst-case estimate, checked before each run
- `estimate settle` is `3*N*R`: every round can need an answer plus two challengers.
- `estimate challenge` is `2*N`: one challenge plus one retry of a malformed result.

Before each run the skill calls `plan.sh fits <plan> <estimate>`. When that fails it first tries a smaller batch, then settle with fewer rounds (`--rounds` down to 1), and only then records the items as not covered.
- **Why:** budgets that overrun are the main risk the user named. A worst-case check means the cap is never exceeded, even though it leaves some budget unused.

### D4. Spike evidence is an ordinary file
`spike done` copies the files into `.opsx/plans/<plan>/spikes/<id>/`, inside the repository and outside the worktree. The spike's output and `result.md` are therefore citable with the existing `questions.sh cite --`, and challengers can attack a spike's answer like any other. User answers work the same way (`answers/<id>.md`; an accept reason is `answers/<crit>.accept.md`).
- **Why:** no new evidence kind is needed, so ops-researcher and question-research stay unchanged.
- **Alternative:** add `spike:` and `user:` evidence kinds to `questions.sh`. Rejected: they would change a 37-requirement capability for no gain.

### D5. Spike isolation layers
1. User approval of a spike plan.
2. A detached worktree of `HEAD` in the state directory, not under the repository, so a stray write cannot land in the checkout.
3. `plan.sh spike exec` as the only shell. It runs `timeout -k 5 <s>` around this chain, each layer only where the host allows it and each probed with the exact flags it then uses:
   - `unshare --user [--net] --pid --fork --kill-child`: network off unless approved, and every process of the exec killed when the command ends or the timeout fires (a `setsid` child included);
   - `env -i` with `PATH`, a scratch `HOME`/`TMPDIR` outside the worktree and `.opsx/plans/` (removed afterwards), `LANG`, `TERM=dumb` and `OPSX_SPIKE_EXEC=1`;
   - `python3 -I spike-sandbox.py run`, next to `plan.sh` (also the PID namespace's init, which forwards `timeout`'s TERM to the command and exits with it; without the helper no PID namespace is used, since a command running as PID 1 ignores TERM): the command runs in a new session without a controlling terminal; Landlock makes the filesystem read-only except the worktree and the scratch directory: nothing of git's is writable (refs, reflogs, objects, config, hooks, the worktree's own git directory), so `git branch`, `git checkout` and `git commit` fail inside a spike, and an exec cannot plant a symlink in the reflogs that the user's next git command appends through (git follows a symlinked reflog); `.opsx/plans/`, `~/.claude` and the guard are not writable either. Landlock has no deny rule, so read is granted per top-level entry of `/` (listed by `plan.sh` on the host, since a user namespace may not list `/`) except `/dev`, of which only `null`, `zero`, `full`, `random` and `urandom` and the capture file of the output (so `> /dev/stdout` and `tee /dev/stderr` work) can be opened: the user's ptys, sound and video devices and `/dev/shm` cannot. Below Landlock ABI 3 truncation (`truncate(2)` by path, an `O_RDONLY|O_TRUNC` open) is not a Landlock right, so the filesystem is logged `partial (landlock ABI <n> lacks truncate)` and the exec `isolation: partial`; `--deny-truncate` still adds `truncate(2)` to the seccomp filter there as hardening (filtering open flags is not attempted: `openat2` passes them in a struct). A seccomp filter allows `socket()` only for `AF_INET` and `AF_INET6` (an allowlist: every other family, `AF_UNIX`, `AF_VSOCK`, `AF_NETLINK`, `AF_PACKET`, `AF_ALG`, ..., fails with `EAFNOSUPPORT`; a denylist of `AF_UNIX` missed `AF_VSOCK`, which the network namespace does not confine, so the host's vsock loopback (CID 1) and the hypervisor (CID 2) were reachable under `network: off`) and `socketpair()` only for `AF_UNIX` `SOCK_STREAM` (an unnamed pair that reaches nothing else; asyncio's self-pipe and libuv need it, and a datagram pair could `sendto()` a host socket path). `AF_NETLINK` is not needed: glibc's `getaddrinfo(AI_ADDRCONFIG)` falls back without it. `io_uring_setup` and any foreign-ABI syscall fail, so host Unix sockets (tmux, ssh-agent, D-Bus, docker) and vsock services cannot be reached, and setting or removing an xattr fails with `EOPNOTSUPP`. Each file the exec writes is capped at 1 GiB (`ulimit -f`). Inherited descriptors above 2 are closed. A layer it was asked for and cannot apply stops it with exit 125 before the command runs.

   The exec log and `execs.tsv` record what was enforced per exec (`network: off|on (approved)|not enforced`, filesystem, `sockets: inet only|not enforced`, processes, `isolation: full|partial (...)`), and `result.md` repeats it per exec rather than the approved value in `spike.meta`. The timeout (1-600) and network (`yes|no`) read back from `spike.meta` are validated again; another value refuses the exec. An exec can `chmod` its own `exec.log`/`execs.tsv` (Landlock has no right for modes), so every spike command restores `u+rw` on the spike's state files and `u+rwx` on the directories from the checkout down, and `spike exec` records the exact modes (setgid and sticky bits included) of the state files, the chain from the checkout down to the spike, the checkout's `.git`, the directories above the checkout and the spikes root and its parents before the command and puts them back after it, shallowest first, without following a path that became a symlink; it warns and logs each restore, and `NOT restored` for a mode it cannot put back. The scratch directory is removed before the log is written (directories made `u+rwx` first, so a `chmod 555` inside it does not keep it), and one that cannot be removed is flagged in the same column; the cleanup on exit cannot change `plan.sh`'s exit code; `spike exec` refuses to run when the log is not writable and exits 2 when the record fails. `plan.sh spike probe [--network]` prints the same lines before a spike exists, and the approval shows them.
4. `plan.sh` refuses every command inside an exec: `OPSX_SPIKE_EXEC` as a belt, and the user namespace without a uid map (empty `/proc/self/uid_map`), which the exec cannot leave. Landlock keeps `.opsx/plans/` read-only there anyway, so a nested `spike new --network`, `spike done`, `accept` or `scope` cannot change the plan.
5. The worktree, its `.git` file and its git admin directory are writable by an exec. `spike new` records the gitdir and the common dir in `spike.meta`, and the checkout in `<spikes root>/<worktree>.repo` (outside the worktree), which `plan.sh` reads instead of running git when called from inside a worktree. `spike exec` and `spike done` refuse when the `.git` file changed. `spike done` runs its `git status` and `rev-parse` there confined like an exec (no network, read-only filesystem, no Unix sockets, scrubbed environment, `GIT_OPTIONAL_LOCKS=0`), with `GIT_DIR`/`GIT_COMMON_DIR` from `spike.meta`, `core.fsmonitor=false` and `--ignore-submodules=all`, because a planted nested repository or `config.worktree` can define a filter that git status runs; `result.md` says whether it ran confined. `done`/`abort` remove the worktree by path and prune it, without running git inside it.
6. On Claude Code, `spike-guard.sh`:
   - allows `Write`/`Edit` only under an existing worktree of the session's repository (its `.git` gitdir lies in the session's common git dir), after `realpath`;
   - allows `Bash` only for `<installed plan.sh> spike exec <plan> <id> -- …`, with none of `;`, `&`, `|`, backticks, `$`, `<`, `>`, `(`, `)`, `{`, `}`, `[`, `]`, `*`, `?`, `~`, `!` or a line break anywhere in the command.

   The arguments after `--` reach `exec` as an argv, and exec runs them without a shell. A spike that needs a pipeline writes a script file and execs `bash script.sh`, confined like any other argv.
7. On OpenCode `edit` asks (an `edit: allow` would cover the project checkout and leave only the worktree, outside the project, to `external_directory`), and bash is denied except `plan.sh spike exec*`.
8. No commit or push. The worktree is detached, and `spike done` removes it. It copies at most 1 MiB per file and 2000 files or 20 MiB in all.
- **Why:** the guard mirrors the `monitor-guard.sh` pattern that already works in production; a guard over the argv cannot see what a script does, so the confinement lives in `spike exec` itself. Landlock and seccomp need no privileges and no user namespace, so they hold on hosts that restrict unprivileged user namespaces (Ubuntu's AppArmor default), where a mount namespace with a tmpfs `/tmp` is not available.
- **Alternative:** a mount namespace (read-only bind mounts, tmpfs over `/tmp` and `$XDG_RUNTIME_DIR`). Rejected for now: it needs `unshare --map-root-user --mount`, which such hosts refuse, so it would be an untested path on them. `bwrap` is not assumed to be installed.
- **Known gap:** a layer the host lacks is logged `not enforced`, and then an exec can write anywhere the user can (the guard, `~/.claude/settings.json`, `.git/hooks`, `spike.meta`), reach host sockets or outlive the timeout. With every layer on it can still read what the user can, change file modes and timestamps (the modes of the spike's state files, `refs.before` included, and of the directories above the checkout are restored after each exec, and that exec is flagged in `exec.log`, `execs.tsv` and `result.md`) (Landlock has no right for `chmod` or `utime`; a seccomp block would break `tar`, `pip`, `venv` and linkers in the worktree too), read every host process's command line in the host `/proc`, run `spike exec` for another spike of the same repository, and write up to 1 GiB per file in the worktree and scratch directory. Inside an exec `/tmp` is read-only and `/dev/shm` cannot be opened (`TMPDIR` is the scratch directory), so POSIX semaphores and tools that hard-code `/tmp` fail. The Claude Code hook command is `test "$(bash <guard>)" = allow || exit 2`: the guard prints `allow` only when it allows the call, so a guard made unreadable, emptied or cut short fails closed. This is stated in the README.

### D6. Spike state lives outside the repository
Worktrees go to `${XDG_STATE_HOME:-~/.local/state}/tmux-opsx/spikes/<project>-<plan>-<id>/`, where `<project>` is the basename of the main checkout. The guard trusts only paths under that directory that `git worktree list` of some repository reports. In practice the guard checks for a `.git` file inside the candidate directory under the spikes root, which keeps it fast and needs no repository argument.

### D7. Names follow `/opsx-task`
When the plan runs in an `/opsx-task` session, the skill passes the task's source to `opsx-task.sh find`, so the plan name equals the task name (`MED-43`). Otherwise it proposes 2-4 kebab-case words. `plan.sh new` validates `[A-Za-z0-9-]{1,30}` and appends `-2`, `-3` when another source owns the name. The plan keeps its `source:` in `.opsx/plans/<name>/meta`.

### D8. Models and per-CLI agent forms
- `models.conf` gains `claude.spike = sonnet`, plus `agent.spike` and `opencode.spike` set to `inherit`. `spike`, like `pr-monitor`, has no `--<agent>-model` flag, because it is not an `/opsx-run` agent: `opsx-window.sh`'s flag list is not extended. `install_claude_agent` is called with the `spike-guard.sh` path, and its awk pattern widens to `(monitor|webfetch|spike)-guard\.sh`.
- OpenCode uses `install_opencode_agent` with a new mode, `spike`, that writes `permission: { edit: allow, bash: { "*": deny, "<plan.sh> spike exec*": allow }, task: deny }`.
- Cursor uses `install_cursor_agent` without `readonly`.
- No agent is installed for Codex or Gemini, which the parent handles itself.

### D9. Derived rounds stay inside the evidence
A follow-up enters the list only with an evidence item that passes `cite --`, the same rule as coverage gaps. So a researcher's speculation cannot steer the plan. Follow-ups other than spike candidates do not stop for the user: they are researched within budget and shown in the final report. This keeps checkpoints to two plus one per spike.

### D10. The conclusion is checked against the task before it is ready
The user's requirement is that the plan matches the task, stays in scope and meets every criterion. A plan that answers many questions but misses an acceptance criterion is not ready for `/opsx:propose`.
- **Criteria are data.** At framing, the goal (`G1`) and the acceptance criteria (`C<n>`) are stored with `plan.sh criterion add`. They come from the ticket's acceptance criteria and Definition of Done, the `/opsx-task` brief's `## Acceptance criteria`, or the conversation. When there are none, the skill derives them from the goal and scope, and the user confirms them at checkpoint 1.
- **The matrix is mechanical.**
  - `plan.sh cover` records which items satisfy which criterion.
  - `plan.sh scope` marks an item `in` or `out`. Out-of-scope findings are kept, not dropped silently, in `## Found out of scope`, and they do not feed the proposal.
  - `plan.sh conformance` prints the matrix from those records.
- **The check is independent.** The parent fills the matrix, so it would be grading its own work. One fresh `ops-researcher` per criterion therefore attacks the claim "the plan satisfies C<n> through <items>" in the existing `challenge A (internal)` stance, with the plan file and the task input and without the parent's rationale. These checks run as one linked challenge run (`2*criteria` in the estimate), and each validated attack is recorded with `plan.sh attack <plan> <crit> weakened|invalidated`, which downgrades the criterion.
  - **Alternative:** a new `conformance` stance in ops-researcher. Rejected because the challenge stance already expresses "try to invalidate this claim", and adding a stance would change question-research.
- **Hard gate.** `plan.sh ready` passes only when every `C` criterion is `covered`, explicitly put out of scope, or explicitly accepted by the user (`plan.sh accept`, with the reason saved as a citable answer file). The propose command is printed only after that. When the budget runs out before conformance, the conformance check is itself recorded as not covered, and `--continue` runs it.
- **Attacks are ordered against cover records** (review F1). An attack applies only to the cover records made before it: `attacks.tsv` keeps the `cover.tsv` line count at the time of the attack. `weakened` caps those records at `partial`, and `invalidated` discards them. A `covered` record added after the attack restores the criterion. Without this, `research more` followed by `--continue` could never bring an attacked criterion back, and only `accept` could resolve it.
  - **Alternative:** keep attacks permanent and tell the user that only `accept` resolves an attacked criterion. Rejected because new evidence would then count for nothing.
- **Out of scope resolves a criterion** (review F2). Checkpoint 2 offers `out of scope` for a partial or missing criterion. `plan.sh scope <plan> <crit> out <reason>` therefore resolves it at the gate like `accept`. `conformance` appends ` [out of scope: <reason>]` to its line, and the last scope record wins, so `in` puts it back. `G1` cannot be scoped out.
- **The goal is checked, not covered** (review F5). `G1` only has to exist and need not have a cover record. This keeps "Accepted criterion passes". An `invalidated` attack on `G1`, with no `covered` record after it, blocks `ready`, because the goal must be satisfied. It is resolved by `accept` or by new research that covers it. `weakened` on `G1` is advisory.

### D11. The plan runs in its own window by default, through `/fork`
A plan can take many turns: two checkpoints, an approval per spike and many subagent results. The user asked for it to run in its own tmux window by default, with an opt-in to run in the current conversation.
- **The window is a writable fork.** `plan.sh window <plan> --open < brief` calls `fork.sh open --window --write`:
  - on Claude Code and OpenCode it starts a native fork of the conversation, so the exploration that came before is the plan's context;
  - on Cursor CLI, Codex CLI and Gemini CLI it starts from a summary brief, exactly as `/fork` does.

  The fork must be writable, because the plan writes `.opsx/plans/` and runs `questions.sh` and `plan.sh`.
  - **Alternative:** `opsx-window.sh` or `opsx-task.sh start`. Rejected: neither can fork a conversation, so the context would be lost.
  - **Alternative:** extend `fork.sh` with a window-name option. Rejected: `plan.sh` renames the window after `open` returns (`fork.sh` already turns automatic renaming off), so `fork.sh` and its tests stay unchanged.
- **Lookup by tag, never by name.**
  - The window is named `plan-<name>`. It is tagged `@opsx_plan=<name>` and `@opsx_plan_repo=<checkout>`, like `/opsx-task`'s `@opsx_task` and `@opsx_task_repo`. It never carries `@opsx_change`, so `/opsx-run`'s lookups do not see it.
  - `plan.sh window <plan>` looks for a live window with both tags on the tmux server. When it finds one, it selects that window (switching the client when the window is in another session) and prints `window <id> plan <name> reused`.
  - Called from inside the plan's own window, it prints `… here`: the agent is already the plan window and goes on with `--here`.
  - With no such window and no `--open`, it exits 1. A `--continue` while the window is live only selects the window, and the skill prints the command to type there: nothing is ever typed into a pane.
- **The name is fixed before the window opens.** `plan.sh name <name> --source <source>` prints the name `plan.sh new` would give, followed by `new`, or by `exists` when a plan with that source already has it. It changes nothing.
  - The parent opens the window for that name.
  - The brief tells the window's agent to run `/opsx-plan … --here --name <name>`, and to run it now: a native fork inherits the `/opsx-plan` turn without `--here`, and without that line it would open a window of its own.
  - When the plan already exists for the source, its window is gone and `--continue` was not given, the skill stops and names `--continue`, as `plan.sh new` does.
- **Known limit:** a window is found again only through the same plan name. In an `/opsx-task` session, and with a change name or a ticket, the name is deterministic. For free text outside a task, a second call that proposes other words gets a new plan and a new window. Pass the plan name, or use `--continue`, to return to a window.
- **Why:** the window keeps the calling session free and gives the plan a place the user can return to; `/fork` already does the context hand-over for all five CLIs.

### D12. `--here` needs no tmux
`--here` is the opt-in to run the plan in the current conversation, which is the inline behaviour described above. On that path the skill never calls `plan.sh window` or `fork.sh`, and no `plan.sh` command other than `window` runs tmux, so the plan works outside tmux.
- Without `--here`, the skill first runs `plan.sh window`. Outside tmux (no `$TMUX` or no `tmux` binary), that command exits 3 with a message telling the user to pass `--here`. The skill stops there: it never falls back to `--here` on its own.
- `plan.sh window` checks for tmux itself before it calls `fork.sh`, so the message and the exit code are its own.

### D13. The plan page is rendered from the plan's files
`plan.sh page <plan>` collects the state (the `conformance` lines, `budget`, the linked runs' `questions.tsv` and `questions.sh status`, `spike.meta`, `execs.tsv` and `result.md` of each spike, `scope.tsv`, `uncovered.tsv`, the accept reasons and the user answers) and hands it to `plan-page.py`. `plan-page.py` is a Python renderer next to `plan.sh`, run with `python3 -I`, which writes one self-contained HTML page.
- **Narrative lives in plan files.** `questions.sh` records verdicts and counts, not the answer text or the evidence. So the agent writes:
  - prose with `plan.sh note <plan> <key>` (text on stdin), saved as `notes/<key>.md`. The keys are `summary`, `scope-in`, `scope-out`, `risks`, a criterion id, `<run>:<qid>` for a question or decision, and `spike:<id>`.
  - evidence with `plan.sh evidence <plan> <run>:<qid> <path> <line> <excerpt>`, stored in `evidence.tsv` only after `questions.sh cite` accepts it.
- **Every section, always.** The page has these sections in this order: the goal and scope, the acceptance criteria, the open questions, the decisions, the spikes, the found-out-of-scope items, the residue asked of the user (with the user's answers), the not-covered items and the budget. An empty section says so.
  - A criterion shows `covered`, `partial`, `missing`, `accepted` or `out-of-scope`.
  - A decision shows `stands`, `weakened` or `invalidated` (or its settle state).
  - A spike shows its verdict and isolation, and links to its `result.md`. That copy is rendered as an escaped page `spikes/<id>.html` inside the published folder; `exec.log`, which holds the command output, is never published.
- **All plan text is untrusted.** Every value is HTML-escaped, attribute values included. A note is rendered as a small Markdown subset (paragraphs, `-` lists, `` `code` ``, `**bold**`) after escaping. No link or attribute is built from plan text. The only script on the page is the design's own (see the next point). The page carries its own `Content-Security-Policy` meta tag, and the proxy sets the same policy.

- **`/explain`'s design, one source of truth** (a user requirement added later). `plan-page.py` reads the `<!-- explain-page-template -->` block of `skills/explain/SKILL.md`. In the repository it reads that file next to the skill. `install.sh` copies the block into every installed `opsx-plan` folder as `page-template.md`, whether or not `/explain` is installed, so `--skip-explain` cannot take the design away: the page is always written in explain's style. `plan.sh` uses `page-template.md` first, then `../explain/SKILL.md`. It takes the fonts `<link>` (Red Hat Display, Text and Mono), the `<style>` and the trailing `<script>` unchanged:
  - the `<style>` holds the light and dark tokens (`--accent`, `--warn`, `--bad`, `--ok` and their `-soft` variants), the 880 px rail and the 68 ch `.prose` column, `header.hero`, `.key`, `.tscroll` with `.pill`, `.callout`, `dl.terms`, the footer and the `data-label` margin labels;
  - the `<script>` handles click-to-copy of a label and the reload on a changed `ETag`, polled with `HEAD`.

  The template's language switch is not used, because a plan page has one article.
  - **How plan content maps onto the elements:**
    - the hero holds the provenance, the plan name and the goal with the ready state;
    - key cards show the status, criteria met, open residue, budget used and spikes;
    - pill tables show the criteria and the decision verdicts, and a pill table lists the spikes;
    - callouts show the residue, what blocks the proposal and partial isolation;
    - `dl.terms` lists the out-of-scope items, the not-covered items and the user's answers;
    - the footer names the sources.
  - The CSP is explain's `EXPLAIN_CSP` without the Mermaid file, which a plan page never loads. It allows inline scripts, `connect-src 'self'` for the reload poll, and styles and fonts from `fonts.googleapis.com` and `fonts.gstatic.com` only. `plan-page.py csp` prints it, and `plan.sh` passes that string to `expose.sh`.
  - Escaping is what keeps inline scripts safe here. Plan text is always escaped, so a plan cannot add a script; the tests check that the page holds exactly the template's one script.
  - With neither file (a hand-made copy of `skills/opsx-plan/` outside the repository, not an install), `page` refuses and says to reinstall `/opsx-plan`. There is no fallback design: an off-style page would be the drift this decision rules out.
  - The CSP stays a copy in `plan-page.py`, checked by a test against `EXPLAIN_CSP`, so `/explain`'s files are not changed by this change.
  - **Alternative:** copy the CSS into `plan-page.py`. Rejected: the two designs would drift. A test compares the page's `<style>` with the template's and the CSP with `EXPLAIN_CSP`.
- **Layout.** Light and dark come from the tokens. The rail and the explain media queries make the page read on a phone.
- **Clean rebuild.** The plan's folder is written whole into a temporary sibling directory and swapped in with `mv`, and the old folder is removed. A file that the current state no longer produces (a spike that was removed, an older layout) does not survive. The index of plans is rebuilt from each published folder's own `.meta`, never from one checkout's `.opsx/plans/`, because worktrees of a project share the pages directory. A render never removes another plan's folder.
- **When:** the skill runs `plan.sh page` after checkpoint 1, after checkpoint 2 and at the end, and after `--continue`. No other `plan.sh` command renders or publishes anything.
- **Why:** a page built from state cannot drift from it, and escaping in one renderer is easier to check than agent-written HTML.
- **Alternative:** a fork writes the page, as `/explain` does (its design is reused, its fork is not). Rejected: the page would be agent-written HTML carrying untrusted text, and it would cost a subagent per render.

### D14. Published through `/expose`
The pages directory is `${XDG_STATE_HOME:-~/.local/state}/tmux-opsx/plans/<project>/`, mode 700. `<project>` is computed like `expose.sh`'s default project: the main checkout's folder name.
- This folder exists only to be published, so neither the work tree nor `.opsx/plans/` is ever exposed.
- Each render runs `expose.sh up --dir <pages dir> --name plans --project <project> --hide '*.sha256' --csp <explain's policy without Mermaid>`. The plan page's publishing is its own: it does not depend on how `/explain` publishes. The command is idempotent, so the directory is exposed once, and it restores a route the proxy lost. The page URL is `https://plans--<project>.<domain>/<plan>/` and the index is at `/`.
- Dotfiles (`.meta`) are never served, and the `*.sha256` ETag sidecars are hidden.
- `expose.sh` is `$OPSX_EXPOSE_SH` when that is set (and then nothing else), else `../expose/expose.sh` next to the skill, else `expose.sh` on `PATH`.
- When `expose.sh` is missing or exits 3 (no domain), the page is still written, and `page` prints its file path with `# local only`. On any other failure it prints the path and the reason.
- The page never holds a secret it was not given. It shows only plan state and notes, never the environment or exec output, and the skill's note rules forbid secrets.
- The pages folder is keyed by the main checkout's folder name and the plan name only. A plan of the same name rendered from another worktree of the project, or from another repository whose folder has the same name, replaces the page. Each page's `.meta` records its checkout (dotfiles are not served), and `page` prints a `# note:` line when it replaces another checkout's page. Keying by a hash of the checkout would change every URL; the collision is documented instead.
- A linked run that cannot be read does not stop the render. The page marks it `run unreadable` and leaves it out of the budget count, and `page` prints `# run unreadable: <run>`. `budget`, `fits` and `status` stay strict, so the budget gate never counts a run it cannot read as free.

### D15. The page reads only the plan
The plan folder may be planted (a repository that commits `.opsx/plans/<name>/`), and criteria come from tickets, so every file name and id is untrusted.
- User text never passes through `awk -v`, which decodes `\n` and `\t` and could forge `criteria.tsv` rows; `plan.sh` passes such values through `ENVIRON`.
- `conformance_lines` drops a row whose id is not `G1` or `C<n>`. `plan-page.py` checks every criterion id, note key, answer file name, evidence key, run id and spike id against its pattern (`fullmatch`) before it opens anything for it, and never joins a path from plan text.
- Every `plan.sh` command that opens a plan refuses it when its folder holds a symlink anywhere (`find -type l`), which also stops writes through a planted link (`spike.meta.tmp`, `criteria.tsv.tmp`, the `.tsv` appends). `plan-page.py` opens the plan folder, `notes/`, `answers/` and each spike folder with `O_DIRECTORY|O_NOFOLLOW` and each file relative to that descriptor with `O_NOFOLLOW`, so no component is followed.
- Zero-width and bidi format characters are removed with the control characters, so plan text cannot make one id or verdict look like another.

## Risks / Trade-offs

- [A native fork carries the whole conversation into the plan window, including anything sensitive that appeared in it] → Same trade-off as `/fork`. The brief mode (`--brief-only`) is available, and the page shows only plan state and notes.
- [The plan page is shared beyond the user] → It sits behind the expose login, holds only plan state and notes, and never the exec output.

- [The worst-case estimate leaves budget unused] → `--continue` with the leftover. The report shows `left=`.
- [`unshare` is unavailable (for example under AppArmor's unprivileged-userns restriction on Ubuntu 24.04)] → The log records `network: not enforced`, and the report shows it next to the spike's verdict.
- [The Cursor subagent has no guard] → It is documented. The approval still shows the exact command, and `plan.sh spike exec` still applies the timeout.
- [A spike script can still write outside the worktree] → The approval names the files and the command. The worktree lives outside the repository. The gap is documented (D5).
- [`plan.sh spike exec` runs any argv, so a spike can create a branch, a tag or a commit in the shared repository (review F4)] → where Landlock works git is read-only inside an exec (security round 4: a writable reflog dir let an exec plant a symlink the user's next commit appended through). `spike new` still records the repository's refs in `refs.before`, and `spike done` reports every ref created, changed or deleted (by an exec without Landlock, or by another session during the spike), and a moved worktree `HEAD`, under `## Repository changes` in `result.md`, and warns on stderr. It does not undo them: the user decides. A `refs.before` that cannot be read stops `spike done` (exit 2, spike left open) instead of reporting no change.
- [A ticket's acceptance criteria are vague, so every criterion looks covered] → The independent challenge per criterion and the user's confirmation of the criteria at checkpoint 1. Derived criteria are tagged as such.
- [A plan run inside a large repository can make many runs under `.opsx/questions/`] → They are git-ignored, and the plan lists its run ids.
- [Uncommitted local edits to `install.sh` and `README.md` on main] → Land merges only the change branch. Any conflict with the working tree shows up at land time and is resolved there.

## Migration Plan

This change is purely additive. `./install.sh` installs the new skill (with `plan-page.py`) and agent, `--skip-plan` opts out, and uninstall removes them; the published plan pages are kept, like `/explain`'s. Existing skills, `fork.sh` and `expose.sh` included, are unchanged, apart from one row in `reference.md`.

## Open Questions

- Should a later version offer `--spike-in dev` to run spikes in the `opsx dev` container? This is deferred, and the `spike exec` interface would not change.
