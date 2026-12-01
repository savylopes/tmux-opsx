## 1. opsx-coverage.sh

- [x] 1.1 Create `skills/opsx-run/opsx-coverage.sh` (bash, `set -euo pipefail`, `--help`, shellcheck clean). It reads `.opsx/coverage.yaml` (keys, defaults, unknown-key warning, exit 2 for missing or invalid keys, exit 77 without the file) and runs `command` through `opsx dev` or `sh -c` (exit 77 with the output tail on failure). Verify with `tests/test-coverage.sh` cases "Invalid minimum", "No config" and "Host run".
- [x] 1.2 Add the changed-line set: the merge base of `--base` (default `main`, else `master`) and `git diff -U0`, added and modified lines only, `exclude` globs applied. Add the parsers for lcov and Go (awk) and Cobertura (`python3 -I` with `xml.etree`), with path normalization to the root. Verify with "Partly covered change", "Unchanged lines ignored", "Excluded files ignored", "Cobertura report", "Go profile" and "Absolute paths", each using a fixture report in a scratch repo.
- [x] 1.3 Print the summary and the `uncovered` range lines, add `--json`, and the exit codes 0, 1 and 77. Verify with "Below minimum" and "At minimum". Install the script with the other `opsx-run` scripts in `install.sh`, and check that it lands in `~/.claude/skills/opsx-run/` in a scratch-HOME install.

## 2. Agents

- [x] 2.1 In `agents/opsx-reviewer.md`:
  - add the Efficiency step (design D2: the patterns, the unbounded-input condition, the budget check, severity);
  - extend the Tests step with the coverage gate (design D5: locate `opsx-coverage.sh` in the installed `opsx-run` skill directories as the mark snippet does, the exit-code mapping, and P1 for a lowered `min` or a new `exclude`).

  Verify with "Efficiency step documented" and "Coverage gate documented" (grep checks in `tests/test-coverage.sh`). Confirm that `install.sh` converts the agent for every CLI unchanged.
- [x] 2.2 In `agents/opsx-eval.md`, add the budgeted-scenario rule of design D3 to the check-generation instructions. Verify with "Budget checks documented".

## 3. opsx init

- [x] 3.1 In `skills/opsx-init/opsx-init.sh`, add the coverage step of design D6 (detection for vitest, jest, pytest and Go; never overwrite; the hint) and `--force coverage`. Update `--help` and `skills/opsx-init/SKILL.md`. Verify with the `tests/test-init.sh` cases "Vitest repo", "Go repo coverage", "Existing file kept", "Regenerate coverage.yaml" and the existing "Bad step".

## 4. Docs and checks

- [x] 4.1 README: add a "Quality gates" note covering the efficiency check, how to state a budget in a spec scenario (with an example), diff coverage, the `.opsx/coverage.yaml` keys, and a hand-written kcov example for bash. Add `opsx-coverage.sh` to the component overview. Regenerate `skills/opsx-guide/reference.md` with `bash skills/opsx-guide/gen-reference.sh`.
- [x] 4.2 Run `bash tests/test-coverage.sh`, `bash tests/test-init.sh`, `bash tests/test-guide.sh`, `shellcheck` on the changed scripts, and `openspec validate add-efficiency-coverage-gates --strict`.
