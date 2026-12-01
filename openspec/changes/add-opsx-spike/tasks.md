## 1. plan.sh: spike-only plans and list

- [ ] 1.1 Add `--kind plan|spike` to `plan.sh new` (default `plan`), following design D3:
  - a spike plan stores `kind=spike`, budget 1, rounds 0 and max-spikes 1;
  - a conflicting `--budget`, `--rounds` or `--max-spikes` exits 2;
  - the spike skeleton has `## Question`, `## Spike plan` and `## Result`;
  - a missing `kind` line is read as `plan`.

  Update the header usage. Verify with `tests/test-plan.sh` cases "Spike plan created", "Conflicting limits refused", "Existing plans unchanged" and the existing "Skeleton sections".
- [ ] 1.2 Make `conformance`, `ready`, `continue`, `page` and `window` exit 2 on a spike plan with a message naming `/opsx-spike`. Add `kind=` to `status`. Limit `spike new` on a spike plan to the id `s1`. Verify with "Ready refused" and "Second spike refused".
- [ ] 1.3 Add `plan.sh list [--kind plan|spike]` (design D4). It reads only meta and `spike.meta` through the existing safe-directory checks and is refused inside a spike exec. Verify with "Spike listed with its verdict", plus a case running `list` through `spike exec` that is refused.

## 2. Skills

- [ ] 2.1 Write `skills/opsx-spike/SKILL.md`:
  - frontmatter with `name: opsx-spike` and a trigger description ("/opsx-spike", "do a spike", "prove that", "proof of concept");
  - usage, the inline run, and how it finds `plan.sh` (`../opsx-plan/plan.sh`, else stop with a message naming `install.sh`);
  - the steps: draft the plan, then `plan.sh new --kind spike` only after `run`, then the Spike procedure, then fill the plan file, then report;
  - `list`;
  - the `## Spike procedure` section of design D2, moved and generalized from `skills/opsx-plan/SKILL.md` step 4;
  - the write-only rules: nothing outside `.opsx/plans/` and the spike worktree.

  Verify with `tests/test-spike.sh` cases "Usage documented", "Nothing created before run", "Procedure complete" and "Report documented".
- [ ] 2.2 Shorten `skills/opsx-plan/SKILL.md` step 4 "Spikes" to the plan-specific rules of design D2 (the `fits` check, following the procedure with the plan name and item id, the `needs-human` rule for `skip`, citing the evidence), plus a pointer to `../opsx-spike/SKILL.md`. Mention `/opsx-spike` in the description. Verify with "Approval documented" and "Procedure not duplicated".
- [ ] 2.3 Update the description of `agents/opsx-spike.md` to name `/opsx-spike` and `/opsx-plan`; tools, hook and limits stay the same. Verify with "Agent definition" in `tests/test-plan.sh`.

## 3. Install, docs, guide

- [ ] 3.1 In `install.sh`, install `skills/opsx-spike/SKILL.md` into every root that gets `opsx-plan`. `--skip-plan` skips it and `--uninstall` removes it. Update the header comment and `--help`. Verify with "Installed next to opsx-plan" and "Skipped with the plan skill".
- [ ] 3.2 README: add `/opsx-spike` to the component tree and the skills table, with a short section linking to the `/opsx-plan` spike docs. Regenerate `skills/opsx-guide/reference.md` with `bash skills/opsx-guide/gen-reference.sh`, and add an `/opsx-spike` row to the opsx-guide "which tool for which ask" table. Verify with `bash tests/test-guide.sh`.
- [ ] 3.3 Run `bash tests/test-plan.sh`, `bash tests/test-spike.sh`, `bash tests/test-guide.sh`, `shellcheck` on the changed scripts, and `openspec validate add-opsx-spike --strict`.
