---
description: Pick a row from the latest /next ranked table, attach rules, and write a task contract before implementation.
agent: orchestrator
model: opencode-go/hy4-flash#high
---

Scope task $ARGUMENTS.

## Resolve the pick

1. If the first argument is a row number, select that row in the most recent `/next` ranked table in this session. Read only that row and its `Source` (`path:line` or handoff filename).
2. If no valid row number or no `/next` table exists in this session, ask me to name the task or paste its source; never guess or invent a task. Any additional text in `$ARGUMENTS` is an ad-hoc rule for this task.
3. Read the cited source and identify the authoritative check gate by name; do not run it.

## Ask (use the question tool; 5 questions max)

Standing rules in `AGENTS.md` already apply — ask only for task-specific deltas, not generic policy.

1. **Confirm** — row `#N`, `<Task>`, from `<Source>`? Options: confirm / pick another row / describe a different task. Never skip this.
2. **Scope** — files or subsystem in scope, and explicit non-goals. Default: infer from the source and confirm.
3. **Rules** (multi-select) — no new dependencies · no public API or behavior change · no edits outside named paths · no Git state changes beyond `dev` · ask before destructive, sudo, or install actions · custom rule (free text). Only list rules that bind this task or override `AGENTS.md`.
4. **Definition of done** — exact verification gate: full local gate / focused check plus integration boundary / regression test required / docs or decision only (no code).
5. **Autonomy** — draft contract only (default) / implement after I approve / implement now. Default to draft and stop.

Skip a question when the answer is unambiguous from the source or `$ARGUMENTS`; always confirm the pick.

## Write the contract

Write `~/.local/share/opencode/handoffs/<YYYY-MM-DDTHH-MM-SS>-<project-slug>-task.md` (reusing the existing allowed handoffs directory; the `-task.md` suffix keeps it out of `/next` handoff lookup). If the project slug is ambiguous, ask. Include:

- **Title**, **Source**, **Picked from** (`/next` row `#N`)
- **Goal / definition of done**
- **Scope (in)** and **Non-goals (out)**
- **Rules** — task-specific constraints plus any `AGENTS.md` overrides
- **Verification gate** — exact commands, identified not invented
- **Approval gates** — actions needing explicit sign-off
- **Exit criterion** — observable condition
- **Status:** `draft` (set to `approved` only after I approve)

Print the contract and stop for approval unless I chose "implement now". No code edits, commits, or test runs before approval, and do not chain other slash commands.
