---
description: Survey current project state and open TODOs, then give a ranked, decision-ready next action.
agent: scout
model: opencode-go/hy4-flash
---

Give the shortest decision-ready answer on what to do next in this project. $ARGUMENTS

## Gather (read-only, capped)

1. **State:** `git branch --show-current`, `git status --short`, `git diff --stat`, `git log -3 --oneline`, `git stash list` (skip if not a Git repo). Identify the authoritative check gate file by name; do not run it.
2. **Tasks:** `ROADMAP.md` active section only, `TODO.md`, plan/spec docs, and `grep` for `TODO|FIXME|XXX` in source (cap 20 hits; skip lock, vendor, generated). Ignore completed/archived items.
3. **Handoffs:** newest `~/.local/share/opencode/handoffs/*-<project-slug>.md`; read only "Remaining work" and "Open questions".

## Answer (under 250 words)

- **State:** 2–3 lines — branch, uncommitted work in flight, last commit, gate status (unverified unless actually run).
- **Options:** compact table, max 5 rows: `# | Task | Source | Value | Effort | Ready?` (`high`/`med`/`low`; `Ready` = yes/no). Rank by value over effort, blocking work first.
- **Do next:** one item — why it wins, exact first command or file, exit criterion.
- **Instead if:** at most 2 alternatives with the condition that makes them better.
- **Needs your call:** blocked items or conflicting priorities; omit when none.

Every item needs a concrete source (`path:line` or handoff filename). No invented tasks, edits, commits, or test runs. If no open tasks exist, say so in one line. Distinguish confirmed facts from assumptions.
