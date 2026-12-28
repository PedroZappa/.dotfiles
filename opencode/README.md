# OpenCode configuration

Global OpenCode V2 configuration managed in this directory and linked into
`~/.config/opencode/` by `scripts/arch/sym.sh`.

## Architecture

All model references use OpenCode Go (`opencode-go/*`) so usage stays within the
Go subscription. A global `provider.use` policy denies every other provider,
including Console pay-as-you-go models. Keep **Use balance** turned off in the
Console's Go subscription settings to prevent pay-as-you-go fallback when Go
limits are reached.

Frontier-tier models are reserved for critical, high-importance interactive
orchestration (`claude` and `gpt`: requirement interpretation, decomposition,
delegation, final verification) and for the four named `panel-*` agents, where
distinct model families are the point of `/compare`, `/council`, and `/evidence`.
Everything else — analysis, implementation, teaching, command coordination,
specialist review, and maintenance — uses cheap Go models led by Hy4.1 Flash.

| Layer | Agent(s) | Model | Mode | Role |
| --- | --- | --- | --- | --- |
| Primary orchestration | `claude`, `gpt` | `opencode-go/claude-haiku-5-5#xhigh`, `opencode-go/gpt-6-luna#xhigh` | `primary` | Critical, high-importance orchestration only |
| Command coordination | `orchestrator` | `opencode-go/hy4-flash#high` | `primary` | Cheap command moderation with subagent delegation |
| Analysis / implementation | `plan`, `build` (default) | `opencode-go/hy4-flash#high` | `primary` | Read-only analysis and design; implementation and checks |
| Background subagents | `explore`, `general` | `opencode-go/deepseek-v4.1-flash#low`, `opencode-go/hy4-flash#high` | `subagent` | Fast codebase search; delegated implementation and testing |
| Panel | `panel-claude`, `panel-gpt`, `panel-gemini`, `panel-deepseek-pro` | `opencode-go/claude-haiku-5-5#high`, `opencode-go/gpt-6-luna#high`, `opencode-go/gemini-4-argon#high`, `opencode-go/deepseek-v4-pro#high` | `all` | Four independent, web-enabled, read-only panelists matching their names |
| Teaching | `mentor` | `opencode-go/hy4-flash#high` | `primary` | Socratic explanations, opt-in progressive hints, feedback without implementing |

Each `panel-*` agent runs the model family its name states, at `#high` effort to
limit cost. They are `mode: all` so they can be selected independently in the TUI
and launched in parallel as subagents. Their permissions deny edits, shell,
subagents, and questions, so panel rounds stay isolated and read-only.

Existing specialist subagents (`architect`, `code-reviewer`, `debugger`,
`performance-engineer`, `security-auditor`, `socrates`, `technical-researcher`,
`test-engineer`) explicitly pin `opencode-go/hy4-flash#high` so they never
inherit a frontier model from the parent session. Hidden maintenance agents
(`compaction`, `title`, `summary`) are pinned to `opencode-go/hy4-flash` for the
same reason.

## Commands

| Command | Purpose |
| --- | --- |
| `/compare` | Four independent answers, then agreements, disagreements, and unique insights |
| `/council` | Three rounds: independent proposals, anonymised criticism, secret ballot; preserves minority opinions |
| `/evidence` | Four parallel literature reviews, source verification, deduplication, uncertainty assessment |
| `/mentor` | Switch to teaching mode (agent `mentor`) |
| `/check` | Run tests and checks, diagnose failures, fix with regression coverage |
| `/commit` | Structured Conventional Commit after explicit approval |
| `/open-pr` | Draft PR title/body and checklist; no push or creation before approval |
| `/diag` | Read-only Linux diagnosis before proposing reversible fixes |
| `/handoff` | Save structured session context under `~/.local/share/opencode/handoffs/` |
| `/load-handoff` | Restore context and verify live workspace state |

Existing `/explain` and `/formula` now also pin cheap models.

### Command model tiers

Every command declares an explicit `model` in its Markdown frontmatter, and
commands that need `subagent` delegation select `orchestrator` rather than
`claude`. This keeps routine work on Hy4.1 Flash while preserving delegation and
ensures the frontier `claude` agent is never shown running a cheap model.

| Tier | Model | Commands |
| --- | --- | --- |
| Mechanical | `opencode-go/hy4-flash` | `/commit`, `/handoff`, `/load-handoff`, `/formula` |
| Synthesis / coordination | `opencode-go/hy4-flash#high` | `/check`, `/diag`, `/open-pr`, `/explain`, `/mentor`, `/compare`, `/council`, `/evidence` |

In `/compare`, `/council`, and `/evidence`, `orchestrator` runs the moderator
(prompting, anonymising, tallying, synthesising) while the four `panel-*`
subagents run their distinct named models. Specialist subagents invoked by
`/check`, `/diag`, and `/evidence` pin `opencode-go/hy4-flash#high`.

## Skills

`code-review`, `software-architecture`, `tdd`, `office-documents`, and
`linux-theming` provide on-demand expertise alongside the built-in and
Omarchy skills.

## Syncing

`~/.config/opencode/opencode.json` is a copy of `opencode/opencode.json`
(main keeping it a direct file; `scripts/arch/sym.sh` expects a symlink).
Keep both copies identical when editing. Agent and command Markdown files and
skills are symlinked from `~/.config/opencode/`. Config changes reload live;
use `/reload` or `opencode reload` to force a reload.
