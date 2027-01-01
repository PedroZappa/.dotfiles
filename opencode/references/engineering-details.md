# Development-method details

Detailed rules referenced from `~/.config/opencode/AGENTS.md` §12.9–12.11.
Loaded on demand; the parent `AGENTS.md` owns the always-on summary.

## 12.9 Workflow scripts

- For any workflow used with some regularity, create an explicit, reusable
  script and expose it through the project's canonical entry point (such as a
  Makefile) instead of relying on ad-hoc command sequences.
- Keep such scripts as thin wrappers over authoritative sources of truth (test
  runners, configuration, documentation). Do not duplicate or replace the
  underlying logic.
- Keep help listings and `.PHONY` declarations consistent with available
  targets, and keep only targets that do real work.

## 12.10 Type enforcement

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

## 12.11 Roadmap maintenance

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
