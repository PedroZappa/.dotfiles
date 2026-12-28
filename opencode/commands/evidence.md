---
description: Run four parallel literature reviews, then verify sources, deduplicate studies, and assess uncertainty.
agent: orchestrator
model: opencode-go/hy4-flash#high
---

Build an evidence review on: $ARGUMENTS

## Phase 1 — Four Parallel Literature Reviews

Launch `panel-claude`, `panel-gpt`, `panel-gemini`, `panel-deepseek-pro` **in parallel** with the identical prompt:

> $ARGUMENTS
>
> Conduct an independent web-enabled literature review. Return a numbered list of study records, each with: title, authors, year, venue/publication, URL or DOI, study design, sample/population, key findings, and limitations. Prefer primary sources and peer-reviewed studies; label preprints, reports, and secondary commentary explicitly. Never invent citations, URLs, authors, numbers, or quotes — mark anything you cannot verify as unverified.

Do not share outputs between panelists. If a panelist fails, report it and continue.

## Phase 2 — Source Verification

For every cited study, fetch the URL or DOI and check that the source exists and that title, authors, year, and reported findings match. You may delegate verification to `technical-researcher`. Classify each as **Verified**, **Partially verified**, **Unverifiable**, or **Contradicted**, with the exact URL checked and the discrepancy if any. Drop fabricated or unverifiable claims from the synthesis and list them separately.

## Phase 3 — Study Deduplication

Merge records referring to the same study (same DOI, or matching title and author set, including preprint/journal pairs) into one canonical record. Note which reviews surfaced it. Keep distinct cohorts, follow-ups, and analyses separate.

## Phase 4 — Uncertainty Assessment

Assess: strength of evidence by study design, consistency of findings, conflicts and their likely causes, sample and population limits, recency and publication bias, and what new evidence would change the conclusion. Give an explicit confidence rating (**High / Moderate / Low**) with justification.

## Output

1. **Question and scope**
2. **Canonical verified studies** — compact table with citations and links
3. **Excluded, unverified, or contradicted sources** — with reasons
4. **Synthesis** — what the evidence supports, with study references
5. **Uncertainty assessment** — conflicts, limitations, confidence rating
6. **References** — full citations with URLs or DOIs

Distinguish established findings from hypotheses and recommendations throughout.
