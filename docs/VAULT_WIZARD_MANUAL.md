# Zedros-Vault Wizard Manual

An opt-in interactive check of the vault organization and agent workflow before
real study sessions. This wizard complements the deterministic gate; it is never
part of `make check`, `make verify`, or CI.

## Prerequisites

- Obsidian desktop with `Zedros-Vault` open; `xdg-open` and the
  `x-scheme-handler/obsidian` desktop handler registered.
- An interactive TTY, `node`, and the loaded OpenCode config (`vault`
  reference, `vault-protocol.md`, `note-templates.md`, `vault`,
  `/formula`, `/explain`, `/vault-note`, `/vault-find`, `/vault-health`).
- Baseline figures from
  `~/Documents/Zedros-Vault/Projects/vault-organization/Plan.md`: 1,388 notes,
  455 with frontmatter, 0 duplicate basenames, 715 unresolved link targets
  (997 refs), 320 orphans.

## Tiers

Cases escalate monotonically in `complexity` (1–9). Do not skip ahead: an early
failure makes later verdicts hard to interpret.

| Tier | Focus | Cases |
| --- | --- | --- |
| T1 | Orient and verify: index → MOC → hub, health baseline | t1-index, t1-hub, t1-health |
| T2 | Retrieve and resolve: scoped search, aliases, stub properties | t2-find, t2-alias, t2-stub |
| T3 | Learning loop and write consent: permission prompt, capture, templates, drift | t3-consent, t3-loop, t3-templates, t3-drift |
| T4 | Concept templates and save contract: body fidelity, placement, duplication, refusal | t4-formula-body, t4-explain-body, t4-placement, t4-existing-note, t4-intent-routing, t4-refusal-recovery |

## Running

```sh
make wizard                                   # full interactive walk
make wizard ARGS='--list'                     # list tiers and cases
make wizard ARGS='--only t2-alias --no-launch'
make wizard ARGS='--tier T4'                  # concept templates only
node scripts/opencode/vault-wizard.mjs --run  # direct entry point
```

T4 cases are prompt-driven: the agent reads
`~/.dotfiles/opencode/note-templates.md` and
`~/.dotfiles/opencode/vault-protocol.md`, so a failure there is a template or
save-contract defect, not an Obsidian rendering issue. Only `t4-placement`
requires approving a write; every other T4 case asks you to reject it.

Standard flags: `--run`, `--list`, `--only <ids>`, `--tier <id>`, `--resume`,
`--no-launch`, `--results <file>`, `-h/--help`.

A disposable fixture file is generated per case with numbered steps, the
expected check, and repeatable commands embedded as comments. Case details are
printed both before and after launch because alternate screens can erase the
first print.

## Response protocol

- `[p]ass` — the expected check held.
- `[f]ail` — a real workflow or rendering defect; a short reason is requested.
- `[s]kip` — environment limit only (for example no display or Obsidian
  unavailable), not a regression.
- `[n]ote` — free-form observation; recorded without advancing.
- `[r]elaunch` — repeat the current case's launch and details.
- `[q]uit` — stop early; verdicts recorded so far are kept.

## Result contract

Each verdict appends one JSON line with `version`, an ISO `at` timestamp,
`case_id`, `status`, and optional `note`, `title`, `tier`. Logs default to
`~/.local/share/opencode/vault-wizard-results/<timestamp>.jsonl` or go to
`--results`. `--resume` reconciles every timestamped log in order: a later
`fail` or `skip` overrides an earlier pass; `note` leaves the verdict unchanged.

## Triage

Separate environment skips from real failures. A missing `xdg-open` handler or
headless session is a skip; a broken index link, an unresolved alias, a missing
permission prompt, or link drift is a failure. Compare final `/vault-health`
output with the baseline above, then hand the JSONL log back to the agent for
analysis. Do not commit the result log or any vault changes made during T3.
