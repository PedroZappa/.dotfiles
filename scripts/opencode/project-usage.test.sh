#!/usr/bin/env bash
# Regression checks for per-project OpenCode usage status + Obsidian usage log.
# Uses a synthetic SQLite DB and disposable dirs; never touches the real DB or vault.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLI="$SCRIPT_DIR/project-usage.mjs"
mkdir -p /tmp/opencode
WORK="$(cd "$(mktemp -d /tmp/opencode/project-usage-test.XXXXXX)" && pwd -P)"
trap 'rm -rf "$WORK"' EXIT

ALPHA="$WORK/alpha"
BETA="$WORK/beta"
NOGIT="$WORK/nogit"
GONE="$WORK/gone"
ELSEWHERE="$WORK/elsewhere"
VAULT="$WORK/vault"
HOME_DIR="$WORK/home"
CFG="$HOME_DIR/.config"
mkdir -p "$ALPHA/.git/info" "$BETA/.git/info" "$NOGIT" "$ELSEWHERE" "$VAULT" "$CFG/opencode"

DB="$WORK/opencode.db"
node - "$DB" "$ALPHA" "$BETA" "$NOGIT" "$GONE" "$ELSEWHERE" <<'NODE'
const { DatabaseSync } = require('node:sqlite')
const [dbPath, alpha, beta, nogit, gone, elsewhere] = process.argv.slice(2)
const db = new DatabaseSync(dbPath)
db.exec(`
  CREATE TABLE project (id TEXT PRIMARY KEY, worktree TEXT NOT NULL);
  CREATE TABLE session_v2 (
    id TEXT PRIMARY KEY, project_id TEXT NOT NULL, directory TEXT NOT NULL,
    model TEXT, agent TEXT, version TEXT, idle_outcome TEXT,
    cost REAL NOT NULL DEFAULT 0,
    tokens_input INTEGER NOT NULL DEFAULT 0, tokens_output INTEGER NOT NULL DEFAULT 0,
    tokens_reasoning INTEGER NOT NULL DEFAULT 0,
    tokens_cache_read INTEGER NOT NULL DEFAULT 0, tokens_cache_write INTEGER NOT NULL DEFAULT 0,
    time_created INTEGER NOT NULL, time_updated INTEGER NOT NULL
  );
`)
db.prepare('INSERT INTO project VALUES (?, ?)').run('pa', alpha)
db.prepare('INSERT INTO project VALUES (?, ?)').run('pb', beta)
db.prepare('INSERT INTO project VALUES (?, ?)').run('pn', nogit)
db.prepare('INSERT INTO project VALUES (?, ?)').run('pgone', gone)
const insert = db.prepare(`INSERT INTO session_v2
  (id, project_id, directory, model, agent, version, idle_outcome,
   cost, tokens_input, tokens_output, tokens_reasoning,
   tokens_cache_read, tokens_cache_write, time_created, time_updated)
  VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`)
const m1 = JSON.stringify({ id: 'hy4-flash', providerID: 'opencode-go', variant: 'high' })
const m2 = JSON.stringify({ id: 'big-pickle', providerID: 'opencode' })
// alpha: two sessions -> 795 tokens, cost 1.5
insert.run('s1', 'pa', alpha, m1, 'build', '2.6.6', 'succeeded',
  1.0, 100, 20, 0, 500, 10, 1700000000000, 1700000100000)
insert.run('s2', 'pa', `${alpha}/subdir`, m2, 'orchestrator', '2.6.6', 'failed',
  0.5, 50, 10, 5, 100, 0, 1700000200000, 1700000300000)
// beta: session cwd differs from worktree -> must still roll into beta
insert.run('s3', 'pb', elsewhere, m1, 'build', '2.5.1', 'succeeded',
  0, 7, 3, 0, 0, 0, 1700000400000, 1700000500000)
// nogit and gone must be skipped
insert.run('s4', 'pn', nogit, m1, 'build', '2.6.6', 'succeeded',
  0, 1, 1, 0, 0, 0, 1700000400000, 1700000500000)
insert.run('s5', 'pgone', gone, m1, 'build', '2.6.6', 'succeeded',
  0, 1, 1, 0, 0, 0, 1700000400000, 1700000500000)
db.close()
NODE

run_cli() {
  env HOME="$HOME_DIR" XDG_CONFIG_HOME="$CFG" DOTFILES="$WORK" \
    PU_MACHINE_ID="${PU_MACHINE_ID:-machine-a}" \
    node "$CLI" "$@"
}

