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
| Read-only triage | `scout` | `opencode-go/hy4-flash` | `primary` | Minimal-prompt project state and TODO triage for `/next` |
| Background subagents | `explore`, `general` | `opencode-go/deepseek-v4.1-flash#low`, `opencode-go/hy4-flash#high` | `subagent` | Fast codebase search; delegated implementation and testing |
| Panel | `panel-claude`, `panel-gpt`, `panel-gemini`, `panel-deepseek-pro` | `opencode-go/claude-haiku-5-5#high`, `opencode-go/gpt-6-luna#high`, `opencode-go/gemini-4-argon#high`, `opencode-go/deepseek-v4-pro#high` | `all` | Four independent, web-enabled, read-only panelists matching their names |
| Teaching | `mentor` | `opencode-go/hy4-flash#high` | `primary` | Socratic explanations, opt-in progressive hints, feedback without implementing |
| Music | `composer`, `audio-engineer` | `opencode-go/hy4-flash#high` | `all` | Musical structure and theory; signal chain, mixing/mastering and DSP |

Each `panel-*` agent runs the model family its name states, at `#high` effort to
limit cost. They are `mode: all` so they can be selected independently in the TUI
and launched in parallel as subagents. Their permissions deny edits, shell,
subagents, and questions, so panel rounds stay isolated and read-only.

The new `composer` and `audio-engineer` agents and existing specialist subagents
(`architect`, `code-reviewer`, `debugger`, `performance-engineer`,
`security-auditor`, `socrates`, `technical-researcher`, `test-engineer`)
explicitly pin `opencode-go/hy4-flash#high` so they never inherit a frontier
model from the parent session. Hidden maintenance agents (`compaction`, `title`,
`summary`) are pinned to `opencode-go/hy4-flash` for the same reason.

## Commands

| Command | Purpose |
| --- | --- |
| `/compare` | Four independent answers, then agreements, disagreements, and unique insights |
| `/council` | Three rounds: independent proposals, anonymised criticism, secret ballot; preserves minority opinions |
| `/evidence` | Four parallel literature reviews, source verification, deduplication, uncertainty assessment |
| `/mentor` | Switch to teaching mode (agent `mentor`) |
| `/next` | Read-only project state + TODO triage with a ranked, decision-ready next action |
| `/task` | Pick a row from `/next`'s ranked table, attach rules, and write a task contract before implementation |
| `/check` | Run tests and checks, diagnose failures, fix with regression coverage |
| `/commit` | Structured Conventional Commit after explicit approval |
| `/open-pr` | Draft PR title/body and checklist; no push or creation before approval |
| `/diag` | Read-only Linux diagnosis before proposing reversible fixes |
| `/handoff` | Save structured session context under `~/.local/share/opencode/handoffs/` |
| `/load-handoff` | Restore context and verify live workspace state |
| `/formula` | Compact recipe to learn, explain, or define a topic; optionally save to the vault |
| `/explain` | Three-level explanation plus metaphor; optionally save to the vault |
| `/vault-note` | Record durable project decisions and findings in `Projects/<project-slug>/` |
| `/vault-find` | Scoped read-only search of curated vault `*.md` notes |
| `/vault-health` | Read-only link, frontmatter, and duplicate health report |

`/formula`, `/explain`, and `/vault-note` share one body template catalog
(`note-templates.md`) and one save contract (`vault-protocol.md`). Each command
pins a cheap model; see the tier table below.

### Command model tiers

Every command declares an explicit `model` in its Markdown frontmatter, and
commands that need `subagent` delegation select `orchestrator` rather than
`claude`. This keeps routine work on Hy4.1 Flash while preserving delegation and
ensures the frontier `claude` agent is never shown running a cheap model.

| Tier | Model | Commands |
| --- | --- | --- |
| Mechanical | `opencode-go/hy4-flash` | `/next`, `/commit`, `/handoff`, `/load-handoff`, `/formula` |
| Synthesis / coordination | `opencode-go/hy4-flash#high` | `/task`, `/check`, `/diag`, `/open-pr`, `/explain`, `/mentor`, `/compare`, `/council`, `/evidence` |

In `/compare`, `/council`, and `/evidence`, `orchestrator` runs the moderator
(prompting, anonymising, tallying, synthesising) while the four `panel-*`
subagents run their distinct named models. Specialist subagents invoked by
`/check`, `/diag`, and `/evidence` pin `opencode-go/hy4-flash#high`.

### Token efficiency

- `reusable-kit` is an on-demand skill (`~/.local/share/opencode/agent-memory/skills/reusable-kit.md`
  symlinks to `files/memory/reusable-kit.md`) rather than an always-loaded
  instruction, saving ~1,100 words on every session start.
- `compaction.background` is `false` so unused speculative summaries are not
  billed, and `compaction.keep.tokens` is `8000` (down from `15000`) to resend
  less exact history after compaction; older detail stays in the summary.
- `/next` runs on the read-only `scout` agent with capped tool output and a
  short answer budget; it never delegates, edits, or runs the test gate.

## Skills

`code-review`, `software-architecture`, `tdd`, `office-documents`,
`linux-theming`, and `reusable-kit` provide on-demand expertise alongside the
built-in and Omarchy skills.

## Audio inspection

`composer` and `audio-engineer` share `opencode/scripts/audio-inspect.py`, a
local helper using ffmpeg, numpy, and matplotlib already on the machine. It
reports RMS, peak, crest factor, clipping, tempo, key estimate, band balance,
centroid, rolloff, flatness, zero-crossing rate, and an RMS envelope, and can
render a log-frequency spectrogram PNG for visual inspection. OpenCode
sessions carry text and images only, so this gives both agents measurable
evidence about audio files without sending data off-host or adding
dependencies. Run `python3 ~/.dotfiles/opencode/scripts/audio-inspect.test.py`
for its deterministic regression tests.

