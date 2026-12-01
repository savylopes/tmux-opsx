## ADDED Requirements

### Requirement: ops-reviewer checks efficiency
ops-reviewer SHALL include an efficiency step in its review of the changed code. On paths whose input is not bounded by a small constant, it SHALL flag:
- a query or network call inside a loop;
- a subprocess spawned per item in a shell loop;
- a nested scan over unbounded input;
- loading a whole file, table or response into memory where streaming fits;
- repeated work that could be done once.

Small bounded inputs SHALL produce no efficiency finding.

#### Scenario: Efficiency step documented
- **WHEN** `agents/opsx-reviewer.md` is read
- **THEN** its "What to check" list has an efficiency step naming the five patterns and the unbounded-input condition

### Requirement: Efficiency findings follow stated budgets
ops-reviewer SHALL check the changed code against any input size or budget that `design.md` or a spec states. An efficiency finding SHALL be P1 on a path that `design.md` or a spec marks as hot or budgeted, and P2 otherwise.

#### Scenario: Severity rule documented
- **WHEN** `agents/opsx-reviewer.md` is read
- **THEN** the efficiency step checks stated budgets and gives P1 for hot or budgeted paths and P2 otherwise

### Requirement: ops-reviewer gates diff coverage
After running the tests, ops-reviewer SHALL run `opsx-coverage.sh --base <target>` in the change worktree:
- exit 1 SHALL be a P1 finding that quotes the summary and the uncovered ranges;
- exit 77 SHALL be one P3 note with the reason;
- exit 0 SHALL put the summary line in the report.

A change to `.opsx/coverage.yaml` in the diff that lowers `min` or adds `exclude` entries SHALL be a P1 finding unless `design.md` explains it.

#### Scenario: Coverage gate documented
- **WHEN** `agents/opsx-reviewer.md` is read
- **THEN** its tests step runs `opsx-coverage.sh`, maps exit 1 to P1, exit 77 to a P3 note and exit 0 to the summary line, and flags a lowered `min` or a new `exclude` as P1
