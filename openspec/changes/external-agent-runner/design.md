# Design

## Context

See proposal.md - Why. Claude Code has one endpoint per process (`ANTHROPIC_BASE_URL`); sub-agent models are aliases (`opus`, `sonnet`, `haiku`) resolved by that same endpoint. So a window cannot send only its sub-agents elsewhere. Claude Code can run one agent non-interactively with `claude -p --agent <name>`, and a Claude Code run through the company LLM server was verified to call tools when thinking is disabled. `opsx-window.sh` already reads layered config (`models.conf`); nested project settings do not fit that flat format, and `openspec/config.yaml` tolerates unknown top-level keys.

## Goals / Non-Goals

**Goals:** per-project, opt-in, per-agent external execution; secrets by reference only; no behavior change without the key; works from a dispatcher window of any supported CLI.

**Non-Goals:** a routing proxy, mixed models inside one process, parallel agents, other CLIs as the external process.

## Decisions

**D1. Config lives in `openspec/config.yaml` under `opsx.runner`.** It is project-scoped (a repo decides which gates go local), versioned with the repo, and ignored by OpenSpec. Alternative: extend `models.conf` - rejected, it is per-user and flat.

**D2. A small awk reader, not a YAML library.** The accepted subset is nested maps with 2-space indentation and scalar values, flattened to dotted keys (`opsx.runner.models.opus`). No python/yq dependency, consistent with `opsx-dev.sh` reading its own YAML in bash. Anchors, flow maps and lists are not supported and the runner says so.

**D3. Credentials by reference.** `auth_token_env` (env var name) or `auth_token_keychain` (`security` on macOS, `secret-tool` on Linux). A literal `auth_token` is rejected so a secret cannot be committed by accident.

**D4. Child-only environment.** The runner builds the environment with `env` for the claude child; it never exports. Alias mapping uses `ANTHROPIC_DEFAULT_<ALIAS>_MODEL`; `agent_models.<agent>` picks the alias with `--model`, so the reviewer can sit on a different model family than the applier.

**D5. Finite calls.** Each run is a new process with a timeout (default 1800 s) and `--max-turns` (default 60); exit 124 on timeout, 3 on a missing credential, 2 on usage or config errors, otherwise claude's status. Fresh context per call is what removes the resume-loses-context failure.

**D6. stdout is the report, log is the transcript.** The agent's final text goes to stdout; stderr carries a one-line `# log: <path>` pointer; the log holds claude's stderr and the report, never the environment.

**D7. Dispatcher integration is prompt-level.** `plan` prints `<agent> external|inline`; the caller adds a runner block per external agent to the dispatcher prompt. `opsx-window.sh` is unchanged. Alternative: have `ensure` inject the block - rejected as a larger blast radius for the first version.

## Risks / Trade-offs

- [Hand-rolled YAML subset misreads a valid file] -> unsupported constructs produce an error naming the line; doctor shows the resolved values.
- [Weak local model as applier] -> per-agent mode lets a project keep the applier inline and move only gates external.
- [Endpoint rate limits] -> agents run sequentially from the dispatcher; the runner adds no parallelism.
- [The applier creates the worktree itself] -> the dispatcher runs it from the project root and the gates from the worktree via `--cwd`.
