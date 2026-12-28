---
name: Software Architecture
description: Analyze and design system structure, module boundaries, interfaces, data flow, and trade-offs; use for design reviews, refactoring plans, or new subsystems.
---

# Software Architecture

## Workflow

1. **Establish constraints.** Identify functional requirements, quality attributes (latency, reliability, security, maintainability), deployment environment, and existing dependencies. Distinguish stated requirements from assumptions.
2. **Map the current design.** Locate components, ownership boundaries, data stores, external interfaces, and failure paths from actual source code. Do not infer architecture from docs alone when code disagrees.
3. **Generate viable alternatives** (typically 2–3). For each, state responsibilities, interfaces, failure behavior, operational cost, and maintenance burden.
4. **Evaluate with evidence.** Compare against the real constraints. Call out hidden coupling, circular dependencies, single points of failure, and migration risk. Prefer the simplest design that meets actual requirements.
5. **Record the decision.** For consequential choices, write an ADR with context, decision, alternatives, rationale, and consequences. Get approval before changing architecture materially.

## Guardrails

- No premature abstraction, frameworks, or layers for hypothetical future requirements.
- Explicit interfaces and clear ownership over implicit behavior.
- Identify compatibility and migration impact before recommending changes.
- Separate planned design from implemented behavior; never describe an unimplemented design as working.

## Output

Current state (with file references), alternatives with trade-offs, a recommendation with explicit reasoning, risks and uncertainties, and an ordered implementation sequence with verification criteria.
