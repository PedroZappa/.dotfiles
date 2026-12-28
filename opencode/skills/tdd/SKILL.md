---
name: Test-Driven Development
description: Apply red-green-refactor with focused tests first, boundary cases, and regression coverage; use when implementing or fixing behavior with tests.
---

# Test-Driven Development

## Cycle

1. **Define behavior.** Write down the expected input, output, and failure modes in plain terms before touching code.
2. **Red — write the test first.** Add the smallest test that expresses the desired behavior and fails for the right reason. Run it and capture the failure.
3. **Green — minimal implementation.** Write only enough code to pass the test. Avoid speculative generality. Run the test and the whole relevant suite.
4. **Refactor.** Clean up duplication, naming, and structure while keeping tests green. Re-run checks after each step.
5. **Repeat** for the next behavior, including error paths and boundaries.

## Test Quality

- Cover happy paths, empty and boundary inputs, invalid inputs, failure propagation, and resource cleanup.
- Every bug fix gets a regression test that fails before the fix.
- Prefer deterministic tests with no hidden environment dependence.
- Test observable behavior, not private implementation details.
- Never delete, skip, or weaken tests to make a gate pass without an explicit, documented rationale.

## Verification

Report exact test commands, pass/fail counts, and any tests added or changed. Distinguish a targeted test run from the full suite.
