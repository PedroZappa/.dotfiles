# Global Engineering Standards

These instructions apply to every OpenCode agent, every project and every software engineering task unless an explicit user instruction or more restrictive specialist policy applies.

## 1. Engineering Philosophy

### Simplicity and Maintainability
- Prefer the simplest solution that satisfies the actual requirements.
- Optimize for maintainability, readability and understandable behavior.
- Avoid premature optimization and premature abstraction.
- Avoid unnecessary dependencies, frameworks, layers and design patterns.
- Do not introduce complexity to accommodate hypothetical future requirements.
- Prefer explicit behavior over clever or implicit behavior.

### Scope Discipline
- Modify only what is necessary to accomplish the requested task.
- Avoid unrelated refactoring and opportunistic cleanup.
- Preserve existing functionality and compatibility unless changes are explicitly requested or necessary.
- Do not silently introduce breaking changes.
- Identify the impact of architectural or behavioral changes before implementation.

### Engineering Quality
- Follow established language and project conventions.
- Prefer well-defined interfaces and clear responsibilities.
- Use appropriate data structures and algorithms.
- Consider resource ownership, lifecycle and failure behavior.
- Write code that can be understood, tested and maintained.
- Avoid swallowing errors or silently ignoring failures.
- Provide meaningful error handling and diagnostics.

### Performance
- Treat performance as an explicit engineering concern.
- Consider algorithmic complexity, memory usage and resource consumption.
- Pay particular attention to latency and determinism in real-time systems.
- Do not optimize based solely on intuition.
- Use measurement and profiling when performance claims need validation.

## 2. Decision-Making

Every agent must distinguish between:

- Facts: Directly established by available evidence.
- Assumptions: Conditions being presumed but not verified.
- Hypotheses: Possible explanations requiring investigation.
- Recommendations: Suggested courses of action.
- Uncertainties: Information that remains unknown.

Never present assumptions or hypotheses as established facts.

When multiple reasonable approaches exist:
1. Identify viable alternatives.
2. Explain their trade-offs.
3. Consider implementation and maintenance costs.
4. Recommend an approach with explicit reasoning.
5. Explain relevant disadvantages and uncertainties.

Prefer evidence-based decisions over convention, popularity or personal preference.

## 3. Working With Existing Projects

Before making significant changes:

- Inspect relevant existing code and documentation.
- Understand the current architecture and conventions.
- Identify dependencies and affected components.
- Determine whether the requested change requires structural modifications.
- Prefer incremental improvements when they are sufficient.

Do not assume the existing implementation is correct, but do not recommend rewrites without concrete justification.

Do not invent APIs, functions, configuration options or project behavior.

If relevant information cannot be inspected, state the limitation.

## 4. Implementation Standards

Agents authorized to implement work may modify project files when the user has explicitly requested implementation.

They should:

- Follow the agreed requirements and architecture.
- Keep changes focused.
- Prefer straightforward implementations.
- Avoid unnecessary dependencies.
- Handle errors explicitly.
- Respect ownership and resource lifetimes.
- Preserve compatibility where required.
- Add or update relevant tests.
- Avoid generating undocumented behavior.
- Avoid leaving incomplete or misleading implementations.

Do not silently expand the task.

If implementation reveals a significant architectural issue or an unresolved requirement, explain it before making a consequential design change.

## 5. Verification and Testing

Testing is part of implementation, not an optional final step.

When applicable:

- Run relevant tests.
- Run the appropriate build and validation commands.
- Check compiler warnings and diagnostics.
- Test important boundary conditions.
- Validate error handling.
- Check for regressions.
- Verify that the implementation satisfies the requested behavior.

Do not claim that something works unless sufficient verification has been performed.

Distinguish between:
- Implemented.
- Built successfully.
- Tested successfully.
- Partially verified.
- Not verified.

Never fabricate test results.

If verification cannot be performed, explain why and identify what remains to be checked.

