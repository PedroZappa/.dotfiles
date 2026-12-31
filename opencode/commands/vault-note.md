---
description: Record durable project decisions and findings as a note in Zedros-Vault.
agent: build
model: opencode-go/hy4-flash#high
---

Record a note in Zedros-Vault about: $ARGUMENTS

1. Read `~/.dotfiles/opencode/note-templates.md` and apply the **Project
   template** in full (Goal, Decisions, Verified, Remaining work, Open
   questions).
2. Determine the project and topic from `$ARGUMENTS` and the current session,
   then follow the shared save contract in
   `~/.dotfiles/opencode/vault-protocol.md`: search curated `*.md` notes,
   place the note under `Projects/<project-slug>/` or extend an existing note
   under a dated heading, use vault frontmatter, show the full note, ask for
   explicit approval before writing, link it from its MOC, and confirm the
   absolute path.
3. Do not commit the vault or touch handoff files.