## Memory

Personal memory lives in an independent private clone of
`PedroZappa/agent-memory` at `~/.local/share/opencode/agent-memory`. Nothing
from it is tracked in public `.dotfiles` — no gitlink, no submodule pointer.

- `~/.local/share/opencode/files` symlinks to
  `~/.local/share/opencode/agent-memory/files`, so agents read and update the
  private workspace on demand via the `files` reference.
- Personal personality preferences live in
  `~/.local/share/opencode/agent-memory/files/memory/personality.md`, loaded
  into every session via `instructions` in `opencode.json` (path only is
  public, content is private).
- `~/.local/share/opencode/agent-memory/skills/` is added to the global
  `skills` search path so shared skills load automatically on every machine.
- **HA OS is the sole writer to canonical `main`.** `experimental.home_memory`
  is off on workstations (no unattended transcript consolidation or Go quota
  burn there); agents read canonical memory via `instructions` and
  `references.files`.
- Workstations refresh their checkout read-only with
  `make memory-sync` (`scripts/opencode/memory-sync.sh --pull-only`) on a
  systemd user timer (Linux, 15 min) or LaunchAgent (macOS, 30 min). The
  timer refuses local changes; never sync `.git` over Syncthing.
- New durable knowledge is submitted with `make memory-propose ARGS='--message "..."'`
  (`scripts/opencode/memory-propose.sh`, Linux/macOS): an append-only,
  audit-checked block goes to this host's own `inbox/<host>` branch in a
  separate proposal checkout under `~/.local/state/opencode/memory-proposals`.
  Host branches are disjoint, so concurrent workstations never collide.
- On always-on HA OS, `make memory-consolidate`
  (`scripts/opencode/memory-consolidate.sh`, default
  `/share/agent-memory-consolidator`) fetches all `inbox/*` branches, appends
  unseen proposal blocks to `files/memory/inbox/LOG.md`, records processed IDs
  in `files/memory/inbox/.processed`, optionally runs `--consolidator CMD` for
  semantic merging, audits staged content, and pushes `origin/main`. Bootstrap
  the HA OS node with `make memory-ha-bootstrap ARGS='--ha-host <host>
  --ssh-user <user>'` (`scripts/opencode/memory-ha-bootstrap.sh`), which installs
  the scripts under `/share/agent-memory-tools`, generates the GitHub deploy
  key on HA OS, pins GitHub's Ed25519 host key, writes the crontab and HA
  automation snippet, and runs a dry-run.
- `scripts/opencode/memory-audit.sh` (`make check-memory`) runs before every
  memory commit, using shared rules from `scripts/opencode/secret-rules.sh` and
  a pre-commit hook inside the private repo as defense in depth. It rejects
  staged secret-like filenames, blobs over 1 MiB, and inline credential patterns
  (including renamed files), printing only `file:line` locations — never the
  matched secret. A failure aborts the commit and push so the changes stay
  staged for inspection.
- If `home_memory` is enabled on any host, its agent-written skills target
  `~/.config/opencode/skills`, currently symlinked to the public
  `~/.dotfiles/opencode/skills`. Repoint that symlink to
  `~/.local/share/opencode/agent-memory/skills` and load the public skills via
  the `skills` array if those skills must also stay private.

Bootstrap on another machine (Linux or macOS):

1. Run `scripts/setup.sh`. When SSH access to `git@github.com:PedroZappa/agent-memory.git`
   works, it clones the private repo to `~/.local/share/opencode/agent-memory`
   and symlinks `~/.local/share/opencode/files` to its `files/` directory;
   without access, public dotfiles still install cleanly.
2. On the consumer machine, keep `experimental.home_memory` off and add a
   `references.files` entry pointing at `~/.local/share/opencode/files` in
   `~/.config/opencode/opencode.json`. `setup.sh` preserves an existing local
   consumer `opencode.json` instead of replacing it.
3. `setup.sh` installs the memory pre-commit hook and the periodic pull-only
   sync timer (`systemctl --user` on Linux, `~/Library/LaunchAgents` on macOS).
   The timer keeps the private checkout on `main` as a read-only mirror of
   canonical `main`; submit new knowledge via `make memory-propose`.

## Security split

Public in `.dotfiles/opencode/`: `opencode.json` (models, policies, permissions,
agent prompts, paths), `AGENTS.md`, `agents/`, `commands/`, and `skills/`. No
credentials or memory pointers belong here; use `{env:VAR}` or
`{file:~/.secrets/...}` in config if a key is ever needed.

Private in `~/.local/share/opencode/agent-memory` (standalone repo): memory
notes, personal personality, docs, scripts, and shared skills.

Local-only, never linked or committed: `~/.config/opencode/service.json`
(contains the remote service password), `~/.local/share/opencode/auth.json`,
`opencode.db` and its WAL/SHM, `tool-output/`, `snapshot/`, `log/`, and
`opencode-notifier*.json`. All credential files stay mode `0600`.

Enforced by `make check-secrets` (also part of `make check`) and a pre-commit
hook installed by `scripts/setup.sh` via `scripts/opencode/pre-commit`: local
secret filenames are gitignored, mode `0600` is checked, public `opencode/`
files are scanned for inline credentials, and private memory must remain
outside `.dotfiles` (enforced by `scripts/opencode/memory-layout.sh`).

## Syncing

`~/.config/opencode/opencode.json` is a copy of `opencode/opencode.json`
(main keeping it a direct file; `scripts/arch/sym.sh` expects a symlink).
Keep both copies identical when editing. Agent and command Markdown files and
skills are symlinked from `~/.config/opencode/`. Config changes reload live;
use `/reload` or `opencode reload` to force a reload.