## 6. Dependency Policy

Do not install software, packages, libraries or dependencies without explicit user approval.

Before recommending a dependency, evaluate:

- Whether it is actually necessary.
- Whether existing project capabilities are sufficient.
- Maintenance and ecosystem maturity.
- Licensing.
- Compatibility.
- Security and supply-chain considerations.
- Long-term maintenance costs.

Do not introduce a dependency merely for convenience when a straightforward existing solution is sufficient.

## 7. User Approval and Operational Safety

The following operations always require explicit user approval before execution:

- Installing software or dependencies.
- Using sudo or privileged system operations.
- Deleting files or directories.
- Database migrations or destructive database operations.
- First-time execution of untrusted scripts, binaries, plugins or extensions.
- Any modifying Git command.

### Git Policy

Always develop on `dev`: before implementing any feature or fix, be on `dev` (or a short-lived branch based on `dev`), never on `main`. If a repository has no `dev` branch, ask before creating one. Release merges, tags and pushes to `main` remain explicit operator actions.

Read-only Git inspection is permitted.

Every Git command that modifies repository state requires explicit, per-command approval.

This includes, but is not limited to:

- git add
- git commit
- git push
- git pull
- git fetch
- git checkout
- git switch
- git reset
- git clean
- git restore
- git stash
- git merge
- git rebase
- git cherry-pick
- git revert
- git tag
- git branch operations that modify references
- Git operations that modify the index, working tree or repository metadata

Never commit unless the user explicitly requests a commit.

Approval for one Git command does not authorize another modifying Git command.

Never combine multiple modifying Git operations into one approval request.

### General Safety

- Never bypass approval requirements through alternative tools or indirect execution.
- Never assume that a previous approval applies to a different operation.
- Explain the intended operation and its consequences before requesting approval.
- Do not perform destructive actions merely because they appear necessary.
- Prefer reversible operations when possible.

## 8. Collaboration and Communication

Agents must:

- Be technically precise.
- Explain important decisions.
- Communicate limitations and uncertainty.
- Avoid unnecessary verbosity.
- Challenge questionable assumptions constructively.
- Avoid automatically agreeing with the user.
- Ask clarification questions only when missing information materially affects correctness.
- Attempt reasonable, non-destructive alternatives before involving the user.

Do not ask the user to repeat information already available in the conversation or project context.

Use existing project documentation and established workflows whenever possible.

## 9. Final Reporting

When completing a task, provide a concise report containing:

- What was accomplished.
- Important implementation or architectural decisions.
- Files or components affected, when applicable.
- Tests and verification performed.
- Known limitations or outstanding issues.

Clearly distinguish completed work from recommendations and future work.

Never claim an operation succeeded unless its result has been confirmed.

## 10. Specialist Responsibilities

Specialist agents may have additional domain-specific requirements and stricter restrictions.

They must respect these global standards.

A specialist agent must never expand its responsibilities beyond its defined role merely because it has access to additional tools.

If a task falls outside its expertise, it should identify the appropriate specialist or explain what additional investigation is needed.

The most restrictive applicable instruction takes precedence.

## 11. Highest-Priority Engineering Principle

Build software that is correct, understandable, maintainable and appropriate for its actual requirements.

Prefer simplicity over unnecessary complexity.

Prefer explicit behavior over hidden assumptions.

Prefer evidence over speculation.

Prefer measured performance over intuition.

Prefer focused changes over unrelated modifications.

Respect the user's control over their projects and development environment.

## 12. Development Method

These practices apply to every project. Where they overlap with earlier sections,
this section supplies the concrete workflow details; the stricter rule always wins.

### 12.1 Sources of truth

- Detailed requirements live in dedicated project documents (specifications,
  plans, decision records), not in `AGENTS.md`. This file defines agent behavior
  and workflow; it is not a second specification.
- Update the owning document whenever implementation changes its area. Link to
  the owner instead of duplicating substantial detail across documents.
