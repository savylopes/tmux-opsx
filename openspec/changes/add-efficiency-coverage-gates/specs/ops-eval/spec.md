## ADDED Requirements

### Requirement: Checks for stated performance budgets
When a spec scenario states an input size and a time or memory limit, ops-eval SHALL write an L2 check that:
- runs the scenario at the stated size n and at 10n, each timed as the median of 3 runs;
- fails when the limit is exceeded at n;
- fails when t(10n)/t(n) is above the scenario's allowed ratio, which defaults to 20;
- does not judge the ratio when t(n) is under 50 ms;
- exits 77 with the reason when it cannot build the input.

Without a stated limit, ops-eval SHALL write no timing check.

#### Scenario: Budget checks documented
- **WHEN** `agents/opsx-eval.md` is read
- **THEN** it describes budgeted scenarios, the n and 10n runs with the median of 3, the stated-limit and ratio failures with the default ratio 20, the 50 ms noise floor, exit 77 when the input cannot be built, and no timing check without a stated limit
