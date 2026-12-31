#!/usr/bin/env bash
# Regression checks for the read-only vault health report.
# Uses a disposable fixture vault so the real vault is never touched.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/opencode-vault-health.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/CodeX" "$WORK/Literature" "$WORK/Inbox" "$WORK/.obsidian" "$WORK/.git"
printf -- '---\ntags:\n  - c\n---\n# A\nA longer note about C data types and memory.\n[[B]] [[B|alias]] [[Alias C]] [[Missing]]\n' > "$WORK/CodeX/A.md"
: > "$WORK/CodeX/B.md"
printf -- '---\naliases:\n  - Alias C\n---\n# C\nA longer note referenced through an alias in frontmatter.\n' > "$WORK/CodeX/C.md"
printf '# Untitled one\n' > "$WORK/CodeX/Untitled.md"
printf '# Untitled two\n' > "$WORK/Literature/Untitled.md"
printf '# Raw\n' > "$WORK/Inbox/raw.md"
printf 'ignored\n' > "$WORK/.obsidian/ignore.md"
printf 'ignored\n' > "$WORK/.git/ignore.md"
printf 'PNG' > "$WORK/CodeX/image.png"

REPORT="$WORK/report.json"
node "$SCRIPT_DIR/vault-health.mjs" --vault "$WORK" --json > "$REPORT"
node - "$REPORT" <<'NODE'
const assert = require('node:assert/strict')
const fs = require('node:fs')
const d = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'))
assert.equal(d.totalNotes, 6)
assert.equal(d.frontmatterNotes, 2)
assert.equal(d.emptyNotes, 1)
assert.equal(d.shortNotes, 3)
assert.equal(d.duplicateBasenames.length, 1)
assert.equal(d.duplicateBasenames[0].name, 'Untitled.md')
assert.equal(d.totalLinks, 4)
assert.equal(d.notesWithLinks, 1)
assert.equal(d.unresolvedTargets, 1)
assert.equal(d.unresolvedRefs, 1)
assert.equal(d.topUnresolved[0].name, 'missing')
assert.equal(d.topHubs[0].name, 'CodeX/B.md')
assert.equal(d.topHubs[0].count, 1)
assert.ok(d.topHubs.some((h) => h.name === 'CodeX/C.md' && h.count === 1))
console.log('PASS fixture metrics are exact')
NODE

node "$SCRIPT_DIR/vault-health.mjs" --help | grep -q 'Usage: node vault-health.mjs'
printf 'PASS --help prints usage\n'

if node "$SCRIPT_DIR/vault-health.mjs" --vault >/dev/null 2>&1; then
  printf 'FAIL --vault without a value must fail\n' >&2
  exit 1
fi
printf 'PASS --vault without a value fails cleanly\n'

if node "$SCRIPT_DIR/vault-health.mjs" --vault "$WORK/missing" >/dev/null 2>&1; then
  printf 'FAIL missing vault directory must fail\n' >&2
  exit 1
fi
printf 'PASS missing vault directory fails cleanly\n'
