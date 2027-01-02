# zd-ui roadmap

Owner: `scripts/zd-ui/zd-ui.py` (catalogs in `scripts/zd-ui/{pairs,glyphs,choices}.json`).
All items are proposals; implement one phase at a time and verify with
`scripts/zd-ui/zd-ui.test.sh` and `make check` before starting the next.
Interactive behavior uses fzf `--expect` and stubbed fzf in regression tests;
preserve stub compatibility unless the tests are deliberately updated.

## Active

None of the five planned items remain open; see Completed below and the
smaller cleanups if further work is requested.

## Smaller cleanups

- Unify `?` toggle-preview binding across program, option, and value menus.
- Derive `EXPECTED_SLOTS` from target metadata instead of a separate dict.
- Add a pty-based real-fzf smoke test for `--expect` and `--multi` Tab toggling
  (current coverage is stub-only).
- Guard against config drift between menus and make `write_plan` atomic per
  file so a write failure cannot leave mixed state.

## Completed

### 5. Composable multi-option CLI — 2027-01-02

`--set` and `--diff` now accept repeatable `OPTION=CHOICE` (while keeping the
legacy `OPTION CHOICE` form) and feed `plan_selections` for one combined diff
and a single tmux reload. Added `--plan FILE|-` accepting a JSON object or a
list of `{option, choice}` / `[option, choice]` entries, with `--no-apply`
preview support and fail-closed validation. Verified by
`scripts/zd-ui/zd-ui.test.sh` and `make check`.

### 4. Staged-aware previews — 2027-01-02

Staged choice IDs are passed to fzf preview subprocesses through `ZD_UI_STAGED`
and resolved back to catalog choices in `--preview-program`,
`--preview-option`, and `--preview-choice` (including sibling options read via
`current_pair`). Previews now reflect in-run staged choices instead of only
on-disk config; invalid payloads are ignored. Verified by
`scripts/zd-ui/zd-ui.test.sh` and `make check`.

### 3. Final review/confirm step — 2027-01-02

Added a `review>` fzf menu with the combined diff in its preview window and
`apply / more / cancel` choices (Esc cancels). `more` returns to program
selection with staged choices kept so additional settings can be added without
back navigation. Documented in `--controls` and covered by regression tests.

### 2. Direct jump to the tool menu — 2027-01-02

`Ctrl-G` (`--expect=ctrl-g`) jumps straight from the value or option menu to
the program menu while preserving staged values and pending choices. Added a
`--controls` helper documenting all interactive keys and CLI commands, surfaced
from `--help`. Verified by `scripts/zd-ui/zd-ui.test.sh` and `make check`.

### 1. Incremental back navigation — 2027-01-02

Back from a value menu revisits only that program's option menu; back from an
option menu revisits only the program menu. Unchanged menus and already-staged
values are skipped, `Ctrl-R` in the option menu clears and re-picks selected
options, and removing a program or option prunes its staged values. Verified by
`scripts/zd-ui/zd-ui.test.sh` and `make check`.
