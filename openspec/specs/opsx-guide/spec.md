# opsx-guide Specification

## Purpose

TBD - created by archiving change replace-ntfy-with-openbot. Update Purpose after archive.

## Requirements

### Requirement: Guide skill installed for every agent
`install.sh` SHALL install `skills/opsx-guide/` (`SKILL.md`, `reference.md` and `tools.md`) into `~/.agents/skills/opsx-guide/` and `~/.claude/skills/opsx-guide/`, keeping `.bak` copies as for the other skills. `--uninstall` SHALL remove both copies.

#### Scenario: Installed in both folders
- **WHEN** `install.sh` runs in a scratch HOME
- **THEN** `~/.agents/skills/opsx-guide/SKILL.md` and `~/.claude/skills/opsx-guide/SKILL.md` exist, with frontmatter `name: opsx-guide`

#### Scenario: Removed on uninstall
- **WHEN** `install.sh --uninstall` runs after that install
- **THEN** neither `opsx-guide` folder exists

### Requirement: Reference generated from the project
`skills/opsx-guide/gen-reference.sh` SHALL build `skills/opsx-guide/reference.md` only from the project's own files, with these sections:
- every skill in `skills/*/SKILL.md`, with its name and description;
- every helper script under `skills/`, with its usage header;
- every `bin/opsx` subcommand, with its usage;
- every subagent in `agents/*.md`, with its name and description.

`reference.md` SHALL be committed as generated.

#### Scenario: Every skill, script, subcommand and agent listed
- **WHEN** `gen-reference.sh` runs on the repo
- **THEN** the output names each `skills/*/SKILL.md` skill, each `skills/**/*.sh` script, each `opsx` subcommand (`init`, `dev`, `sessions`, `notify` and its own subcommands) and each `agents/*.md` agent

### Requirement: Guide covers external tools
The hand-written `skills/opsx-guide/tools.md` SHALL describe the tools that `install.sh` installs or relies on but that the project does not ship: the `openspec` CLI and the `/opsx:*` and `openspec-*` skills, `graphify`, OpenBot, and the expose proxy. For each it SHALL say what it is for and give one example.

#### Scenario: External tools present
- **WHEN** `tests/test-guide.sh` reads `tools.md`
- **THEN** it finds a section for each of `openspec`, `/opsx:propose`, `/opsx:apply`, `/opsx:archive`, `graphify` and OpenBot

### Requirement: Reference stays current
`tests/test-guide.sh` SHALL fail when the committed `reference.md` differs from the output of `gen-reference.sh`. The failure SHALL name the command to regenerate it.

#### Scenario: New skill without regenerating
- **WHEN** a scratch copy of the repo adds `skills/new-thing/SKILL.md` and `tests/test-guide.sh` runs against it
- **THEN** the test fails, names `new-thing`, and prints the `gen-reference.sh` command

#### Scenario: New script subcommand
- **WHEN** a scratch copy changes the usage header of `skills/opsx-run/opsx-window.sh` and the test runs
- **THEN** the test fails until `reference.md` is regenerated

### Requirement: Which tool for which ask
`SKILL.md` SHALL have a "which tool for which ask" table with a row for every skill in `skills/*/SKILL.md` and every subagent in `agents/*.md`. Each row SHALL give a typical user request and the tool or command that serves it.

#### Scenario: Skill missing from the table
- **WHEN** a scratch copy of the repo adds `skills/new-thing/SKILL.md` and `tests/test-guide.sh` runs against it
- **THEN** the test fails and says that `new-thing` has no row in the `SKILL.md` table

### Requirement: Guide teaches how to inspect and act
`SKILL.md` SHALL tell the agent to look first: `opsx-window.sh list`, then `opsx-window.sh status <change>`, then `opsx notify status`. It SHALL teach that instructions go to a change only through `/opsx-run <change> <instruction>`, and that text reaches a pane only through `opsx-window.sh type`. It SHALL never present raw `tmux send-keys` as something to run.

#### Scenario: No raw send-keys
- **WHEN** `tests/test-guide.sh` scans the guide files
- **THEN** no line outside a "never" rule contains `tmux send-keys`

### Requirement: Guide safety rules
`SKILL.md` SHALL state these rules:
- answer a window's question only with the user's own words from the chat;
- never push, merge, land, archive or close a window without the user's explicit yes in the chat;
- report what a window shows instead of guessing.

#### Scenario: Rules present
- **WHEN** `tests/test-guide.sh` reads `SKILL.md`
- **THEN** it finds a safety section that names push, merge, land, archive and close
