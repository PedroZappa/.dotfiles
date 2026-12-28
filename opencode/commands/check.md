---
description: Run the project's tests and checks, diagnose failures, and fix code with regression coverage.
agent: orchestrator
model: opencode-go/hy4-flash#high
---

Test and fix: $ARGUMENTS

## Procedure

1. **Identify the real gate.** Inspect project config and docs (`Makefile`, `package.json`, `pyproject.toml`, `Cargo.toml`, CI workflows) to find the authoritative test, lint, type, format, and build commands. Do not invent commands.
2. **Establish a baseline.** Run the relevant checks first and record exact commands, exit statuses, and failures. If `$ARGUMENTS` names a scope, verify that scope and also recheck integration boundaries.
3. **Diagnose root causes.** Separate confirmed defects from hypotheses. Use `debugger` or `test-engineer` for hard failures. Never weaken, skip, or delete tests or checks to make the gate pass without explicit approval and a documented rationale.
4. **Fix minimally.** Correct the underlying defect, keeping changes consistent with surrounding code. Add or update a regression test for every bug fix that fails before the fix.
5. **Revalidate.** Run the focused checks after each fix and the full applicable gate before finishing.

## Output

Root causes, files changed, regression tests added, exact commands run with outcomes, and anything still unverified or blocked. Never claim a check passed unless it was actually executed.