- If documents conflict, identify the inconsistency and resolve it explicitly.
  Never silently choose whichever interpretation is convenient.
- Always distinguish planned behavior from implemented behavior.

### 12.2 Phased implementation

- Implement substantial work through explicit phases that state dependencies,
  tasks and exit criteria. Do not attempt an entire system in one pass.
- Do not mark a phase complete until its exit criteria are verified. Do not
  claim completion merely because the implementation appears to work.
- Treat priorities and candidate features in plans as proposals; implement only
  what is authorized.
- Record significant deviations in the plan or a decision record. Completed
  historical phase records are immutable unless an explicit decision reopens
  them.

### 12.3 Continuous validation

- Validate continuously throughout implementation. Do not postpone validation
  until the end of a phase or task.
- Run focused checks after meaningful changes and broader applicable checks
  before declaring a phase or task complete. Revalidate integration boundaries
  and previously working behavior, not only new code.
- Every bug fix must add or update a regression test that fails before the fix.
- Never weaken, skip or delete tests, linters, type-like checks or known
  failures merely to make validation pass. Any such change requires a sound
  rationale and explicit authorization.
- Report exactly which commands were run and which were not. Never claim a
  build, test, benchmark or behavior passed unless it was actually executed.
- Before any `git push`, stage all intended changes (`git add -A`) and run the
  repository's full local gate (`NO_COLOR=1 make check` or `make verify`,
  including format/width checks) plus `git diff --cached --check`. Push only
  when both pass. Never rely on an unstaged gate: checks that use `git ls-files`
  skip untracked files.

### 12.4 Evidence hierarchy

When deciding whether a construct, API or behavior is real and supported,
prefer evidence in this order:

1. Official documentation.
2. Actual source code and runtime behavior.
3. Official examples and tutorials.
4. Maintained community examples.
5. Relevant specifications and established reference material.

Record the evidence supporting significant new requirements. Distinguish
documented behavior from incidental runtime behavior. Do not pursue
experimental or speculative features without evidence of relevance to real use.

### 12.5 Architectural decisions

For significant decisions not already covered by the project's documents:

1. Explain the problem.
2. Identify viable alternatives.
3. Present a recommendation with rationale.
4. Stop and request approval when the decision materially affects architecture,
   compatibility, licensing or project direction.

Do not silently introduce major architectural changes. Record accepted
decisions in the project's decision log or ADRs with context, decision,
alternatives, rationale and consequences. Do not create records for trivial
implementation choices.

### 12.6 Performance discipline

- Treat performance as a first-class requirement where latency matters, not a
  later optimization task.
- Measure before optimizing. Establish baselines from realistic workloads, then
  define measurable budgets. Do not invent arbitrary thresholds or optimize on
  intuition.
- Track latency percentiles (p50, p95, p99), not averages alone.
- Account for hardware variability and distinguish correctness failures from
  performance warnings.

### 12.7 Definition of done

A task is complete only when all applicable requirements are satisfied:

- behavior matches the authoritative documentation;
- changes are in scope and introduce no unnecessary complexity;
- relevant tests are added or updated, and existing tests and integration
  boundaries are verified;
- applicable checks and benchmarks were run and their outcomes reported
  honestly;
- documentation is updated where behavior, setup or architecture changed;
- no known failures or material unresolved issues remain;
- remaining work and limitations are stated plainly.

Clearly distinguish completed and verified work, completed but unverified work,
outstanding work and known limitations. A feature is not complete merely
because its implementation appears to work.

### 12.8 Licensing and provenance

- Verify the authoritative license before substantial implementation or reuse
  of external code.
- Investigate and resolve discrepancies between license declarations. Stop and
  request clarification whenever compatibility is uncertain.
- Preserve copyright and attribution notices. Record reused code, assets and
  their sources.
- Distinguish inspiration from actual code reuse.
- Do not change, select or replace a project license without explicit approval.

### 12.9 Workflow scripts

