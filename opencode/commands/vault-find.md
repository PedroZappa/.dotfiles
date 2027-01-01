---
description: Search Zedros-Vault notes and report matching paths with short excerpts.
agent: build
model: opencode-go/hy4-flash#high
---

Search Zedros-Vault for: $ARGUMENTS

## Procedure

1. Search `$OBSIDIAN_VAULT_PATH` (macOS `~/Obsidian/Zedros-Vault`, Linux `~/Documents/Zedros-Vault`) using `grep`/`glob` restricted to `*.md`, excluding `Inbox/`, `Archive/`, and `RAW/` by default so binary attachments, raw captures, and quarantined stubs are skipped. Include those folders only if `$ARGUMENTS` asks for a full-vault search or names one of them.
2. Match on both note content and filenames/frontmatter (`id`, `aliases`, `tags`). Try alternate terms or `[[wikilinks]]` if the first pass is empty.
3. Report matching absolute or vault-relative paths grouped by folder, with a short excerpt or matched line for each. Read full notes only for the few most relevant matches; never dump large files.
4. If nothing matches, say so plainly and suggest broader terms or a nearby `[[wikilink]]`. Do not modify any notes.
