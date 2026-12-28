# OpenCode configuration

Global OpenCode V2 configuration managed in this directory and linked into
`~/.config/opencode/` by `scripts/arch/sym.sh`.

## Architecture

All model references use OpenCode Go (`opencode-go/*`) so usage stays within the
Go subscription. A global `provider.use` policy denies every other provider,
including Console pay-as-you-go models. Keep **Use balance** turned off in the
Console's Go subscription settings to prevent pay-as-you-go fallback when Go
limits are reached.

Frontier-tier models are reserved exclusively for interactive orchestration
(`claude` and `gpt`: requirement interpretation, decomposition, delegation,
final verification). Every delegated role — analysis, implementation, teaching,
specialist review, and panelists — uses cheap Go models led by Hy4.1 Flash.

| Layer | Agent(s) | Model | Mode | Role |
| --- | --- | --- | --- | --- |
| Primary orchestration | `claude`, `gpt` | `opencode-go/claude-haiku-5-5#xhigh`, `opencode-go/gpt-6-luna#xhigh` | `primary` | Frontier reasoning, delegation, final verification |
| Analysis / implementation | `plan`, `build` (default) | `opencode-go/hy4-flash#high` | `primary` | Read-only analysis and design; implementation and checks |
| Background subagents | `explore`, `general` | `opencode-go/deepseek-v4.1-flash#low`, `opencode-go/hy4-flash#high` | `subagent` | Fast codebase search; delegated implementation and testing |
| Panel | `panel-claude`, `panel-gpt`, `panel-gemini`, `panel-deepseek-pro` | `opencode-go/hy4-flash#high`, `opencode-go/deepseek-v4.1-flash#high`, `opencode-go/glm-5.3-flash#high`, `opencode-go/mimo-v2.6-flash` | `all` | Four independent, cheap, web-enabled, read-only panelists |
| Teaching | `mentor` | `opencode-go/hy4-flash#high` | `primary` | Socratic explanations, opt-in progressive hints, feedback without implementing |

The four panel agents keep stable IDs for `/compare`, `/council`, and `/evidence`
while running four distinct cheap models; their descriptions name the model
actually in use. They are `mode: all` so they can be selected independently in
the TUI and launched in parallel as subagents. Their permissions deny edits,
shell, subagents, and questions, so panel rounds stay isolated and read-only.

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

Existing `/commit_msg`, `/explain`, and `/formula` now also pin cheap models.

### Command model tiers

Every command declares an explicit `model` in its Markdown frontmatter, because
a command `model` overrides the selected agent's model (`claude` and `gpt` are
`#xhigh` reasoning models). This keeps routine work off expensive models while
preserving the agent's permissions, including `subagent` delegation.

| Tier | Model | Commands |
| --- | --- | --- |
| Mechanical | `opencode-go/hy4-flash` | `/commit`, `/commit_msg`, `/handoff`, `/load-handoff`, `/formula` |
| Synthesis / coordination | `opencode-go/hy4-flash#high` | `/check`, `/diag`, `/open-pr`, `/explain`, `/mentor`, `/compare`, `/council`, `/evidence` |

In `/compare`, `/council`, and `/evidence`, the cheap model runs the moderator
(prompting, anonymising, tallying, synthesising) and the four `panel-*`
subagents use four distinct cheap models, preserving model diversity without
frontier-tier spend. Specialist subagents invoked by `/check`, `/diag`, and
`/evidence` also pin `opencode-go/hy4-flash#high`.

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
