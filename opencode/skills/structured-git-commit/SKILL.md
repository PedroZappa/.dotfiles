---
name: structured-git-commit
description: >-
  Inspect, plan, preview, get approval for, and create a Conventional Commit
  from the current working tree, including submodule changes. Use when asked
  to "create a structured Git commit", "commit the working tree", or to commit
  with a staged file list, stat, and exact message approved first.
---

# Structured Git commit

## Procedure

1. **Inspect read-only.** Run `git status --short`, `git diff`,
   `git diff --cached`, and `git log -5 --oneline`. For submodules, inspect
   them too (`git -C <path> status --short --branch`, `git -C <path> diff`,
   `git -C <path> log -5 --oneline`). If merge conflicts exist, stop and
   explain without resolving. If there is nothing to commit, say so and stop.
2. **Plan the commit.** Group related changes into one coherent commit, or
   propose separate commits when unrelated changes are mixed. Exclude secrets,
   generated artifacts, and unintended files. Stage explicitly by path; do
   not use `git add -A` when untracked files look unintended. A parent commit
   only records a submodule's gitlink: commit content inside the submodule
   first, then advance the pointer in the parent when a fresh clone needs it.
3. **Draft the message** in Conventional Commit form:
   - Header: `type(optional scope): imperative summary` — lowercase, no
     trailing period, under 50 characters.
   - Body: concise **what** and **why** as wrapped prose or bullets, only
     when it adds context.
   - Footers: `Refs: <issue>` and `BREAKING CHANGE: <description>` when
     applicable.
4. **Ask for explicit approval.** Show `git diff --cached --stat`, the staged
   file list, and the full proposed message. Do not commit before approval.
   For submodule plus parent commits, ask separately for each step.
5. **Commit and verify** after approval. Check `git diff --cached --check`
   before committing, then run `git log -1 --stat` and `git status --short`
   to confirm. Never push, amend, or rewrite history unless explicitly
   requested.

## Guardrails

- Develop on `dev` (or a short-lived branch based on `dev`), never on `main`,
  per `~/.config/opencode/AGENTS.md`; release merges, tags, and pushes to
  `main` are explicit operator actions.
- Every modifying Git command requires explicit per-command approval;
  approval for one command does not authorize another.
- Never bypass a failing pre-commit hook with `--no-verify`. Diagnose the
  failure, propose a fix, and get approval before retrying.
- Never claim a commit succeeded without `git log -1 --stat` and
  `git status --short`.