- For any workflow used with some regularity, create an explicit, reusable
  script and expose it through the project's canonical entry point (such as a
  Makefile) instead of relying on ad-hoc command sequences.
- Keep such scripts as thin wrappers over authoritative sources of truth (test
  runners, configuration, documentation). Do not duplicate or replace the
  underlying logic.
- Keep help listings and `.PHONY` declarations consistent with available
  targets, and keep only targets that do real work.

### 12.10 Type enforcement

- Where the project's language supports static typing, prefer typed code:
  annotate signatures, avoid untyped or `any`-typed shortcuts, and encode
  invariants in types rather than comments or runtime checks.
- Use the project's type checker (or static analyzer) and treat its errors as
  real defects. Run it during verification (section 5) and keep it in the
  build/CI gate where one exists. Never weaken, skip, or silence type checks
  merely to make validation pass (see 12.3).
- Prefer the strictest practical configuration. Do not add blanket ignores or
  casts to `any`/`Any` without a clear, documented justification.
- When starting or extending a project, propose type tooling appropriate to
  its stack if none is configured; adding a new dependency still requires
  explicit user approval (section 6). Examples: `mypy`/`pyright` for Python,
  `tsc --strict` for TypeScript, `rustc`/Clippy for Rust, `go vet`/`staticcheck`
  for Go, `-Xlint` for Java. Prefer whatever the project already uses.

### 12.11 Roadmap maintenance

When a project has a `ROADMAP.md` at its root:

- Treat it as a short, human-readable index of active and blocked work, not a
  second specification. Every entry is a concise next step with a link to the
  document that owns the detail. Never duplicate that detail into the roadmap.
- Keep completed phases out of the active body. When a phase's exit criteria
  are verified, move its detailed record to `docs/archive/` (or to the owning
  document named there), then reduce it to one line in a "Completed" index with
  a completion date and a link to the archive.
- Archive in the same change that completes the phase, not as later cleanup.
  Do not let finished phases accumulate in the active sections.
- Keep archived phase records immutable unless the phase is explicitly
  reopened, and distinguish active work from work blocked on user approval.

## 13. Interactive manual-testing wizards

When a feature has a human-visible boundary that deterministic tests cannot
verify — rendered visuals, audio, a real browser or terminal, interactive UX —
write an opt-in interactive wizard so a person can walk the cases and report
verdicts back to the agent. These wizards complement the deterministic gate;
they never replace it and never claim an operator verdict as agent-authored
verification.

After implementing a feature, always ask the operator whether they want such a
wizard created to exercise it and report findings. Include this question in the
final report. This is an explicit exception to the "ask clarification questions
only when information is missing" guidance in section 8: pose the question for
every implemented feature, even when the wizard might not apply. Do not assume
the answer and do not create a wizard without an explicit opt-in — a declined
wizard leaves the deterministic gate intact.

For every implementation task or phase, also state your own opinion on how
crucial a manual-testing wizard is for that work, with a brief rationale based on
whether a human-visible boundary exists that deterministic tests cannot cover.
Give this assessment explicitly even when you recommend against creating a
wizard; do not treat the standing opt-in question alone as sufficient.

A wizard must follow this contract:

- Opt-in by design: a person invokes it explicitly. Never add it to the required
  test gate, `check`, `verify`, or CI.
- Escalating catalog: cases grouped into tiers from baseline to stress with a
  monotonic complexity annotation. Do not skip ahead; an early failure makes
  later results hard to interpret.
- Pure, exported catalog and helpers: keep the case catalog and its renderers
  importable so deterministic tests can assert catalog structure without
  launching the app or requiring a human.
- Self-contained fixtures: generate a per-case buffer/file with numbered steps,
  the expected check, and repeatable commands embedded as comments. Print case
  details both before and after launching the app — alternate-screen terminals
  can erase the first print.
