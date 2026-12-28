---
description: Inspect changes, propose a structured Conventional Commit, and create it after approval.
agent: orchestrator
model: opencode-go/hy4-flash
---

Create a structured Git commit from the current working tree. $ARGUMENTS

## Procedure

1. **Inspect read-only.** Run `git status --short`, `git diff`, `git diff --cached`, and `git log -5 --oneline`. If merge conflicts exist, stop and explain them without resolving. If there is nothing to commit, say so and stop.
2. **Plan the commit.** Group related changes into one coherent commit (or propose separate commits when unrelated changes are mixed). Exclude secrets, generated artifacts, and unintended files. Stage explicitly by path; do not use `git add -A` when untracked files look unintended.
3. **Draft the message** in Conventional Commit form:
   - Header: `type(optional scope): imperative summary` — lowercase, no trailing period, under 50 characters.
   - Body: concise **what** and **why** as wrapped prose or bullets, only when it adds context.
   - Footer: `Refs: <issue>`, `BREAKING CHANGE: <description>` when applicable.
4. **Ask for explicit approval** showing `git diff --cached --stat`, the staged file list, and the full proposed message. Do not commit before approval.
5. **Commit and verify** after approval: create the commit, then run `git log -1 --stat` and `git status --short` to confirm.

Never push, amend, or rewrite history unless explicitly requested.
