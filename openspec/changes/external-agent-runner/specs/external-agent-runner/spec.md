# Spec Delta

## Purpose

Lets a project run opsx-run sub-agents as separate processes against a different model endpoint than the change window, configured in its OpenSpec config, so the dispatcher and the sub-agents can use different models.

## ADDED Requirements

### Requirement: Runner settings come from the OpenSpec config
The runner SHALL read `opsx.runner` from the nearest `openspec/config.yaml` (or `config.yml`), searching upward from the working directory and falling back to the main worktree. A missing file or missing `opsx.runner` key SHALL mean every agent is inline and SHALL NOT be an error.

#### Scenario: No config
- **WHEN** `opsx-runner.sh plan` runs in a repo with no `opsx.runner` key
- **THEN** it exits 0 and lists applier, eval, reviewer, security and qa as `inline`

#### Scenario: Config found from a subdirectory
- **WHEN** `opsx-runner.sh plan` runs in a subdirectory of a repo whose config sets applier to `external`
- **THEN** it lists applier as `external`

#### Scenario: Config found from a worktree
- **WHEN** `opsx-runner.sh plan` runs in a git worktree that has no `openspec/config.yaml` but the main checkout does
- **THEN** the main checkout's settings are used

#### Scenario: Other config keys untouched
- **WHEN** `openspec/config.yaml` also has `schema`, `context` and `rules`
- **THEN** `plan` ignores them and `openspec validate` still accepts the file

### Requirement: Agents are inline or external per agent
`opsx.runner.agents.<agent>` SHALL be `external` or `inline` for `applier`, `eval`, `reviewer`, `security` and `qa`. An unset agent SHALL be `inline`. Any other value SHALL be an error naming the key.

#### Scenario: Mixed modes
- **WHEN** the config sets applier, eval and reviewer to `external` and qa to `inline`
- **THEN** `plan` prints them as `external`, `external`, `external`, `inline`, with security `inline` because it is unset

#### Scenario: Invalid mode
- **WHEN** an agent is set to `remote`
- **THEN** `plan` exits non-zero and names `opsx.runner.agents.<agent>` in its error

### Requirement: An external agent runs as a separate finite claude process
`opsx-runner.sh agent <agent> --brief-file <f>` SHALL run `claude -p --agent ops-<agent>` with the brief on standard input, from `--cwd` (default the project root), with the permission mode bypassed, a turn cap and a timeout, and print the agent's final report on standard output.

#### Scenario: Report goes to stdout
- **WHEN** an external agent runs and the claude process prints a report and exits 0
- **THEN** the runner prints that report to stdout and exits 0

#### Scenario: Runs in the given directory
- **WHEN** `--cwd` names a worktree
- **THEN** the claude process starts with that directory as its working directory

#### Scenario: Uses the configured agent and alias
- **WHEN** the config sets `agent_models.reviewer` to `sonnet`
- **THEN** the claude process is started with `--agent ops-reviewer` and `--model sonnet`

#### Scenario: Inline agent is refused
- **WHEN** `agent` is asked to run an agent whose mode is `inline`
- **THEN** it exits 2 without starting claude and says the agent is not external

#### Scenario: Timeout
- **WHEN** the claude process runs longer than `timeout` seconds
- **THEN** the runner stops it, exits 124 and says it timed out

#### Scenario: Failure is passed on
- **WHEN** the claude process exits non-zero
- **THEN** the runner exits with that status and still prints what it produced

### Requirement: The endpoint and models apply only to the child process
The runner SHALL set `ANTHROPIC_BASE_URL`, the auth token, `ANTHROPIC_DEFAULT_<ALIAS>_MODEL` for each configured alias, and the configured extra environment variables for the claude child only, defaulting the extra environment to thinking disabled. It SHALL NOT change the caller's environment.

#### Scenario: Child environment
- **WHEN** the config sets a base URL and models for `opus` and `sonnet`
- **THEN** the claude process sees `ANTHROPIC_BASE_URL`, `ANTHROPIC_DEFAULT_OPUS_MODEL` and `ANTHROPIC_DEFAULT_SONNET_MODEL` with those values

#### Scenario: Thinking disabled by default
- **WHEN** the config does not set `env`
- **THEN** the claude process sees `MAX_THINKING_TOKENS=0`

#### Scenario: Caller unaffected
- **WHEN** the runner returns
- **THEN** the shell that called it has no `ANTHROPIC_BASE_URL` set by the runner

### Requirement: Credentials are referenced, never stored or shown
The config SHALL name the credential by `auth_token_env` (an environment variable) or `auth_token_keychain` (a macOS keychain service or a `secret-tool` service), and the runner SHALL read the secret at run time, never print it, and never write it to a file or log. A literal secret in the config SHALL be rejected.

#### Scenario: Token from an environment variable
- **WHEN** `auth_token_env` names a variable that is set
- **THEN** the claude process receives its value as `ANTHROPIC_AUTH_TOKEN`

#### Scenario: Missing credential
- **WHEN** the named variable is unset and no keychain entry exists
- **THEN** the runner exits 3, names the missing reference, and starts no claude process

#### Scenario: Secret never appears in output
- **WHEN** an external agent runs
- **THEN** neither the runner's stdout, stderr nor its log file contains the token value

#### Scenario: Literal secret rejected
- **WHEN** the config has an `auth_token` key with a literal value
- **THEN** `plan` and `agent` exit non-zero and tell the user to use `auth_token_env` or `auth_token_keychain`

### Requirement: Dispatcher prompts use the runner for external agents
The `/opsx-run` instructions SHALL tell the caller to run `opsx-runner.sh plan`, and, for each external agent, to put a runner block into the dispatcher prompt that runs the exact `opsx-runner.sh agent` command through Bash instead of spawning that agent with the Agent tool.

#### Scenario: Plan drives the prompt
- **WHEN** `SKILL.md` is read
- **THEN** it documents `opsx-runner.sh plan` and the runner block, and states that external agents are not spawned through the Agent tool

### Requirement: Doctor checks the setup without a secret leak
`opsx-runner.sh doctor` SHALL report the resolved endpoint, aliases, per-agent modes, whether the credential reference resolves, and whether the `claude` binary exists, without printing the secret, and `--ping` SHALL run one minimal external call.

#### Scenario: Doctor output
- **WHEN** `doctor` runs with a valid config and credential
- **THEN** it prints the endpoint and a credential status of found, and does not print the token

#### Scenario: Ping
- **WHEN** `doctor --ping` runs
- **THEN** it starts exactly one claude process and reports its exit status

### Requirement: The runner ships with the other helpers
`install.sh` SHALL install `opsx-runner.sh` into every opsx-run skill directory, executable, and `opsx runner` SHALL dispatch to it.

#### Scenario: Installed and dispatched
- **WHEN** `install.sh` runs in a scratch HOME
- **THEN** `opsx-runner.sh` exists and is executable in the opsx-run skill directory and `opsx runner plan` runs it