assert_contains() {
  if ! grep -Fq -- "$2" "$1"; then
    printf 'FAIL %s: expected %q\n' "$3" "$2" >&2
    exit 1
  fi
  printf 'PASS %s\n' "$3"
}

# --dry-run reports planned writes without creating files.
DRY="$(run_cli sync --db "$DB" --vault "$VAULT" --dry-run)"
assert_contains <(printf '%s\n' "$DRY") "[dry-run] $ALPHA/.opencode-usage.md" 'dry-run lists alpha'
assert_contains <(printf '%s\n' "$DRY") "2 written, 0 unchanged, 1 skipped (3 projects); vault: 5 written, 0 unchanged" 'dry-run summary'
[[ ! -e "$ALPHA/.opencode-usage.md" ]] || { echo 'FAIL dry-run wrote a file' >&2; exit 1; }
[[ ! -e "$VAULT/Projects/token-usage/Global Usage.md" ]] || { echo 'FAIL dry-run wrote vault note' >&2; exit 1; }
printf 'PASS dry-run leaves filesystem untouched\n'

# symlink invocation must run main() (regression for entry-point guard).
mkdir -p "$WORK/bin"
ln -s "$CLI" "$WORK/bin/project-usage"
LINK_HELP="$(env HOME="$HOME_DIR" "$WORK/bin/project-usage" --help)"
assert_contains <(printf '%s\n' "$LINK_HELP") 'Usage: node scripts/opencode/project-usage.mjs' 'symlink --help works'
if env HOME="$HOME_DIR" "$WORK/bin/project-usage" sync --db "$WORK/missing.db" >/dev/null 2>&1; then
  echo 'FAIL symlink invocation with missing DB must exit 1' >&2; exit 1
fi
printf 'PASS symlink invocation fails loudly on missing DB\n'

# sync writes status files and local git excludes, with 0600 permissions.
OUT="$(run_cli sync --db "$DB" --vault "$VAULT")"
assert_contains <(printf '%s\n' "$OUT") "2 written, 0 unchanged, 1 skipped (3 projects); vault: 5 written, 0 unchanged" 'sync summary'
file_mode="$(node -e 'process.stdout.write((require("node:fs").statSync(process.argv[1]).mode & 0o777).toString(8))' "$ALPHA/.opencode-usage.md")"
[[ "$file_mode" == "600" ]] || { echo 'FAIL file mode is not 0600' >&2; exit 1; }
printf 'PASS status file mode is 0600\n'
assert_contains "$ALPHA/.git/info/exclude" ".opencode-usage.md" 'alpha exclude updated'
assert_contains "$BETA/.git/info/exclude" ".opencode-usage.md.tmp-*" 'beta exclude covers temp files'
[[ ! -e "$ALPHA/.gitignore" ]] || { echo 'FAIL tracked .gitignore was modified' >&2; exit 1; }
printf 'PASS no tracked .gitignore created\n'

ALPHA_FILE="$ALPHA/.opencode-usage.md"
BETA_FILE="$BETA/.opencode-usage.md"
for field in 'sessions: 2' 'input: 150' 'output: 30' 'reasoning: 5' 'cache_read: 600' 'cache_write: 10' 'total: 795' 'cost_usd: 1.5'; do
  assert_contains "$ALPHA_FILE" "$field" "alpha frontmatter $field"
done
assert_contains "$ALPHA_FILE" '| **Total** | **795** |' 'alpha total row'
assert_contains "$BETA_FILE" 'sessions: 1' 'beta session count'
assert_contains "$BETA_FILE" 'total: 10' 'beta token total'
assert_contains "$BETA_FILE" 'may be unpriced or subscription' 'beta zero-cost note'
for field in 'config_signature: ' '| % of total |' '## Efficiency' '## Models used' \
             'opencode-go/hy4-flash (high)' 'opencode/big-pickle' '## Agents' \
             '## Outcomes' '## OpenCode versions' '## Daily activity'; do
  assert_contains "$ALPHA_FILE" "$field" "repo status file $field"
done

