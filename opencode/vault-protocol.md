# Zedros-Vault knowledge base

- The `vault` reference points to `~/Obsidian/Zedros-Vault` on macOS (Syncthing-served, outside iCloud) and `~/Documents/Zedros-Vault` on Linux; resolve `OBSIDIAN_VAULT_PATH` from `~/.dotfiles/scripts/env/obsidian.sh` (Obsidian, Markdown + YAML frontmatter, `[[wikilinks]]`). Read `VAULT_INDEX.md` first to pick a domain MOC, then follow its core links. Read freely when prior notes or decisions are relevant; ask before editing or creating notes.
- Default search scope is curated `*.md` notes: exclude `Inbox/`, `Archive/`, and `RAW/`, and never include non-Markdown attachments. Search those folders only when explicitly asked or when a folder is named in the request.
- New project notes go under `Projects/<project-slug>/`. Use a descriptive filename and frontmatter matching the vault: `id`, `aliases`, `tags`, `type: project-note`, `created` (ISO date).
- Prefer `[[wikilinks]]` to existing notes and links to authoritative project docs over duplicated detail. Never overwrite an existing note; append under a dated heading when extending it.
- Do not write to the vault on every task. After a substantive completed task, briefly ask whether to record durable decisions or findings there, and write only after an affirmative answer. `/formula`, `/explain`, and `/vault-note` are the explicit write entry points; `/vault-find` and `/vault-health` are read-only.
- Personal preferences and reusable engineering kit stay in the private memory repo; session handoffs stay in `~/.local/share/opencode/handoffs/`. Never commit the vault.

## Note body routing

When creating an Obsidian note, read `~/.dotfiles/opencode/note-templates.md`
and select **one** body template by intent:

- **Formula** (`/formula`) — compact recipe to learn, explain, or define a topic.
- **Explain** (`/explain`) — child, normal adult, and expert levels plus metaphor and level connections.
- **Project** (`/vault-note`) — durable project decisions, findings, and verified commands.

Do not merge templates or summarise the selected template's sections. Present
the full body before asking whether to save.

## Shared save contract

`/formula`, `/explain`, and `/vault-note` all follow this contract when saving a
note; `vault-protocol.md` is the single source of truth for vault writes.

1. Resolve the vault path from `OBSIDIAN_VAULT_PATH` (macOS:
   `~/Obsidian/Zedros-Vault`; Linux: `~/Documents/Zedros-Vault`). If it is unset
   or empty and the default does not exist, say so and ask whether to save in
   the current working directory instead.
2. Start at `VAULT_INDEX.md` and the relevant MOC. Search curated `*.md` notes
   for an existing note on the topic, aliases, or tags so the new note links
   into the graph rather than duplicating it. If a close note exists, extend it
   under a dated heading instead of creating a duplicate.
3. Choose an existing domain folder via its MOC (never invent a top-level
   `Formulas/` folder); project notes belong under `Projects/<project-slug>/`.
   Create a subfolder only when an existing topic-matching one does not fit.
4. Format as Obsidian-friendly Markdown:
   - YAML frontmatter matching the vault: `id`, `title`, `aliases`, `tags`,
     `type: note` (or `project-note`), `status: seed`, `created`, `updated`
     (ISO dates). Formula notes also record `mode` (`learn`, `explain`, or
     `define`).
   - A single `# H1` title naming the topic.
   - The full selected template body, without omitting or shortening sections.
   - `[[wikilinks]]` for key concepts and callouts (`> [!summary]`, `> [!info]`,
     `> [!warning]`) where helpful.
5. Name the file after the topic in Title Case with `.md` (sanitize invalid
   filename characters). Check for an existing file with the same or near-identical
   basename; if found, ask whether to overwrite, choose a different name, or
   cancel. Never overwrite silently.
6. Show the complete note content, then ask for explicit approval before
   writing. Respect the `edit` permission prompt on the vault.
7. After writing, link the new or enriched note from its domain MOC and record
   open questions in the note or the MOC's "Wanted / unresolved concepts"
   section. Confirm the absolute path; do not commit the vault.
8. After tidy passes, optionally run
   `node ~/.dotfiles/scripts/opencode/vault-health.mjs` to confirm no link drift
   or duplicate basenames; `/vault-health` reports the same metrics with baseline
   comparison.
