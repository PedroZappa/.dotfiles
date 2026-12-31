# Obsidian Note Templates

Authoritative body specifications for agent-created Obsidian notes. `/formula`,
`/explain`, and `/vault-note` read this file and apply one template in full;
`vault-protocol.md` owns routing, frontmatter, placement, consent, and saving.

## Choosing a template

| Intent | Template | Command |
| --- | --- | --- |
| Learn, explain, or define a concept as a compact, actionable recipe | **Formula** | `/formula <topic>` |
| Understand a complex concept at child, adult, and expert depth | **Explain** | `/explain <topic>` |
| Record durable project decisions, findings, or verified commands | **Project** | `/vault-note <topic>` |

Select one template by intent. Do not merge templates into a single note unless
explicitly asked. Present the full selected body to the user before offering to
save; the save contract in `vault-protocol.md` applies to all three.

## Formula template

Create a concise, high-signal "formula" for the topic.

### Intent

Interpret the request as a request to **learn**, **explain**, or **define** a
concept, skill, tool, or process. Infer the most useful mode from the wording;
if ambiguous, cover the basics clearly without getting bloated.

### Output Format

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

### Rules

- Prioritize clarity, accuracy, and usefulness over length.
- Do not invent facts, APIs, commands, or references. If uncertain, say so plainly.
- Define technical terms the first time they appear.
- Prefer simple language, but do not sacrifice correctness.
- Use examples when they make the concept easier to grasp.
- Avoid filler, generic motivation, and unnecessary jargon.
- Keep the "recipe shortlist" feel: structured, scannable, and actionable.

When saved as a note, record the chosen mode (`learn`, `explain`, or `define`)
in the note's `mode` frontmatter field. Format snapshots and pitfalls as
Obsidian callouts (`> [!summary]`, `> [!warning]`) where helpful.

## Explain template

Explain the topic in the following sections:

## 1. Explain Like I'm a Child
- Use very simple language.
- Avoid technical jargon.
- Explain the fundamental idea using familiar everyday objects or experiences.
- Focus on helping me understand WHAT it is and WHY it exists.

## 2. Explain Like I'm a Normal Adult
- Assume I am an intelligent adult with general knowledge but no specialised expertise in this subject.
- Introduce the relevant terminology and explain it clearly.
- Explain how it works, why it matters, and where it is used.
- Build the explanation logically, step by step.

## 3. Explain Like I'm an Expert
- Provide a technically rigorous explanation.
- Introduce the underlying principles, mechanisms, mathematics, algorithms, or architecture where relevant.
- Explain important implementation details, limitations, trade-offs, and edge cases.
- Use correct technical terminology.
- Include equations, code examples, diagrams, or references where they genuinely improve understanding.

## 4. A Metaphor That Connects Everything
- Create one intuitive, memorable metaphor that captures the core concept.
- Explain how each part of the metaphor maps to the actual technical concept.
- Make sure the metaphor is accurate enough to reinforce understanding without introducing misconceptions.

## 5. Connect the Levels
- Explain how the simple explanation relates to the expert explanation.
- Identify the fundamental idea that remains consistent across all three levels.
- Highlight the most important insight I should remember.

### Teaching Guidelines

- Prioritise understanding over brevity.
- Never assume I understand a technical term just because you introduced it.
- Explain unfamiliar terminology when it first appears.
- Use practical examples wherever possible.
- If the concept involves mathematics, explain the intuition before introducing equations.
- If the concept involves programming, include relevant code examples when useful.
- Distinguish established facts from simplifications or analogies.
- Do not sacrifice technical accuracy to make something easier to understand.

When saved as a note, include the full content of all three explanations, the
metaphor, and "Connect the Levels" — do not summarise, merge, or shorten them.
Use callouts (`> [!summary]`, `> [!info]`) for the metaphor and key insight.

## Project template

Keep the body compact and grounded in what actually happened: **Goal**,
**Decisions** (with rationale), **Verified** (exact commands run and their real
outcomes), **Remaining work**, and **Open questions**. Distinguish implemented,
built, tested, and unverified work; never record an unrun check as passing.

Use `[[wikilinks]]` for related notes and link to authoritative project docs
rather than copying their contents.