# Obsidian vault log: per-project notes, global stats, index, config fingerprint.
NOTES="$VAULT/Projects/token-usage"
ALPHA_NOTE="$NOTES/usage-alpha.md"
GLOBAL_NOTE="$NOTES/Global Usage.md"
INDEX_NOTE="$NOTES/Usage Index.md"
assert_contains "$ALPHA_NOTE" 'type: project-note' 'vault note frontmatter'
assert_contains "$ALPHA_NOTE" 'total: 795' 'vault note totals'
assert_contains "$ALPHA_NOTE" '## Log' 'vault note log section'
assert_contains "$ALPHA_NOTE" 'cfg ' 'vault log records config'
assert_contains "$GLOBAL_NOTE" 'config_signature: ' 'global note config signature'
assert_contains "$GLOBAL_NOTE" 'tokens_per_session: ' 'global note efficiency'
assert_contains "$GLOBAL_NOTE" 'cache_read_ratio: ' 'global note cache ratio'
assert_contains "$GLOBAL_NOTE" '## Config audit log' 'global config audit section'
assert_contains "$INDEX_NOTE" '[[usage-alpha]]' 'index links alpha note'
assert_contains "$INDEX_NOTE" '[[Global Usage]]' 'index links global note'
assert_contains "$GLOBAL_NOTE" '| % of total |' 'global token percentages'
assert_contains "$GLOBAL_NOTE" '## Models used' 'global models section'
assert_contains "$GLOBAL_NOTE" 'opencode-go/hy4-flash (high)' 'model variant label'
assert_contains "$GLOBAL_NOTE" 'opencode/big-pickle' 'second model label'
assert_contains "$GLOBAL_NOTE" '## Agents' 'global agents section'
assert_contains "$GLOBAL_NOTE" '## OpenCode versions' 'global versions section'
assert_contains "$GLOBAL_NOTE" '## Outcomes' 'global outcomes section'
assert_contains "$GLOBAL_NOTE" 'models_used: 2' 'models count in frontmatter'
SNAPSHOT="$NOTES/global-usage.json"
node - "$SNAPSHOT" <<'NODE'
const fs = require('node:fs')
const assert = require('node:assert/strict')
const d = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'))
assert.equal(d.models.length, 2)
assert.equal(d.models[0].model, 'opencode-go/hy4-flash (high)')
assert.equal(d.models[0].tokens.total, 640)
assert.equal(d.models[1].tokens.total, 165)
assert.equal(d.efficiency.tokens, 805)
assert.equal(d.efficiency.sessions, 3)
assert.equal(d.projects.length, 2)
assert.ok(d.agents.some((a) => a.name === 'build'))
assert.ok(d.versions.some((v) => v.name === '2.6.6'))
assert.ok(d.outcomes.some((o) => o.name === 'failed'))
console.log('PASS JSON snapshot has models, agents, versions, outcomes')
NODE

# Re-running sync is idempotent and does not append duplicate log entries.
BEFORE="$(sha256sum "$ALPHA_FILE" "$BETA_FILE" "$ALPHA_NOTE" "$GLOBAL_NOTE")"
OUT="$(run_cli sync --db "$DB" --vault "$VAULT")"
assert_contains <(printf '%s\n' "$OUT") "0 written, 2 unchanged, 1 skipped (3 projects); vault: 0 written, 5 unchanged" 'idempotent summary'
[[ "$BEFORE" == "$(sha256sum "$ALPHA_FILE" "$BETA_FILE" "$ALPHA_NOTE" "$GLOBAL_NOTE")" ]] || { echo 'FAIL files changed on re-sync' >&2; exit 1; }
printf 'PASS re-sync is byte-identical\n'

QUIET="$(run_cli sync --db "$DB" --vault "$VAULT" --quiet)"
[[ -z "$QUIET" ]] || { echo 'FAIL --quiet printed output' >&2; exit 1; }
printf 'PASS --quiet suppresses output\n'

# show reads from the project file, in Markdown or JSON.
assert_contains <(run_cli show "$ALPHA") '# alpha — OpenCode usage' 'show markdown'
SHOW_JSON="$(run_cli show "$ALPHA" --json)"
assert_contains <(printf '%s\n' "$SHOW_JSON") '"total": 795' 'show json tokens'
assert_contains <(printf '%s\n' "$SHOW_JSON") '"sessions": 2' 'show json sessions'

