## ADDED Requirements

### Requirement: Coverage config detection
When `.opsx/coverage.yaml` is missing, `opsx init` SHALL write it for a detected coverage tool (vitest or jest in `package.json`, pytest in `pyproject.toml` or `requirements*.txt`, or Go through `go.mod`), print what it wrote, and never overwrite an existing file. With no tool detected, it SHALL write no file and print a hint naming `.opsx/coverage.yaml`.

#### Scenario: Vitest repo
- **WHEN** `package.json` lists `vitest` in `devDependencies` and `opsx init` runs
- **THEN** `.opsx/coverage.yaml` has `command: npx vitest run --coverage --coverage.reporter=lcov`, `report: coverage/lcov.info` and `format: lcov`

#### Scenario: Go repo coverage
- **WHEN** the repo has `go.mod` and `opsx init` runs
- **THEN** `.opsx/coverage.yaml` has `format: go` and `report: coverage.out`

#### Scenario: Pytest repo
- **WHEN** `pyproject.toml` lists `pytest` and `opsx init` runs
- **THEN** `.opsx/coverage.yaml` has `command: pytest --cov --cov-report=xml`, `report: coverage.xml` and `format: cobertura`

#### Scenario: Jest repo
- **WHEN** `package.json` lists `jest` and not `vitest`, and `opsx init` runs
- **THEN** `.opsx/coverage.yaml` has `command: npx jest --coverage --coverageReporters=lcov` and `report: coverage/lcov.info`

#### Scenario: No coverage tool
- **WHEN** the repo has no detected coverage tool and `opsx init` runs
- **THEN** no `.opsx/coverage.yaml` exists and the output mentions `.opsx/coverage.yaml`

#### Scenario: Existing file kept
- **WHEN** `.opsx/coverage.yaml` already exists with `min: 90` and `opsx init` runs
- **THEN** the file is unchanged

## MODIFIED Requirements

### Requirement: Force one step
`opsx init --force <step>` SHALL regenerate that step's file, for `<step>` one of `config`, `dev` and `coverage`. Any other value SHALL be rejected with a non-zero exit before anything is written.

#### Scenario: Regenerate dev.yaml
- **WHEN** `.opsx/dev.yaml` contains `image: custom:1` in a Go repo and `opsx init --force dev` runs
- **THEN** `.opsx/dev.yaml` contains `image: golang:1.22`

#### Scenario: Bad step
- **WHEN** `opsx init --force everything` runs
- **THEN** it exits non-zero and no file is created

#### Scenario: Regenerate coverage.yaml
- **WHEN** `.opsx/coverage.yaml` contains `min: 90` in a Go repo and `opsx init --force coverage` runs
- **THEN** `.opsx/coverage.yaml` has `format: go` and no `min: 90` line
