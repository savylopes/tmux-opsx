# Tasks

## 1. Runner script

- [x] 1.1 Create `skills/opsx-run/opsx-runner.sh` with config discovery (upward search, main-worktree fallback), the awk YAML-subset reader, and `plan`; verify `tests/test-runner.sh` plan scenarios pass
- [x] 1.2 Add `agent` (stdin brief, `--cwd`, timeout, turn cap, child-only env, alias map, log file) and credential resolution (env, keychain, secret-tool, literal rejected); verify the agent, environment and credential scenarios pass
- [x] 1.3 Add `doctor` and `doctor --ping`; verify the doctor scenarios pass and the secret never appears in output

## 2. Wiring

- [x] 2.1 Dispatch `opsx runner` in `bin/opsx` and install `opsx-runner.sh` in `install.sh` (all opsx-run dirs, executable); verify the install scenario in a scratch HOME
- [x] 2.2 Document the runner step and `<RUNNER block>` in `skills/opsx-run/SKILL.md`; verify the SKILL.md scenario passes
- [x] 2.3 Add the config reference and component row to `README.md` and the runner to the `openspec/config.yaml` context; verify `openspec validate external-agent-runner --strict` passes and a config with `opsx.runner` is still accepted by `openspec list`

## 3. Verification

- [ ] 3.1 Run `bash tests/test-runner.sh`, `shellcheck` on the new script, and the existing `tests/test-agent-models.sh`; verify all pass
- [x] 3.2 Live smoke test of `doctor --ping` against the company LLM server using a keychain or env credential; verify exit 0 and no secret in the output