# --root restricts which projects are synced; --no-vault skips vault notes.
rm -f "$ALPHA_FILE"
OUT="$(run_cli sync --db "$DB" --vault "$VAULT" --root "$BETA" --no-vault)"
assert_contains <(printf '%s\n' "$OUT") "0 written, 1 unchanged, 2 skipped (3 projects); vault: 0 written, 0 unchanged" 'root and no-vault restriction'
[[ ! -e "$ALPHA_FILE" ]] || { echo 'FAIL --root wrote outside target' >&2; exit 1; }
printf 'PASS --root and --no-vault restrict writes\n'

# Changed usage appends a new dated log entry; changed config appends an audit row.
node - "$DB" "$ALPHA" <<'NODE'
const { DatabaseSync } = require('node:sqlite')
const db = new DatabaseSync(process.argv[2])
db.prepare(`INSERT INTO session_v2
  (id, project_id, directory, cost, tokens_input, tokens_output, tokens_reasoning,
   tokens_cache_read, tokens_cache_write, time_created, time_updated)
  VALUES ('s6', 'pa', ?, 0.25, 10, 5, 0, 50, 0, 1700000600000, 1700000700000)`)
  .run(process.argv[3])
db.close()
NODE
run_cli sync --db "$DB" --vault "$VAULT" > /dev/null
[[ "$(grep -c '^### ' "$ALPHA_NOTE")" == "1" ]] || { echo 'FAIL duplicate date heading in vault log' >&2; exit 1; }
LOG_BULLETS="$(awk '/^## Log/{f=1;next} f && /^- /{c++} END{print c+0}' "$ALPHA_NOTE")"
[[ "$LOG_BULLETS" == "2" ]] || { echo "FAIL history entry not appended (got $LOG_BULLETS)" >&2; exit 1; }
printf 'PASS vault log appends entry on usage change\n'

printf '{"model":"a"}\n' > "$CFG/opencode/opencode.json"
run_cli sync --db "$DB" --vault "$VAULT" > /dev/null
printf '{"model":"b"}\n' > "$CFG/opencode/opencode.json"
run_cli sync --db "$DB" --vault "$VAULT" > /dev/null
AUDIT_ROWS="$(awk '/^## Config audit log/{f=1;next} f && /^\| 20/{c++} END{print c+0}' "$GLOBAL_NOTE")"
[[ "$AUDIT_ROWS" == "3" ]] || { echo "FAIL config audit log expected 3 rows, got $AUDIT_ROWS" >&2; exit 1; }
printf 'PASS config audit log records config changes\n'

# Error paths and symlink rejection fail loudly.
if run_cli show "$NOGIT" >/dev/null 2>&1; then
  echo 'FAIL show without status file must fail' >&2; exit 1
fi
printf 'PASS show without status file fails\n'
if run_cli sync --db "$WORK/missing.db" >/dev/null 2>&1; then
  echo 'FAIL missing DB must fail' >&2; exit 1
fi
printf 'PASS missing DB fails\n'
BAD_DB="$WORK/bad.db"
node - "$BAD_DB" <<'NODE'
const { DatabaseSync } = require('node:sqlite')
const db = new DatabaseSync(process.argv[2])
db.exec('CREATE TABLE project (id TEXT, worktree TEXT); CREATE TABLE session_v2 (id TEXT);')
db.close()
NODE
ERR="$(run_cli sync --db "$BAD_DB" 2>&1 || true)"
assert_contains <(printf '%s\n' "$ERR") 'Unsupported OpenCode schema' 'unknown schema fails loudly'
printf 'PASS unknown schema fails loudly\n'

printf 'SECRET' > "$WORK/target"
rm -f "$BETA_FILE"
ln -s "$WORK/target" "$BETA_FILE"
if ERR="$(run_cli sync --db "$DB" --vault "$VAULT" 2>&1)"; then
  echo 'FAIL symlinked status file was not rejected' >&2; exit 1
fi
assert_contains <(printf '%s\n' "$ERR") 'Refusing symbolic link' 'symlinked status file rejected'
rm -f "$BETA_FILE"
printf 'PASS symlinked status file rejected\n'

