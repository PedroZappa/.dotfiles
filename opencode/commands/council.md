---
description: Run a three-round anonymised council (proposals, peer criticism, secret ballot) preserving minority opinions.
agent: orchestrator
model: opencode-go/hy4-flash#high
---

Convene the four-agent council on: $ARGUMENTS

Run **three rounds in strict order**. Launch the four panelists (`panel-claude`, `panel-gpt`, `panel-gemini`, `panel-deepseek-pro`) in parallel in each round. Never let a panelist see which author or model produced any proposal or vote.

## Round 1 — Independent Proposals

Send every panelist the identical prompt:

> $ARGUMENTS
>
> Propose a concrete, self-contained solution or recommendation. State your position, reasoning, trade-offs, risks, and uncertainties. Do not consult other panelists.

Collect the four proposals. Assign anonymous labels **A, B, C, D** in a shuffled order. Keep the author-to-label mapping private; do not include it in any panelist prompt or in the final report.

## Round 2 — Anonymised Peer Criticism

Send all four labelled proposals (A–D, no attributions, shuffled order) to each panelist with:

> Critique each anonymised proposal A–D: identify flawed assumptions, weaknesses, risks, and overlooked alternatives, and note its strongest point. Do not write a new proposal or consult other panelists.

Collect the critiques and keep them attributed only to labels, never to authors.

## Round 3 — Secret Ballot

Send the anonymised proposals A–D and the anonymised critiques to each panelist with:

> Cast one secret vote for exactly one proposal (A, B, C, or D) with a brief rationale, and state any dissenting view you want preserved even if your proposal loses. Do not try to infer authorship.

Collect all four ballots privately. Tally the votes yourself. Do **not** reveal which panelist cast which vote, and do not let panelists see each other's ballots. If there is a tie, report it plainly rather than inventing a tie-breaker.

## Output

1. **Question**
2. **Round 1 — Proposals** (A–D, anonymised, faithful summaries with key details)
3. **Round 2 — Peer criticism** (organised by proposal label)
4. **Round 3 — Secret ballot** (tally only, no ballot-to-author mapping)
5. **Decision** — winning proposal with rationale, or tie
6. **Preserved minority opinions** — every dissenting view and losing proposal's distinctive insight, verbatim where substantive; never smooth away dissent
7. **Moderator's verification** — confirm identical Round 1 prompts, anonymity in Rounds 2–3, round order, and any panelist failure.

Moderate only; do not substitute your own proposal for the council's unless explicitly asked.
