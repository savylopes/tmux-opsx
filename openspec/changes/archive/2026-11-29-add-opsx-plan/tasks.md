## 1. plan.sh: plans, names, budget

- [x] 1.1 Create `skills/opsx-plan/plan.sh` (bash, `set -euo pipefail`, `--help`, `--repo <dir>` defaulting to the git top level) with:
  - `new`: name validation `[A-Za-z0-9-]{1,30}` (exit 2), `-2`/`-3` suffixes for another source, refusal naming `--continue` for the same source, `meta` with source, budget, rounds and max-spikes, the nine-heading skeleton `.opsx/plans/<name>.md`, and the `.opsx/plans/` line added to `.gitignore` once;
  - `status`.

  Verify with the new `tests/test-plan.sh` cases "New plan", "Unsafe name refused", "Other source gets a suffix", "Same source again" and "Skeleton sections".
- [x] 1.2 Add:
  - `link` (refuses a run id with no `.opsx/questions/<id>/`);
  - `charge`;
  - `budget`, which recomputes `used` from each linked run's `questions.sh status` (question `subagents=` + `coverage subagents=`), charges and the spikes created (an aborted spike included);
  - `estimate settle|challenge` (`3*N*R`, `2*N`);
  - `fits`;
  - `uncovered`;
  - `continue --budget N` (adds to the budget, prints and clears the not-covered items, exit non-zero for a missing plan).

  Verify with test cases that build a real linked run through `questions.sh run new` and `record`: "Used sums linked runs and spikes", "Estimate", "Run over budget is refused", "Not covered listed", "Budget grows", "Missing plan" and "Unknown run refused".
- [x] 1.3 Add `answer <plan> <item-id>`:
  - stdin capped at 1 MiB and sanitized like `questions.sh input save`;
  - item id `[A-Za-z0-9-]{1,20}`, exit 2 otherwise;
  - writes `answers/<id>.md` and prints the path.

  Verify with "Answer saved as a file" (including the `questions.sh cite --` call) and "Unsafe item id refused".

## 2. plan.sh: criteria, conformance, ready gate

- [x] 2.1 Add:
  - `criterion add <plan> G1|C<n> <source>` (text on stdin, exit 2 for other ids);
  - `cover <plan> <crit> <item> covered|partial`;
  - `attack <plan> <crit> weakened|invalidated`;
  - `conformance`, which prints `<crit> covered|partial|missing items=<ids|-> <text>` by the spec rules.

  Verify with "Criteria stored", "Bad criterion id", "Matrix from cover records" and "Invalidated criterion".
- [x] 2.2 Add:
  - `scope <plan> <item> in|out <reason>`, with `out` items listed by `status` under found out of scope;
  - `accept <plan> <crit>` (reason on stdin, saved like `answer` but as `answers/<crit>.accept.md`, apart from the item answers);
  - `ready` (exit 0 only with `G1` present and not invalidated, and every `C` criterion covered, accepted or out of scope, else exit 1 printing each blocking criterion).

  Verify with "Out-of-scope item set aside", "Missing criterion blocks" and "Accepted criterion passes".

## 3. Spikes: worktree lifecycle, exec, guard

