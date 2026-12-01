## ADDED Requirements

### Requirement: Plan skill does not restate the spike procedure
`skills/opsx-plan/SKILL.md` SHALL NOT restate the steps of the shared spike procedure, so the two skills cannot drift apart.

#### Scenario: Procedure not duplicated
- **WHEN** `skills/opsx-plan/SKILL.md` is read
- **THEN** it does not contain the `ops-spike` brief wording of the procedure (the per-CLI exec line instructions)

## MODIFIED Requirements

### Requirement: Spike approval
Before each spike, `/opsx-plan` SHALL check that one more subagent fits the budget, then follow the `## Spike procedure` of `skills/opsx-spike/SKILL.md` with the plan's name and the item id. That procedure shows the spike plan and offers `run`, `edit` and `skip`. No spike SHALL run without `run`. In a plan, `skip` SHALL leave the question `needs-human` with the reason `spike skipped`.

#### Scenario: Approval documented
- **WHEN** `skills/opsx-plan/SKILL.md` and `skills/opsx-spike/SKILL.md` are read
- **THEN** the spike procedure lists the spike plan fields, the `run | edit | skip` choice, and that no spike runs without `run`; the plan skill points to that procedure and keeps the `fits` check and the `needs-human` rule for `skip`

### Requirement: Plan file sections
For a plan of kind `plan` (the default), `plan.sh new` SHALL write a skeleton `.opsx/plans/<name>.md` whose headings come in this order: `## Goal and scope`, `## Decisions`, `## Answers`, `## Spikes`, `## Conformance`, `## Found out of scope`, `## User answers`, `## Not covered`, `## Risks and notes for the proposal`.

#### Scenario: Skeleton sections
- **WHEN** `plan.sh new` creates a plan
- **THEN** `.opsx/plans/<name>.md` contains those nine headings in that order

### Requirement: Spike agent
The repo SHALL ship `agents/opsx-spike.md`, named `ops-spike`, whose Claude Code tools are exactly `Read`, `Glob`, `Grep`, `Write`, `Edit` and `Bash`, and whose frontmatter carries the `spike-guard.sh` hook. Its description SHALL name both `/opsx-spike` and `/opsx-plan`. Its instructions SHALL limit it to the worktree in its brief and to `plan.sh spike exec`, and SHALL forbid commits, pushes, unnamed package installs and unapproved network use.

#### Scenario: Agent definition
- **WHEN** `agents/opsx-spike.md` is read
- **THEN** its name is `ops-spike`, its tools are the six above, its hook names `spike-guard.sh`, its description names `/opsx-spike` and `/opsx-plan`, and its instructions carry those limits
