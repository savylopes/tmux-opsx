# diff-coverage Specification

## Purpose

TBD - created by archiving change add-efficiency-coverage-gates. Update Purpose after archive.

## Requirements

### Requirement: Coverage config file
Coverage SHALL be configured in the optional `.opsx/coverage.yaml`, as flat `key: value` lines with `#` comments:
- `command`: the command that writes the report;
- `report`: the report path;
- `format`: one of `lcov`, `cobertura` or `go`;
- `min`: 0-100, default 80;
- `exclude`: a glob, which may repeat.

An unknown key SHALL produce a warning. A missing `command`, `report` or `format`, or an invalid `min`, SHALL exit 2 with the key named.

#### Scenario: Invalid minimum
- **WHEN** `.opsx/coverage.yaml` has `min: 120` and `opsx-coverage.sh` runs
- **THEN** it exits 2 and the message names `min`

### Requirement: Not configured is not a failure
`opsx-coverage.sh` SHALL exit 77 with a one-line reason when `.opsx/coverage.yaml` is missing, when the coverage command fails, when the report has no file of the change, or when no changed line is executable.

#### Scenario: No config
- **WHEN** a scratch repo has no `.opsx/coverage.yaml` and `opsx-coverage.sh` runs
- **THEN** it exits 77 and prints that coverage is not configured

### Requirement: Command runs in the project's toolchain
`opsx-coverage.sh` SHALL run `command` through `opsx dev` when `.opsx/dev.yaml` exists, and otherwise with `sh -c` in the repository root.

#### Scenario: Host run
- **WHEN** there is no `.opsx/dev.yaml` and `command` is a script that writes a fixture report
- **THEN** the script ran in the repository root and its report was read

### Requirement: Coverage of changed lines
`opsx-coverage.sh [--base <ref>]` SHALL count only the lines added or modified between the merge base of `<ref>` (default `main`, else `master`) and `HEAD`, in files not matched by `exclude`, that the report lists as executable. It SHALL print `coverage: <covered>/<executable> changed lines (<pct>%), min <min>`, followed by one `uncovered <file>:<a>-<b>` line per range of uncovered changed lines.

#### Scenario: Partly covered change
- **WHEN** a branch adds 10 executable lines to `src/a.js` and the lcov report marks 6 of them hit
- **THEN** the summary reads `coverage: 6/10 changed lines (60%), min 80` and the 4 missed lines appear as `uncovered src/a.js:` ranges

#### Scenario: Unchanged lines ignored
- **WHEN** the report shows uncovered lines only in files the branch did not change
- **THEN** those lines do not appear in the output and do not lower the percentage

#### Scenario: Excluded files ignored
- **WHEN** `exclude: src/generated/*` is set and the branch changes only files under `src/generated/`
- **THEN** the script exits 77 because no changed line counts

### Requirement: Report formats
`opsx-coverage.sh` SHALL read lcov (`SF:` and `DA:` lines), Cobertura XML (`filename`, line `number` and `hits`) and Go cover profiles (each block's line range and count). It SHALL normalize report paths to paths relative to the repository root.

#### Scenario: Cobertura report
- **WHEN** `format: cobertura` and a Cobertura fixture lists `pkg/mod.py` line 12 with `hits="0"`, and the branch changed that line
- **THEN** the output contains `uncovered pkg/mod.py:12-12`

#### Scenario: Go profile
- **WHEN** `format: go` and a Go profile has the block `x/y.go:5.2,8.3 3 0` over lines the branch changed
- **THEN** lines 5-8 count as uncovered

#### Scenario: Absolute paths
- **WHEN** an lcov report names files by absolute paths under the repository root
- **THEN** they match the changed files

### Requirement: Threshold exit codes
`opsx-coverage.sh` SHALL exit 0 when the percentage is at least `min` and 1 when it is below. With `--json`, it SHALL print the counts, the percentage, the minimum and the uncovered ranges as one JSON object.

#### Scenario: Below minimum
- **WHEN** the changed-line coverage is 60% and `min` is 80
- **THEN** the script exits 1

#### Scenario: At minimum
- **WHEN** the changed-line coverage is 80% and `min` is 80
- **THEN** the script exits 0