- [x] 3.1 Add `spike new <plan> <id> [--network] [--timeout S]`:
  - default timeout 120, at most 600;
  - `git worktree add --detach` of `HEAD` under `${XDG_STATE_HOME:-~/.local/state}/tmux-opsx/spikes/<project>-<plan>-<id>/`;
  - refused at the plan's `max-spikes`.

  Add `spike done <plan> <id> --verdict confirmed|refuted|inconclusive`, which:
  - copies added/changed files (from `git status --porcelain` in the worktree, untracked included) and the exec log to `.opsx/plans/<plan>/spikes/<id>/`;
  - writes `result.md` (verdict, each exec's command and exit code);
  - runs `git worktree remove --force` and `git worktree prune`.

  Add `spike abort`. Verify with "Spike round trip" (branches and log unchanged) and "Spike cap" in a scratch repo with a scratch `XDG_STATE_HOME`.
- [x] 3.2 Add `spike exec <plan> <id> -- <argv...>`:
  - runs the argv without a shell (`cd` into the worktree, `timeout`), appends the command, exit code and output (capped at 64 KiB) to the exec log, and exits with the command's code or 124;
  - without `--network`, runs it inside `unshare --user --net` when the probe with the same flags works and logs `network: off`; otherwise logs `network: not enforced` (the other layers: task 7.1).

  Verify with "Timeout" and "Network state recorded".
- [x] 3.3 Create `skills/opsx-plan/spike-guard.sh` (`PreToolUse` JSON on stdin, modelled on `skills/opsx-pr/monitor-guard.sh`):
  - allow `Read`/`Glob`/`Grep`;
  - allow `Write`/`Edit` only when `realpath -m` of `file_path` is under the spikes state directory, inside a directory that holds a `.git` file whose gitdir lies in the session repository's common git dir, never the `.git` file itself;
  - allow `Bash` only for `<installed plan.sh path> spike exec <plan> <id> -- …`, with none of `;&|` backtick `$<>(){}[]*?~!` or a line break;
  - deny everything else with a reason, and deny unparseable input.

  Verify with "Write outside the worktree denied", "Write inside the worktree allowed" and "Other Bash denied" by piping hook JSON into the script.
- [x] 3.4 Run `shellcheck skills/opsx-plan/*.sh`. Verify that it is clean.

## 4. ops-spike agent

- [x] 4.1 Write `agents/opsx-spike.md`:
  - frontmatter: `name: "ops-spike"`, tools `[Read, Glob, Grep, Write, Edit, Bash]`, `model: inherit`, a `PreToolUse` hook on `Write|Edit|Bash` running `$HOME/.claude/skills/opsx-plan/spike-guard.sh`;
  - body: works only in the brief's worktree, shell only via the brief's `plan.sh spike exec`, a pipeline goes in a script file, no commit/push/unnamed install/unapproved network, and the result format `VERDICT: confirmed|refuted|inconclusive` followed by the files and exit codes.

  Verify with the "Agent definition" and "Verdict line documented" checks in `tests/test-plan.sh`.
- [x] 4.2 Add `claude.spike = sonnet`, `agent.spike = inherit` and `opencode.spike = inherit` to `agents/models.conf`, with a comment that `spike` has no `--<agent>-model` flag, like `pr-monitor`. Verify that `tests/test-agent-models.sh` still passes and that `opsx-window.sh models` output is unchanged for the five run agents.

## 5. Skill and reference

- [x] 5.1 Add the `plan` row (kinds `open`, `decision`) to the coverage mode table in `skills/opsx-questions/reference.md`, and name `/opsx-plan` in its opening line as a user of the reference. Verify with "Plan row in the reference", and confirm that `tests/test-questions.sh` still passes. (Qualified: 2 checks fail, "coverage mode kinds agree ... (review F2)" and "spec: coverage writes nothing outside .opsx/questions/ ... (review F4)". They read files under the archived `openspec/changes/add-opsx-questions/` and fail the same way on `main`, so this change did not cause them. Every other check passes.)
- [x] 5.2 Write `skills/opsx-plan/SKILL.md` (frontmatter `name: opsx-plan`, a description with triggers, `trigger: /opsx-plan`):
  - usage and defaults, and the helper lookup for `plan.sh`, `questions.sh` and `opsx-task.sh` across the six skill roots;
  - the window rule (since section 8: its own window by default, `--here` inline);
  - the steps in spec order:
    - framing with criteria (`G1`, `C<n>`, `[derived criterion]`) and the naming via `opsx-task.sh find`/`name`;
    - the `plan` coverage check, charged with `plan.sh charge`, and later runs created with coverage counts 0;
    - checkpoint 1 with `plan.sh estimate`;
    - research in batches of at most 6, with `link` and `fits` before each run and the downsizing order of design D3;
    - the spike approval and lifecycle, Codex/Gemini doing spikes in the parent;
    - derived rounds with `derived:<round>` and the three stop conditions;
    - the conformance check (cover, scope, one challenge-A run over the criteria, `attack`);
    - checkpoint 2 with buttons and `answer`/`accept`;
    - the plan file content;
    - the ready gate and the report;
    - `--continue`;
  - the write rule.

  Verify with the SKILL.md checks in `tests/test-plan.sh`: "Usage and defaults documented", "No window is created" (since section 8: "Window documented"), "Steps in order", "Framing documented", "Nothing runs before confirmation", "Engine reuse documented", "Follow-up rule documented", "Stop conditions documented", "Derived criteria documented", "Conformance documented", "Gate documented", "Residue documented", "Approval documented", "Content documented", "Write rule documented" and "Report documented".

## 6. Install, uninstall, docs

- [x] 6.1 `install.sh`:
  - an `install_plan_skill` over `questions_skill_roots` (`SKILL.md`, and `plan.sh`, `spike-guard.sh` and `spike-sandbox.py` made executable);
  - `ops-spike` via `install_claude_agent`, with the guard path and the `claude.spike` model, and with the awk guard pattern widened to `(monitor|webfetch|spike)-guard\.sh`;
  - `install_cursor_agent` without readonly;
  - a new `spike` mode for `install_opencode_agent` (edit ask, task deny, bash `"*": deny` plus `"<plan.sh> spike exec*": allow`);
  - nothing for Codex or Gemini;
  - `--skip-plan` (help text and header comment);
  - uninstall removal of the skill folders and the agent files, keeping `.opsx/plans/` and the spikes state.

  Verify in a scratch HOME with "Installed for Claude and Cursor", "OpenCode permissions", "Install", "Skip flag" and "Uninstall".
- [x] 6.2 Update `README.md`:
  - an overview tree line for `/opsx-plan` and `ops-spike`;
  - an install table row;
  - `--skip-plan` in the flags list;
  - a "Planning before a proposal" section: the flow, the budget and `--continue`, spikes with their isolation layers and the Cursor and `bash script.sh` gaps, the conformance check and the ready gate, and the files under `.opsx/plans/`;
  - the uninstall paragraph naming what is kept.

  Verify with "README entries".
- [x] 6.3 Run `bash tests/test-plan.sh`, `bash tests/test-questions.sh`, `bash tests/test-agent-models.sh` and `openspec validate add-opsx-plan --strict`. Verify that all of them pass. (Qualified: `tests/test-questions.sh` has 2 failures that also occur on `main`, from the archived `add-opsx-questions` change; see 5.1. The other three pass.)

## 7. Spike confinement (security round)

- [x] 7.1 `skills/opsx-plan/spike-sandbox.py` (Landlock read-only filesystem except the worktree and scratch dir, git read-only (7.5); seccomp allowing `socket()` only for `AF_INET`/`AF_INET6` (security round 5; was `socket(AF_UNIX)` denied) and blocking `io_uring_setup` and foreign ABIs; inherited fds closed; exit 125 when a requested layer fails) and `spike exec` running `timeout` → `unshare --user [--net] --pid --fork --kill-child` → `env -i` → the sandbox, each layer probed with its exact flags and logged per exec (`isolation: full|partial (...)`), the timeout and network re-checked on read. Verify with "Exec cannot rewrite its spike meta", "Environment scrubbed", "No host Unix socket from a spike" (private `tmux -L` server), "No process outlives the exec", "Isolation recorded per exec" and "Changed spike meta refused".
- [x] 7.2 `plan.sh` refuses every command inside an exec (`OPSX_SPIKE_EXEC`, or an unmapped user namespace). Verify with "Nested spike new refused", also with the marker removed.
- [x] 7.3 The worktree `.git` file is checked against the gitdir recorded at `spike new`; `spike done` runs git with `GIT_DIR`/`GIT_COMMON_DIR` from `spike.meta`; `done`/`abort` remove the worktree by path; `abort` closes a spike whose worktree lost its `.git` file. Copy caps of 2000 files or 20 MiB in total. Guard writes limited to the session repository's spike worktrees. OpenCode `edit: ask`. Verify with the matching `tests/test-plan.sh` cases, "Total cap" and "Write into another repository's spike worktree denied".
- [x] 7.4 Exec without a controlling terminal (`setsid`), the sandbox as PID 1 (forwards TERM), no PID namespace without it; `spike done` runs git confined (`--ignore-submodules=all`, `GIT_OPTIONAL_LOCKS=0`); the checkout of a worktree from `<spikes root>/<worktree>.repo`. Verify with "Planted filter does not run" and the tty, commondir and fallback cases in `tests/test-plan.sh`.
- [x] 7.5 Git read-only to an exec: objects, and since security round 4 also refs, reflogs and the worktree's git dir (no symlink planted for the user's git to write through; `git branch` fails inside a spike, ref changes from elsewhere are still reported); the Claude Code hook command, since 7.7 `test "$(bash <guard>)" = allow || exit 2` (fails closed when the guard cannot run, is emptied or cut short); `spike done` unlocks the worktree before pruning; `network: on (approved; spike.meta not protected ...)` without the filesystem layer. Verify with "Exec cannot delete git objects or commit" and "Installed spike hook fails closed".
- [x] 7.6 README "Gaps", design D5 and the spec delta describe what is enforced and what is not.
- [x] 7.7 Security and review round 3: below Landlock ABI 3 the filesystem is logged `partial (landlock ABI <n> lacks truncate)` (an `O_TRUNC` open truncates there; seccomp still denies `truncate(2)` as hardening); the hook command `test "$(bash <guard>)" = allow || exit 2` (an emptied or cut-short guard blocks); of `/dev` only `null`, `zero`, `full`, `random`, `urandom` and the output capture file can be opened (no host ptys; `> /dev/stdout` works); modes of the spike's state files restored after each exec, an exec that cannot be logged refused or failed loudly; xattr changes fail; 1 GiB per file; `plan.sh spike probe` shown at the approval; `enforced:` lines in a stable order. Verify with the "security round 3" cases in `tests/test-plan.sh`.
- [x] 7.8 Security and review round 5: sockets by allowlist (`socket()` only for `AF_INET`/`AF_INET6`, `socketpair()` only for `AF_UNIX` `SOCK_STREAM`; logged `sockets: inet only`), so `AF_VSOCK` cannot reach host vsock services; `spike exec` records and restores the exact modes of the state files, the checkout chain, the checkout's `.git`, the directories above the checkout and the spikes root and its parents (`NOT restored` when it cannot); the scratch dir removed before the log is written, a leftover flagged, the exit code unchanged by the cleanup; `spike done` reads `refs.before` before copying; `spike new` lists the refs before creating anything. Verify with the S5-F1..F3, S4-F3 and R-F2/R-F3 cases in `tests/test-plan.sh`.

