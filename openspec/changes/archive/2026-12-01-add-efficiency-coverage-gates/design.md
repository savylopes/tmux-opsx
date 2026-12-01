# Design

## Context

See proposal.md for why.
- `agents/opsx-reviewer.md` "What to check" has seven steps. Step 4 runs the smallest relevant test suite; step 5 mentions complexity as maintainability.
- `agents/opsx-eval.md` writes one check per spec scenario under `evals/` and runs them with `opsx-eval.sh`. Exit 77 means unverifiable.
- `.opsx/dev.yaml` holds the toolchain image for the Docker dev container. When it exists, every toolchain command goes through `opsx dev`.
- `opsx init` already detects Go, Python and Node.

## Goals / Non-Goals

**Goals**
- Catch the slow patterns that matter in review, and measure performance only where a spec states a budget.
- Coverage of the changed lines, computed by a script rather than by an LLM, with a configurable minimum.
- Nothing fails or gets noisier in projects that configure neither.

**Non-Goals**
- A planning subagent before apply, or Big-O targets for every change.
- Whole-project coverage targets or trend tracking.
- Coverage for bash out of the box: kcov is not installed by tmux-opsx.
- Changing OpenSpec's own templates. Budgets are written in spec scenarios by convention, and the README says how.

## Decisions

### D1. Validate after apply; no planner subagent
`design.md` is the plan. A planner would add a third copy of the intent, and a handoff that loses detail. Performance is judged on real code: patterns in review (D2), and measurements in eval where a budget exists (D3). *Rejected:* a pre-apply planner with a "minimal Big-O" target. Its asymptotic reasoning is unreliable across library boundaries, and it optimizes small, bounded inputs at the cost of readability.

### D2. Efficiency as a review step, not a new gate
A new step 6, "Efficiency", sits in ops-reviewer between the maintainability step and the regression step. It lists the patterns in the proposal, says when each is a finding (unbounded input only), and sets the severity rule (P1 on paths that design.md or a spec marks as hot or budgeted, P2 otherwise). It costs no extra subagent per round, and review fixes already loop through ops-applier. *Rejected:* an ops-perf gate. That would mean one more subagent in every round, for a check that needs the same diff the reviewer already reads.

### D3. Budgets measured at n and 10n
ops-eval treats a scenario as budgeted when it states a size and a limit, for example "WHEN 10,000 rows are listed, THEN the response takes under 300 ms". The check:
1. builds the input at n and at 10n;
2. times each run as the median of 3;
3. fails when the stated limit is exceeded at n, or when t(10n)/t(n) is greater than the scenario's allowed ratio (default 20).

Below a timing-noise floor (t(n) < 50 ms), the ratio is not judged, and only the stated limit applies. A check that cannot build the input exits 77 with the reason. Checks run as L2, without an agent.

### D4. Diff coverage from a script and a config file
`opsx-coverage.sh [--base <ref>] [--root <dir>] [--json]`:
1. reads `.opsx/coverage.yaml` (flat `key: value` lines, like `dev.yaml`). The keys are `command`, `report`, `format`, `min` (0-100, default 80), and `exclude` (repeatable glob). Exit 77 when the file is missing.
2. runs `command` through `opsx dev` when `.opsx/dev.yaml` exists, else with `sh -c` in the root. Exit 77 with the command's tail when it fails, so coverage never hides a test failure the review already reports.
3. finds the changed lines with `git diff -U0 <base>...HEAD`. The base defaults to the merge base with `main`, else `master`. Only added or modified lines in files that are not excluded count.
4. parses the report:
   - lcov: `SF:`, `DA:<line>,<hits>`;
   - Cobertura: `class filename`, `line number hits`;
   - Go: `file:start.col,end.col stmts count`, where block ranges are expanded to lines.

   Paths are made relative to the root.
5. counts only changed lines the report knows as executable, so blank lines and comments do not count. It prints `coverage: <covered>/<executable> changed lines (<pct>%), min <min>`, then `uncovered <file>:<a>-<b>` lines.
6. exits 0 at or above `min`, 1 below it, and 77 when no changed line is executable.

Python's `xml.etree` parses Cobertura (`python3 -I`, already needed elsewhere). lcov and Go are parsed in awk. *Rejected:* `.opsx/dev.yaml` keys, because a `dev.yaml` switches every toolchain command into Docker, and coverage must work without that. *Rejected:* `diff-cover` or another external tool, which would be a new dependency for a small amount of code.

### D5. Reviewer uses the script; severity
ops-reviewer step 4 runs `opsx-coverage.sh --base <target>` in the change worktree, after the tests:
- exit 1 → a P1 finding with the summary and the uncovered ranges;
- exit 77 → one P3 note ("coverage not configured", or the reason);
- exit 0 → the summary line in the report.

The P1 makes the validate loop send ops-applier to add tests, which is the point. The applier must not lower `min` or add `exclude` entries to pass. The reviewer flags a change to `.opsx/coverage.yaml` in the diff as P1 unless `design.md` explains it.

### D6. opsx init detection
`opsx init` adds a coverage step after the toolchain step. It writes `.opsx/coverage.yaml` only when the file is missing and a known tool is detected (vitest, jest, pytest, Go), then prints what it wrote. `--force coverage` rewrites it, following the existing `--force <step>` pattern.

## Risks / Trade-offs

- [Timing checks are flaky on a busy host.] → Median of 3, a noise floor, ratio-based growth, and only for scenarios that state a budget.
- [Coverage commands can be slow.] → The command runs only in ops-reviewer, once per review round, in the same pass as the tests. Projects opt in through the config file.
- [Line coverage in diff mode can be gamed by trivial tests.] → The reviewer's test-quality judgement stays. Coverage is a floor, not proof.
- [Report paths that do not match the repo, such as absolute paths from a container.] → Paths are normalized against the root and the dev container's mount path, which is the same path. A report with no matching file exits 77 with that reason.

## Migration Plan

Rerun `./install.sh`, which reinstalls the agents and `opsx-coverage.sh`. Existing projects keep working unchanged. Run `opsx init` (or write `.opsx/coverage.yaml` by hand) to opt into coverage.
