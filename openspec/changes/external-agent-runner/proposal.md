# Proposal

## Why

Every opsx-run sub-agent runs inside the change window's own Claude Code process, so it always uses the window's model endpoint. That makes it impossible to keep the dispatcher on a strong model (Opus) while the sub-agents (applier, eval, reviewer, security, qa) run on a cheaper or local LLM server. A first local-model pilot proved the cost: with everything on one local model the dispatcher lost its plan after a session resume and looped on debugging, while the mechanical sub-agent work was fine.

## What Changes

- Add `opsx-runner.sh`: runs one gate or applier agent as a separate, finite `claude -p --agent ops-<agent>` process against a configurable Anthropic-compatible endpoint, from a given working directory, with a timeout and a turn cap; the agent's final report goes to stdout.
- Read its settings from the project's `openspec/config.yaml` under an `opsx.runner` key (endpoint, credential reference, alias-to-model map, per-agent mode and alias, timeout, turns, extra env). No key means everything stays inline as today.
- `/opsx-run` dispatcher prompts learn a `<RUNNER block>`: for each agent configured `external`, the dispatcher runs the exact `opsx-runner.sh agent …` command through Bash instead of the Agent tool.
- Add `opsx runner plan|agent|doctor` to the `opsx` launcher; install the script with the other opsx-run helpers.
- Credentials are never stored in config: only the name of an environment variable or a keychain service is configured, and the secret is never printed or logged.

## Capabilities

### New Capabilities
- `external-agent-runner`: configurable out-of-process execution of opsx-run sub-agents against a separate model endpoint, with config in `openspec/config.yaml`.

### Modified Capabilities
<!-- None: agent-models keeps governing in-window sub-agent models. -->

## Impact

- New `skills/opsx-run/opsx-runner.sh`; edits to `skills/opsx-run/SKILL.md`, `bin/opsx`, `install.sh`, `README.md`, and `openspec/config.yaml` context.
- New `tests/test-runner.sh` using a fake `claude`, scratch HOME and a scratch repo.
- Requires the `claude` CLI on PATH for external agents; the dispatcher window itself may be any supported CLI.
- Non-goals: routing different models inside one Claude Code process, running a proxy, parallel external agents (the endpoint's own limits apply), changing in-window sub-agent behavior when the key is absent.