## 8. Own window by default, `--here`, plan page (user requirements)

- [x] 8.1 `plan.sh name <name> --source <s>`: prints the name `new` would give with `new`, or `<name> exists` for the same source; writes nothing. Verify with "Name previewed".
- [x] 8.2 `plan.sh window <plan> [--open [--cli c] [--model m] [--parent-model m] [--brief-only]] < brief`:
  - exits 3, naming `--here`, without `$TMUX` (also recovered from the process chain, as `fork.sh` does) or without a `tmux` binary;
  - looks up a live window by `@opsx_plan` and `@opsx_plan_repo`, selects it and prints `reused` (`here` from inside it), and exits 1 with nothing found and no `--open`;
  - with `--open`, runs `fork.sh open --window --write --cwd <checkout>`, renames the window `plan-<plan>` and tags it.

  Verify on a private `tmux -L` server with a fake agent CLI: "Window opened by default", "Existing window reused", "No tmux and no here refused", and a `fork.sh` failure reported (not exit 1 or 3).
- [x] 8.3 `plan.sh note <plan> <key>` (stdin, sanitized; keys `summary|scope-in|scope-out|risks|G1|C<n>|<run>:<qid>|spike:<id>`, exit 2 for others) and `plan.sh evidence <plan> <run>:<qid> <path> <line> <excerpt>` (recorded in `evidence.tsv` only when `questions.sh cite` accepts it). Verify with "Evidence must cite".
- [x] 8.4 `skills/opsx-plan/plan-page.py` (run with `python3 -I`) and `plan.sh page <plan>`:
  - the nine sections, every value HTML-escaped, Markdown subset for notes, a CSP meta tag, a viewport;
  - spike result pages `spikes/<id>.html`;
  - the plan's folder rebuilt in a temp dir and swapped in, and the index rebuilt from each folder's `.meta`;
  - `expose.sh up --dir <pages dir> --name plans --project <project> --hide '*.sha256' --csp <policy>` and the URL as the last line, or `# local only` and the file path.

  Verify with "Page sections in order", "Page has every item", "Hostile text escaped", "No stale files", "Published through expose", "Local only without expose" and "Here works without tmux".
