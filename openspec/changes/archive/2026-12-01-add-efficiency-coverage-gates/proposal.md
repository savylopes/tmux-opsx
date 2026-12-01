# Proposal

## Why

The `apply --validate` loop checks that a change does what its specs say and is secure, but nothing looks at performance or at whether the new code is tested.
- ops-reviewer touches complexity only as maintainability ("complexity vs design intent"). It has no efficiency check, so an N+1 query, a subprocess per line, or a nested scan over unbounded input passes review.
- ops-eval checks pass or fail, never timing, so a performance requirement in a spec cannot be verified.
- Nobody measures whether the lines a change adds are covered by tests: ops-reviewer runs the tests but does not check coverage.

A separate planning subagent that targets "the lowest possible Big-O" was considered and rejected. `design.md` is already the plan, and Big-O read from code by an LLM is unreliable. What actually slows these projects down are I/O-shaped patterns that Big-O does not show. So performance is validated after apply: reviewed where the patterns appear, and measured where a spec states a budget.

## What Changes

- **Efficiency check in ops-reviewer.** A new step in "What to check" covers the changed code:
  - flag these patterns on paths whose input is not bounded by a small constant: a query or network call inside a loop (N+1), a subprocess spawned per item in shell loops, a nested scan over unbounded input, loading a whole file, table or response into memory when streaming fits, and repeated work that could be done once;
  - check the code against any input size or budget that `design.md` or a spec states.

  Severity: P1 when the path is one the design or a spec marks as hot or budgeted, P2 otherwise. No finding for small, bounded inputs.
- **Performance budgets measured by ops-eval.** When a spec scenario states a measurable budget (time or memory at a stated input size), ops-eval writes a check that runs the scenario at the stated size and at 10 times that size. The check fails when the stated budget is exceeded, or when the time ratio between the two sizes shows growth worse than the scenario allows (default: more than 20× for 10× the input, which catches quadratic behaviour). Without a stated budget, ops-eval writes no timing check.
- **Diff coverage, measured by a script and gated by ops-reviewer.**
  - New `skills/opsx-run/opsx-coverage.sh`. It runs the project's coverage command, reads the report (lcov, Cobertura XML, or a Go cover profile), and computes the coverage of the lines the change added or modified against its base. It prints a summary line, each uncovered changed line range, and exit 0 (meets the minimum), 1 (below the minimum) or 77 (not configured or not measurable).
  - The configuration lives in a new optional file `.opsx/coverage.yaml`: `command`, `report`, `format` (`lcov|cobertura|go`), `min` (default 80) and `exclude` globs. A separate file keeps coverage working without the Docker dev container. When `.opsx/dev.yaml` exists, the command runs through `opsx dev`, else on the host.
  - ops-reviewer runs it in the tests step. Below the minimum is a P1 finding that lists the uncovered changed lines. When coverage is not configured, it adds one P3 note saying so, and nothing else.
- **`opsx init` writes `.opsx/coverage.yaml`** when it detects a stack with a standard coverage tool. It never overwrites an existing file.
  - Node with `vitest` or `jest` in `package.json`: `npx vitest run --coverage --coverage.reporter=lcov` or `npx jest --coverage --coverageReporters=lcov`, report `coverage/lcov.info`.
  - Python with `pytest`: `pytest --cov --cov-report=xml`, report `coverage.xml`, format `cobertura`.
  - Go: `go test -coverprofile=coverage.out ./...`, format `go`.
  - With nothing detected, it prints a hint.
- **README.** A "Quality gates" note describes the efficiency check, budgets in specs, and diff coverage. It explains how to state a budget in a spec scenario, and how to write `.opsx/coverage.yaml` by hand (for example with `kcov` for bash).

## Capabilities

### New Capabilities

- `diff-coverage`: `.opsx/coverage.yaml` and `opsx-coverage.sh` (run, parse, diff, threshold, exit codes).

### Modified Capabilities

- `ops-reviewer`: efficiency check and coverage gate added to the review.
- `ops-eval`: checks for stated performance budgets.
- `project-init`: `opsx init` writes `.opsx/coverage.yaml` for detected stacks.

## Impact

- `agents/opsx-reviewer.md`, `agents/opsx-eval.md` (instructions only, converted per CLI by `install.sh` as today).
- `skills/opsx-run/opsx-coverage.sh` (new, installed with `opsx-run`); `skills/opsx-init/opsx-init.sh`; the README; the generated `skills/opsx-guide/reference.md`.
- `tests/test-coverage.sh` (new, with lcov, Cobertura and Go fixtures in scratch repos); `tests/test-init.sh` cases.
- Projects without `.opsx/coverage.yaml` see only one P3 note in reviews. Nothing fails because coverage is missing.
