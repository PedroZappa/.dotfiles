# OpenCode configuration

Global OpenCode V2 configuration managed in this directory and linked into
`~/.config/opencode/` by `scripts/arch/sym.sh`.

## Architecture

All model references use OpenCode Go (`opencode-go/*`) so usage stays within the
Go subscription. A global `provider.use` policy denies every other provider,
including Console pay-as-you-go models. Keep **Use balance** turned off in the
Console's Go subscription settings to prevent pay-as-you-go fallback when Go
limits are reached.

| Layer | Agent(s) | Model | Mode | Role |
| --- | --- | --- | --- | --- |
| Primary orchestration | `claude` (default), `gpt` | `opencode-go/claude-haiku-5-5#xhigh`, `opencode-go/gpt-6-luna#xhigh` | `primary` | Reasoning, delegation, final verification |
| Analysis / implementation | `plan`, `build` | `opencode-go/muse-ember-1.1#medium`, `opencode-go/glm-5.3-flash#high` | `primary` | Read-only analysis and design; implementation and checks |
| Background subagents | `explore`, `general` | `opencode-go/deepseek-v4.1-flash#low`, `opencode-go/kimi-k3.2-flash#high` | `subagent` | Fast codebase search; delegated implementation and testing |
| Panel | `panel-claude`, `panel-gpt`, `panel-gemini`, `panel-deepseek-pro` | `opencode-go/claude-haiku-5-5#high`, `opencode-go/gpt-6-luna#high`, `opencode-go/gemini-4-argon#high`, `opencode-go/deepseek-v4-pro#high` | `all` | Four independent, web-enabled, read-only agents |
| Teaching | `mentor` | `opencode-go/muse-ember-1.1#high` | `primary` | Socratic explanations, opt-in progressive hints, feedback without implementing |

The four panel agents are `mode: all` so they can be selected independently in
the TUI and launched in parallel as subagents. Their permissions deny edits,
shell, subagents, and questions, so panel rounds stay isolated and read-only.

Existing specialist subagents (`architect`, `code-reviewer`, `debugger`,
`performance-engineer`, `security-auditor`, `socrates`, `technical-researcher`,
`test-engineer`) remain available.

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

Existing `/commit_msg`, `/explain`, and `/formula` remain unchanged.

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
