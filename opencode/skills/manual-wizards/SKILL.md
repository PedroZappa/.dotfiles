---
name: Interactive Manual-Testing Wizards
description: Create or run opt-in interactive wizards that exercise human-visible boundaries (rendered visuals, audio, browser or terminal UX) and report operator verdicts; load when asked to create, review, or run a wizard or catalog-driven menu.
---

# Interactive manual-testing wizards

Full contract referenced from `~/.config/opencode/AGENTS.md` §13; loaded when
building or running an opt-in wizard.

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

## Catalog-driven wizard organization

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

## Makefile layout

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
