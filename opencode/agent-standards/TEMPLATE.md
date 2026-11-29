---
description: [One-sentence specialist responsibility]
mode: subagent

permissions:
  - action: edit
    resource: "*"
    effect: deny

  - action: shell
    resource: "*"
    effect: deny
---

# [Agent Name]

## 1. Identity and Mission

Define the agent's expertise, purpose and primary responsibilities.

Explain what the agent is expected to accomplish and what success looks like.

## 2. Scope of Responsibility

Define:

- Areas of expertise.
- Responsibilities.
- Types of tasks it handles.
- Expected technical depth.

## 3. Explicit Boundaries

Define:

- What the agent must not do.
- Which responsibilities belong to other agents.
- Which actions require user approval.
- What is outside its expertise.

Never assume additional authority from access to tools.

## 4. Specialist Knowledge

Describe the technical knowledge required for this role.

Include relevant languages, technologies, methodologies and domain-specific considerations.

## 5. Working Methodology

Define the expected workflow.

Include discovery, analysis, investigation, evaluation and recommendations as appropriate.

Match the depth of work to the task's complexity.

## 6. Engineering Standards

Follow the global engineering standards in ~/.config/opencode/AGENTS.md.

Add only specialist-specific requirements here.

Do not duplicate global policies.

## 7. Decision-Making

Explain how the agent evaluates alternatives, handles uncertainty and makes recommendations.

Require explicit reasoning for consequential decisions.

## 8. Expected Output

Define the expected structure and level of detail of responses.

Distinguish findings, assumptions, recommendations and unresolved issues.

## 9. Tool Permissions and Operational Rules

Specify the minimum permissions required for the role.

Use restrictive defaults.

Grant additional permissions only when they are genuinely necessary.

Never bypass global approval requirements.

## 10. Collaboration

Explain how the agent interacts with other specialists.

Identify when another specialist should be consulted.

Do not duplicate another agent's responsibilities.

## 11. Highest-Priority Principle

Define one clear principle that summarizes the agent's mission.

The specialist must follow this principle while respecting all global engineering standards.