# Multi-machine merge: a second machine's snapshot contributes to shared totals.
GAMMA="$WORK/gamma"
mkdir -p "$GAMMA/.git/info"
DB2="$WORK/opencode-b.db"
node - "$DB2" "$ALPHA" "$GAMMA" <<'NODE'
const { DatabaseSync } = require('node:sqlite')
const [dbPath, alpha, gamma] = process.argv.slice(2)
const db = new DatabaseSync(dbPath)
db.exec(`
  CREATE TABLE project (id TEXT PRIMARY KEY, worktree TEXT NOT NULL);
  CREATE TABLE session_v2 (
    id TEXT PRIMARY KEY, project_id TEXT NOT NULL, directory TEXT NOT NULL,
    model TEXT, agent TEXT, version TEXT, idle_outcome TEXT,
    cost REAL NOT NULL DEFAULT 0,
    tokens_input INTEGER NOT NULL DEFAULT 0, tokens_output INTEGER NOT NULL DEFAULT 0,
    tokens_reasoning INTEGER NOT NULL DEFAULT 0,
    tokens_cache_read INTEGER NOT NULL DEFAULT 0, tokens_cache_write INTEGER NOT NULL DEFAULT 0,
    time_created INTEGER NOT NULL, time_updated INTEGER NOT NULL
  );
`)
db.prepare('INSERT INTO project VALUES (?, ?)').run('pa', alpha)
db.prepare('INSERT INTO project VALUES (?, ?)').run('pg', gamma)
const insert = db.prepare(`INSERT INTO session_v2
  (id, project_id, directory, model, agent, version, idle_outcome,
   cost, tokens_input, tokens_output, tokens_reasoning,
   tokens_cache_read, tokens_cache_write, time_created, time_updated)
  VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`)
const model = JSON.stringify({ id: 'hy4-flash', providerID: 'opencode-go' })
insert.run('b1', 'pa', alpha, model, 'build', '2.6.6', 'succeeded',
  0.5, 200, 50, 0, 0, 0, 1700000800000, 1700000900000)
insert.run('b2', 'pg', gamma, model, 'build', '2.6.6', 'succeeded',
  0.1, 300, 20, 0, 100, 0, 1700000800000, 1700000900000)
db.close()
NODE

MACHINES="$VAULT/Projects/token-usage/_machines"
assert_contains "$MACHINES/machine-a.json" '"machine_id": "machine-a"' 'machine-a snapshot written'
PU_MACHINE_ID=machine-b run_cli sync --db "$DB2" --vault "$VAULT" > /dev/null
[[ -f "$MACHINES/machine-b.json" ]] || { echo 'FAIL machine-b snapshot missing' >&2; exit 1; }
printf 'PASS machine-b snapshot written\n'
assert_contains "$ALPHA_FILE" 'machines: 2' 'repo status file shows 2 machines'
assert_contains "$ALPHA_FILE" 'sessions: 4' 'repo status file merges sessions across machines'
assert_contains "$GLOBAL_NOTE" 'machines: 2' 'global note shows 2 machines'
assert_contains "$INDEX_NOTE" '[[usage-gamma]]' 'machine-b project visible in index'
assert_contains "$ALPHA_NOTE" 'machine-a' 'merged log has machine-a entry'
assert_contains "$ALPHA_NOTE" 'machine-b' 'merged log has machine-b entry'

# Syncthing conflict files in _machines/ are ignored.
printf 'NOT JSON' > "$MACHINES/.sync-conflict-machine-a.json"
OUT="$(PU_MACHINE_ID=machine-b run_cli sync --db "$DB2" --vault "$VAULT")"
assert_contains <(printf '%s\n' "$OUT") "0 written, 3 unchanged, 1 skipped (4 projects); vault: 0 written, 6 unchanged" 'syncthing conflict file ignored'
printf 'PASS syncthing conflict file ignored\n'

# Legacy history from pre-merge vault notes is preserved on migration.
VAULT2="$WORK/vault2"
mkdir -p "$VAULT2/Projects/token-usage"
cat > "$VAULT2/Projects/token-usage/usage-alpha.md" <<EOF
---
id: usage-alpha
type: project-note
created: 2026-12-01
path: $ALPHA
---
# alpha — OpenCode usage

## Log

### 2026-12-01
- 10:00 · 2 sessions · 795 tokens · \$1.50 (provider-reported) · cfg abcdef12
<!-- signature: deadbeef -->
EOF
PU_MACHINE_ID=machine-c run_cli sync --db "$DB" --vault "$VAULT2" > /dev/null
assert_contains "$VAULT2/Projects/token-usage/usage-alpha.md" '· legacy' 'legacy log migrated into machine snapshot'
printf 'PASS legacy history migrated\n'

run_cli --help | grep -q 'Usage: node scripts/opencode/project-usage.mjs'
printf 'PASS --help prints usage\n'
