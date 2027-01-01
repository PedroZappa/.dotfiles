---
name: Zedros-Vault Knowledge Base
description: Search, consult, or write notes in the user's Obsidian knowledge base via OBSIDIAN_VAULT_PATH (macOS ~/Obsidian/Zedros-Vault, Linux ~/Documents/Zedros-Vault); use when recalling prior decisions, finding project notes, capturing durable project knowledge, or saving /formula and /explain concept notes.
---

# Zedros-Vault Knowledge Base

Root: `OBSIDIAN_VAULT_PATH` (macOS `~/Obsidian/Zedros-Vault`, Linux `~/Documents/Zedros-Vault`; also registered as the `vault` reference). Syncthing-served live transport; git backup is owned by `zarchy` only. Do not commit the vault.

## Shape

- Plain Markdown with YAML frontmatter, typically `id`, `aliases`, `tags`; related notes use `[[wikilinks]]`.
- Existing top-level folders include `CodeX/` (largest, technical notes), `Literature/` and `RAW/` (mostly large source material), `Inbox/`, `MediaArt/`, `Crypto/`, `Obsidian/`, `Zettlekasten/`, `daily_notes/`, `journals/`, `Templates/`, and `output/`.
- Agent-written project notes belong in `Projects/<project-slug>/`, created on demand. Use `Templates/Fleeting Note Template.md` only when capturing a fleeting thought.
- Start at `VAULT_INDEX.md` and the eight `MOCs/` notes (one per domain) rather than scanning `CodeX/` blind. `Archive/` holds quarantined empty stubs and duplicate copies; `Inbox/` holds unprocessed URL bookmarks and loose captures, linked by topic from the MOCs but excluded from default learning search.

## Search

- Default scope is curated `*.md` notes only: exclude `Inbox/`, `Archive/`, and `RAW/`, and never include non-Markdown attachments. Widen the scope only when explicitly asked or when a named folder is targeted.
- Search filenames, `id`/`aliases`/`tags`, and `[[wikilinks]]`, not just body text.
- Read only the relevant notes; never load whole large folders into context.
- For a read-only aggregate health report (note counts, frontmatter, empty/short notes, duplicates, broken links, hubs), run `node ~/.dotfiles/scripts/opencode/vault-health.mjs` (`--json` for machine-readable output).

## Learning loop

1. Start at `VAULT_INDEX.md` and the relevant MOC; read its core notes before adding anything.
2. Select one body template from `~/.dotfiles/opencode/note-templates.md` by intent: **Formula** (`/formula`), **Explain** (`/explain`), or **Project** (`/vault-note`). Do not merge templates or shorten their sections.
3. Follow the shared save contract in `~/.dotfiles/opencode/vault-protocol.md`: vault frontmatter, domain folder via its MOC, duplicate check, show full content, explicit consent before writing.
4. Link the new or enriched note from its MOC and record open questions in the note or the MOC's "Wanted / unresolved concepts" section.
5. Run `node ~/.dotfiles/scripts/opencode/vault-health.mjs` after tidy passes to confirm no link drift or duplicate basenames; `/vault-health` reports the same metrics with baseline comparison.

## Writing

- Confirm before editing or creating notes; read permission is open, edit permission asks.
- Match frontmatter (`id`, `title`, `aliases`, `tags`, `type`, `status`, `created`, `updated`) and link with `[[wikilinks]]` instead of duplicating content.
- `/formula`, `/explain`, and `/vault-note` are the explicit write entry points; all three use the body templates in `~/.dotfiles/opencode/note-templates.md` and the save contract in `~/.dotfiles/opencode/vault-protocol.md`.
- Never overwrite an existing note; append under a dated heading when extending one.
- Link to authoritative project docs (specs, `AGENTS.md`, code) instead of copying their detail into the vault.
- Personal preferences and reusable engineering kit live in the private memory repo; session handoffs live in `~/.local/share/opencode/handoffs/`. Keep all three separate.