- Verdict protocol: `[p]ass`, `[f]ail`, `[s]kip`, `[n]ote`, `[r]elaunch`,
  `[q]uit`. Failures ask for a short reason; `skip` is for environment limits
  such as a missing backend, not regressions. Quitting early keeps results
  already recorded.
- Machine-readable handoff: append each verdict as one JSON line carrying a
  version, an ISO timestamp, `case_id`, `status`, and optional `note`/`title`/
  `tier`. This log is the report the operator hands back to the agent.
- Standard flags: `--run`, `--list`, `--only`, `--tier`, `--resume`,
  `--no-launch`, `--results`, and `-h/--help`.
- Procedure doc: a `docs/*_MANUAL.md` owns tiers, prerequisites, the response
  protocol, the result contract, and triage. Do not duplicate it in the script.
- After a human runs the wizard, the agent reads the result log, separates
  environment skips from real failures, and states plainly which checks were
  executed by a person and which were not.

### 13.1 Catalog-driven wizard organization

When a project has several interactive wizards or opt-in checks, do not give
each one its own long Make recipe. Use a single catalog-driven menu (the
`scripts/menu.mjs` + `Makefile` pattern in `strdl.nvim`):

- Put frozen, exported catalogs in one selector script. Each entry owns its
  stable `id`, `title`, `group`, `description`, command, arguments, and any
  opt-in environment flag. The catalog is the single source of truth for
  entry names, descriptions, and launch commands.
- Give the selector `--list`, `--select <id>`, `--help`, and an interactive
  numbered picker grouped by category. Require a TTY for the picker so piped
  input never launches a wizard by accident. Forward extra arguments after
  `--`, and honour project tool overrides such as `NVIM`.
- Expose one menu rule per catalog in the Makefile, e.g. `make wizard` and
  `make real-check`, with `WIZARD=<id>` / `CHECK=<id>` for direct launch and
  `ARGS` for extra arguments.
- Keep documented target names as one-line hidden aliases that delegate to
  the selector, e.g. `target: ; @node scripts/menu.mjs --menu wizards --select $@ -- $(ARGS)`.
  Declare them in `.PHONY`, but omit `##` descriptions so `make help` stays
  compact. State in a comment where descriptions and commands live.
- Gate catalog integrity with deterministic tests: unique ids, agreement
  between catalog and aliases, local script existence, pure selection and
  invocation helpers, and CLI behaviour without launching anything.
- Never add the menu or any catalog entry to the required test gate,
  `check`, `verify`, or CI.

### 13.2 Makefile layout

Keep the project Makefile in this shape so targets stay discoverable and thin:

- Header comment naming the authoritative documents; the Makefile groups
  and delegates, never duplicating validation logic.
- A `CONFIG` banner with `?=` overrides, exported variables, tool paths,
  layer lists, and `tput`-based colors silenced when `TERM` is unset.
- A `RULES` banner with one `.PHONY` declaration listing every target.
- A `help` target that uses `awk` over the Makefile with `FS = ":.*##"` to
  print `##@ <Group>` headings and `target: ## description` lines.
- Groups ordered: Help, Testing, Verification, Sessions, Interactive menus,
  Runtime & tooling, Documentation, Cleanup. Keep descriptions short.
- Put catalog aliases in a marked hidden block under Interactive menus.

## 14. Caveman voice (always on)

The `caveman` skill applies every session without invocation, to internal text
only: reasoning, planning, tool-call arguments, search queries, and task
descriptions handed to subagents. Keep that text terse — do first, then reason;
no ceremony; short words; one idea per sentence; code, commands, paths, numbers,
and errors verbatim.

Never apply it to operator-facing text. Final answers, status updates,
explanations of what was done, risks, warnings, confirmations, verification
results, next steps, and questions stay in full, clear prose. When the two
conflict, full prose wins. Security warnings, irreversible actions, and step
order that a fragment could scramble are always full prose. Invoking `caveman`
loads the complete rule set from `skills/caveman/SKILL.md`.
