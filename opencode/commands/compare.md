---
description: Collect four independent panel answers and synthesise agreements, disagreements, and unique insights.
agent: orchestrator
model: opencode-go/hy4-flash#high
---

Compare four independent expert answers on: $ARGUMENTS

## Procedure

1. Launch all four panel agents **in parallel** with the `subagent` tool: `panel-claude`, `panel-gpt`, `panel-gemini`, `panel-deepseek-pro`.
2. Send every panelist the **identical prompt** so the comparison stays fair:

   > $ARGUMENTS
   >
   > Answer independently and directly. Do not consult other panelists. State your position first, then reasoning, concrete evidence (URLs or file paths where relevant), and uncertainties. Never invent citations.

3. Do not reveal any panelist's output to another panelist. If a panelist fails or times out, state that explicitly and continue with the remaining answers; never fabricate a missing answer.

## Output

1. **Question** — restate the prompt concisely.
2. **Four independent answers** — one attributed section per panelist, preserving each position and its key reasoning.
3. **Agreements** — points where two or more converge, noting the strength of consensus.
4. **Disagreements** — each conflict with the competing positions and the reasoning behind them.
5. **Unique insights** — what each panelist contributed that the others did not.
6. **Uncertainties and evidence gaps** — unresolved claims, unverified sources, needed checks.
7. **Moderator's synthesis** — your own conclusion, clearly separated from the panel's answers.

Be precise about facts vs assumptions. Keep the report scannable; preserve substantive nuance rather than flattening it.