- [x] 8.7 `/explain`'s design (user requirement): `plan-page.py` reads the fonts link, `<style>` and reload script from the `<!-- explain-page-template -->` block of `skills/explain/SKILL.md`. Plan content maps onto hero, key cards, pill tables, callouts, `dl.terms` and the footer, with `data-label` labels. The index uses the same design. The CSP is `EXPLAIN_CSP` without Mermaid (`plan-page.py csp`). `install.sh` copies the template block into every `opsx-plan` folder as `page-template.md` (also with `--skip-explain`); `plan.sh` uses it, else `../explain/SKILL.md`. Verify with "Same design as explain", "Hostile text escaped" and "Page without explain's template" (an install with `--skip-explain`).
- [x] 8.5 SKILL.md: usage with `--here` (and the internal `--name`), "Runs in its own window" with the window steps, the second-call and `--continue` rules, `--here` without tmux and the refusal, `plan.sh note`/`evidence`/`page` at both checkpoints and the end, and the page URL in the report. Update the README section and table, the `install.sh` file list (`plan-page.py`) and the header comment. Verify with "Window documented", "Second call documented", "Page regeneration documented", "Report documented" and "Install".
- [x] 8.8 Review and security round: criterion text and every user value reach awk through `ENVIRON`, never `-v`; `conformance_lines` and `plan-page.py` check every id and key against its pattern before opening a file; every command refuses a plan folder holding a symlink and `plan-page.py` opens folders with `O_DIRECTORY|O_NOFOLLOW` and files by descriptor; an unreadable linked run is marked on the page instead of stopping it (SKILL.md says what to do); `evidence` refuses an unknown `<qid>`; bidi and zero-width characters are removed; `.meta` records the checkout and `page` notes a replaced page from another checkout. Verify with "Criterion text cannot forge rows", "Symlinked plan files refused" and "Failing linked run".
- [x] 8.6 Run `bash tests/test-plan.sh`, `bash tests/test-fork.sh`, `bash tests/test-explain.sh`, `shellcheck skills/opsx-plan/*.sh` and `openspec validate add-opsx-plan --strict`.

## Workflow follow-up

- Land with `/opsx-run add-opsx-plan land`, then run `./install.sh`.
