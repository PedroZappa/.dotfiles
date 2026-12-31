---
description: Run a read-only health report on Zedros-Vault and compare it with the last recorded baseline.
agent: build
model: opencode-go/hy4-flash#high
---

Report the health of Zedros-Vault (read-only). $ARGUMENTS

## Procedure

1. Run `node ~/.dotfiles/scripts/opencode/vault-health.mjs` (add `--json` when machine-readable output is needed, or `--vault <dir>` for a different vault). This script is read-only.
2. Report note count, Markdown size, frontmatter coverage, empty/short notes, duplicate basenames, unresolved link targets and reference counts, orphans, and top hub notes.
3. Compare against the last recorded baseline in `~/Documents/Zedros-Vault/Projects/vault-organization/Plan.md` and state whether link drift, new duplicates, or new empty notes appeared.
4. If `$ARGUMENTS` asks for follow-up fixes, propose them first and wait for approval. Never modify or commit the vault in this command.
