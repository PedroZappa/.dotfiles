---
description: Save structured session context to a timestamped handoff file for later restoration.
agent: orchestrator
model: opencode-go/hy4-flash
---

Save a handoff of the current session context. $ARGUMENTS

## Procedure

1. Inspect the current state: `pwd`, branch (`git branch --show-current`), `git status --short`, and `git diff --stat` when in a Git repository.
2. Create `~/.local/share/opencode/handoffs/` if needed and write a timestamped Markdown file named `<YYYY-MM-DDTHH-MM-SS>-<project-slug>.md` (or use the exact path supplied in `$ARGUMENTS`).
3. Include these sections, grounded in what actually happened:
   - **Goal** — the task and the definition of done.
   - **State** — timestamp, working directory, branch, clean/dirty status.
   - **Decisions** — choices made with rationale and constraints.
   - **Files touched** — paths and what changed in each.
   - **Completed and verified** — exact commands run and their real outcomes.
   - **Remaining work** — ordered next steps and exit criteria.
   - **Open questions and uncertainties** — unresolved assumptions or blocked approvals.
   - **References** — relevant files, docs, issues, or external URLs.
4. Do not commit the handoff file. Print its absolute path and a short summary of what was saved.

Distinguish implemented, built, tested, and unverified work. Never record an unrun check as passing.
