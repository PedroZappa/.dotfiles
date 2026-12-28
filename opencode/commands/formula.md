---
description: Give a concise recipe-style formula to learn, explain, or define something
model: opencode-go/hy4-flash
---

Create a concise, high-signal "formula" for: $ARGUMENTS

## Intent

Interpret `$ARGUMENTS` as a request to **learn**, **explain**, or **define** a concept, skill, tool, or process. Infer the most useful mode from the wording; if ambiguous, cover the basics clearly without getting bloated.

## Output Format

Use these sections, keeping the response compact and practical:

## 1. Formula Snapshot
- **Topic:** the subject in plain language.
- **Mode:** Learn / Explain / Define (pick the best fit).
- **One-line definition:** a precise, plain-language definition.

## 2. Core Idea
- Explain the essential idea in 2-4 short bullets.
- Include why it matters or when it is used.
- Distinguish established facts from analogies or simplifications.

## 3. Prerequisites
- List the minimum concepts, tools, or context needed before starting.
- If none are truly required, say "No strict prerequisites" and list helpful background instead.

## 4. Formula Steps
Provide a short, ordered recipe. This is the main deliverable.
- Use 4-8 steps unless the topic genuinely requires fewer or more.
- Each step should have a **bold action/title** and a brief explanation.
- Make steps concrete and sequenced: what to do first, next, and why.
- For "learn" requests, bias toward practice and progression.
- For "explain" requests, bias toward mental model and mechanism.
- For "define" requests, bias toward boundaries, key properties, and examples/non-examples.

## 5. Common Pitfalls
- List 2-5 common mistakes, misconceptions, or failure modes.
- Keep each item specific and actionable.

## 6. Quick Check
- Provide 3-5 quick questions, checks, or mini-exercises that confirm understanding.
- Include expected direction/answers briefly where useful.

## 7. Next Step
- Give one practical next action the user can take immediately.

## Rules

- Prioritize clarity, accuracy, and usefulness over length.
- Do not invent facts, APIs, commands, or references. If uncertain, say so plainly.
- Define technical terms the first time they appear.
- Prefer simple language, but do not sacrifice correctness.
- Use examples when they make the concept easier to grasp.
- Avoid filler, generic motivation, and unnecessary jargon.
- Keep the "recipe shortlist" feel: structured, scannable, and actionable.

## 8. Obsidian Note (optional)

After presenting the formula, ask whether I want to save it as an Obsidian note.

If I agree:
- Resolve the vault path from the `OBSIDIAN_VAULT_PATH` environment variable. If it is unset or empty, tell me and ask whether to save in the current working directory instead.
- Save the note under an appropriate subfolder inside the vault, defaulting to `Formulas/` unless a clearly better existing folder is obvious. Create the folder if needed.
- Name the file after the topic in Title Case with a `.md` extension (for example, `Vector Embeddings.md`). Sanitize characters that are invalid in filenames.
- If a file with that name already exists, ask whether to overwrite it, choose a different name, or cancel.
- Format as Obsidian-friendly Markdown:
  - YAML frontmatter with `tags`, `created` (today's date), `aliases`, and `mode` (`learn`, `explain`, or `define`).
  - A single `# H1` title.
  - Keep the full formula content; do not summarize or omit sections.
  - Use `[[wikilinks]]` for key concepts that could link to other notes.
  - Use callouts where helpful, such as `> [!summary]` for the snapshot and `> [!warning]` for pitfalls.
- Show the complete note content before saving.
- Confirm the saved path when done.
