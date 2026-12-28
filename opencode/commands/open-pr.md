---
description: Prepare a pull request with title, body, checks, and review checklist without pushing or creating until approved.
agent: orchestrator
model: opencode-go/hy4-flash#high
---

Prepare a pull request. $ARGUMENTS

## Procedure

1. **Inspect read-only.** Run `git branch --show-current`, `git remote -v`, `git status --short`, and identify the base branch. Compare with `git log <base>..HEAD --oneline` and `git diff <base>...HEAD --stat`. Flag uncommitted changes, conflicts, or a missing remote.
2. **Run checks.** Determine the project's authoritative test, lint, type, and build gate and execute it. Report exact commands and outcomes; never claim checks passed without running them.
3. **Follow any PR template.** Search for `pull_request_template.md` and `.github/PULL_REQUEST_TEMPLATE*` and use the template structure if present.
4. **Draft the PR** with:
   - Title in Conventional Commit style.
   - Summary of what changed and why.
   - Key changes with file references.
   - Test plan listing the exact commands run and their results.
   - Risks, migration notes, and rollback consideration where relevant.
   - Related issues.
5. **Present for approval** along with a checklist: branch pushed?, commits clean?, checks green?, approvals needed? Do **not** run `git push` or `gh pr create` until the user explicitly approves.

Never push to main or force-push without explicit, specific approval.
