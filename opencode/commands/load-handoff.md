---
description: Restore context from a saved handoff and verify current state before resuming.
agent: orchestrator
model: opencode-go/hy4-flash
---

Load and restore a saved session handoff: $ARGUMENTS

## Procedure

1. Resolve the handoff: if `$ARGUMENTS` is a path, read that file; otherwise list `~/.local/share/opencode/handoffs/` and read the most recent matching file (ask if ambiguous or empty).
2. Check the live workspace against the handoff: `pwd`, `git branch --show-current`, `git status --short`, and `git diff --stat` when in a repository. Flag drift, stale paths, or conflicting changes.
3. Report a compact restoration brief:
   - **Goal** and definition of done.
   - **Decisions and constraints** still in force.
   - **Completed and verified** work (do not repeat it).
   - **Remaining next steps** in order.
   - **Open questions, pending approvals, and uncertainties.**
4. Confirm the first next step with me before making changes, unless I explicitly asked to resume immediately.

Do not treat the handoff as proof that past checks still pass after workspace drift; recheck only where state changed.
