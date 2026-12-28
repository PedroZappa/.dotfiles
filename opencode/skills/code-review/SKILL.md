---
name: Code Review
description: Review code changes for correctness, regressions, security, edge cases, and missing tests; use when asked to review a diff, PR, or file.
---

# Code Review

## Workflow

1. Establish the scope: `git status --short`, `git diff`, and `git diff --cached`. If reviewing a PR, use the diff against its base branch.
2. Read surrounding context, not only changed lines. Check callers, types, invariants, and error paths.
3. Check in this order:
   - **Correctness:** logic errors, off-by-one, wrong assumptions, race conditions, resource leaks, error swallowing.
   - **Regressions:** changed behavior affecting existing callers or interfaces.
   - **Security:** input validation, injection, secrets, authz/authn, unsafe filesystem or shell use.
   - **Edge cases:** empty inputs, boundaries, overflow, failure modes, concurrency.
   - **Tests:** missing or weak coverage for new behavior and bug fixes; check regression tests fail before the fix.
   - **Maintainability:** unnecessary complexity, dead code, misleading names or docs.
4. Verify before claiming: run the relevant test, lint, type, or build command when feasible. Report exact commands and outcomes.

## Output

List findings in severity order (Critical / High / Medium / Low / Nit). For each: file and line, what fails, why it matters, evidence or reproduction, and a concrete suggested fix. Separate confirmed defects from hypotheses. End with what was checked and what remains unverified. Do not edit files unless asked.
