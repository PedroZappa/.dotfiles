---
name: Office Documents
description: Create, inspect, and edit Word, Excel, PowerPoint, and OpenDocument files (.docx, .xlsx, .pptx, .odt, .ods, .odp); use when handling office documents.
---

# Office Documents

## Workflow

1. **Inspect before editing.** Identify the exact format (OOXML zip vs ODF zip vs legacy binary). List the archive contents and read metadata or text to understand structure, templates, and embedded assets. Keep a backup copy before modifying a user document.
2. **Choose the least destructive method.**
   - Prefer existing project tooling and libraries already installed; check availability first and do not install packages without approval.
   - For structural edits to OOXML/ODF, manipulate the XML parts directly with Python's standard library (`zipfile`, `xml.etree.ElementTree`) to preserve styles, media, and relationships.
   - For format conversion or rendering checks, use installed tools such as `libreoffice --headless` or `pandoc` when available.
   - Never treat a `.docx`/`.xlsx`/`.pptx` as plain text or rewrite it from scratch unless the user asks for a new document.
3. **Make targeted changes.** Preserve existing formatting, numbering, formulas, styles, and relationships. Update `[Content_Types].xml` or `META-INF/manifest.xml` only when adding or removing parts.
4. **Validate.** Reopen the file with the appropriate library or tool, confirm the archive is valid, verify the edited content, and render to PDF or text when possible to check layout. Report any fidelity limitations honestly.

## Guardrails

- Preserve formulas and cached values in spreadsheets; do not silently replace formulas with computed numbers.
- Watch for protected sheets, tracked changes, macros, and external links; stop and ask before stripping or bypassing them.
- Never claim visual fidelity without rendering and checking the output.
- Keep original files intact unless the user explicitly asks to overwrite them.
