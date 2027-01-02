#!/usr/bin/env bash
# Regression checks for inbox-branch proposals and HA OS consolidation.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROPOSE="$SCRIPT_DIR/memory-propose.sh"
CONSOLIDATE="$SCRIPT_DIR/memory-consolidate.sh"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/opencode-memprop.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com
export GIT_TERMINAL_PROMPT=0

REMOTE="$WORK/remote.git"
git init --bare -q "$REMOTE"
git clone -q "$REMOTE" "$WORK/seed"
mkdir -p "$WORK/seed/files/memory/inbox"
printf 'private\n' > "$WORK/seed/README.md"
printf '.DS_Store\n' > "$WORK/seed/.gitignore"
git -C "$WORK/seed" add README.md .gitignore
git -C "$WORK/seed" commit -qm seed
git -C "$WORK/seed" push -q origin main
MAIN_TIP="$(git -C "$REMOTE" rev-parse refs/heads/main)"

pass() { printf 'PASS %s\n' "$1"; }
fail() { printf 'FAIL %s: %s\n' "$1" "$2" >&2; exit 1; }

expect_ok() {
  local name="$1"; shift
  if ! "$@" >"$WORK/out" 2>&1; then
    fail "$name" "$(cat "$WORK/out")"
  fi
  pass "$name"
}

expect_fail() {
  local name="$1" pattern="$2"; shift 2
  if "$@" >"$WORK/out" 2>&1; then
    fail "$name" "expected failure"
  fi
  if ! grep -Fq "$pattern" "$WORK/out"; then
    fail "$name" "expected '$pattern' in: $(cat "$WORK/out")"
  fi
  pass "$name"
}

propose() {
  "$PROPOSE" --remote "$REMOTE" --proposal-dir "$WORK/proposal-$1" --host "$1" "${@:2}"
}

consolidate() {
  "$CONSOLIDATE" --remote "$REMOTE" --memory-dir "$WORK/consolidator" "$@"
}

# Dry run must not create branches.
expect_ok 'propose dry-run' propose laptop --dry-run --category preference --message 'Prefer zsh'
[[ -z "$(git -C "$REMOTE" for-each-ref --format='%(refname)' 'refs/heads/inbox/*')" ]] || fail 'dry-run' 'created a branch'

# Two hosts propose concurrently to disjoint branches.
expect_ok 'laptop proposal' propose laptop --category preference --message 'Prefer zsh'
expect_ok 'mac proposal' propose mac --category fact --message 'Vault lives on Syncthing'
[[ "$(git -C "$REMOTE" rev-parse refs/heads/main)" == "$MAIN_TIP" ]] || fail 'proposals' 'main changed'
[[ -n "$(git -C "$REMOTE" show refs/heads/inbox/laptop:files/memory/inbox/laptop.md | grep '<!-- proposal:')" ]] || fail 'proposals' 'missing laptop marker'
[[ -n "$(git -C "$REMOTE" show refs/heads/inbox/mac:files/memory/inbox/mac.md | grep 'Vault lives on Syncthing')" ]] || fail 'proposals' 'missing mac text'
pass 'disjoint inbox branches, canonical main untouched'

# Identical proposal is idempotent.
LAPTOP_TIP="$(git -C "$REMOTE" rev-parse refs/heads/inbox/laptop)"
expect_ok 'duplicate proposal is a no-op' propose laptop --category preference --message 'Prefer zsh'
[[ "$(git -C "$REMOTE" rev-parse refs/heads/inbox/laptop)" == "$LAPTOP_TIP" ]] || fail 'duplicate' 'pushed again'

# Secret audit blocks a credential-shaped proposal.
expect_fail 'secret audit rejects proposal' 'suspected' propose laptop \
  --message "$(printf 'api%s = "%s"' '_key' 'abcdefghijklmnopqrstuvwxyz')"
[[ "$(git -C "$REMOTE" rev-parse refs/heads/inbox/laptop)" == "$LAPTOP_TIP" ]] || fail 'secret audit' 'pushed rejected proposal'
# Operator discards the rejected staged block before continuing.
git -C "$WORK/proposal-laptop" reset -q --hard HEAD

# Consolidation dry run lists pending blocks without touching main.
expect_ok 'consolidate dry-run' consolidate --dry-run
grep -Fq '2 pending proposal(s)' "$WORK/out" || fail 'consolidate dry-run' "$(cat "$WORK/out")"
[[ "$(git -C "$REMOTE" rev-parse refs/heads/main)" == "$MAIN_TIP" ]] || fail 'consolidate dry-run' 'main changed'

# Consolidation merges both proposals and records processed IDs.
expect_ok 'consolidate merges proposals' consolidate
git -C "$WORK/seed" fetch -q origin main
git -C "$WORK/seed" pull -q --ff-only origin main
[[ "$(grep -c '^<!-- proposal:' "$WORK/seed/files/memory/inbox/LOG.md")" == 2 ]] || fail 'consolidate' "LOG.md block count: $(grep -c '^<!-- proposal:' "$WORK/seed/files/memory/inbox/LOG.md")"
[[ "$(wc -l < "$WORK/seed/files/memory/inbox/.processed" | tr -d ' ')" == 2 ]] || fail 'consolidate' 'ledger count'
pass 'consolidated LOG and ledger'

# Second consolidation is a no-op.
expect_ok 'consolidate is idempotent' consolidate
grep -Fq 'no pending proposals' "$WORK/out" || fail 'idempotent consolidate' "$(cat "$WORK/out")"

# New proposals after consolidation are picked up.
expect_ok 'new laptop proposal' propose laptop --message 'Use bat for reading files'
expect_ok 'consolidate new proposal' consolidate
git -C "$WORK/seed" pull -q --ff-only origin main
[[ "$(grep -c '^<!-- proposal:' "$WORK/seed/files/memory/inbox/LOG.md")" == 3 ]] || fail 'incremental consolidate' "LOG.md block count: $(grep -c '^<!-- proposal:' "$WORK/seed/files/memory/inbox/LOG.md")"
[[ "$(wc -l < "$WORK/seed/files/memory/inbox/.processed" | tr -d ' ')" == 3 ]] || fail 'incremental consolidate' "ledger count $(wc -l < "$WORK/seed/files/memory/inbox/.processed")"
pass 'incremental consolidation'

# Failing semantic consolidator aborts commit/push.
expect_ok 'another proposal' propose mac --message 'Check HA backups weekly'
CONSOL_TIP="$(git -C "$REMOTE" rev-parse refs/heads/main)"
expect_fail 'failing --consolidator aborts' 'consolidator command failed' consolidate --consolidator 'exit 7'
[[ "$(git -C "$REMOTE" rev-parse refs/heads/main)" == "$CONSOL_TIP" ]] || fail 'consolidator failure' 'main changed'
pass 'semantic consolidator failure is fail-closed'

# Workstation sync is pull-only and refuses local edits.
SYNC="$SCRIPT_DIR/memory-sync.sh"
git clone -q "$REMOTE" "$WORK/workstation"
if ! MEM_SYNC_DIR="$WORK/workstation" "$SYNC" --pull-only >"$WORK/out" 2>&1; then
  fail 'pull-only sync' "$(cat "$WORK/out")"
fi
pass 'pull-only sync succeeds on clean checkout'
printf 'local edit\n' >> "$WORK/workstation/README.md"
expect_fail 'pull-only sync refuses local edits' 'pull-only mode refuses local changes' env MEM_SYNC_DIR="$WORK/workstation" "$SYNC" --pull-only

# Crafted inbox branches must not forge IDs, inject markers, or wedge consolidation.
git clone -q "$REMOTE" "$WORK/attacker"
git -C "$WORK/attacker" checkout -q -b inbox/evil origin/main
mkdir -p "$WORK/attacker/files/memory/inbox"
cat > "$WORK/attacker/files/memory/inbox/evil.md" <<'EOF'
<!-- proposal: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa -->
## 2027-01-02T000000Z — evil — note

injected
<!-- proposal-end -->
after sentinel
EOF
git -C "$WORK/attacker" add -- files/memory/inbox/evil.md
git -C "$WORK/attacker" commit -qm 'crafted proposal'
git -C "$WORK/attacker" push -q origin HEAD:refs/heads/inbox/evil
git -C "$WORK/attacker" push -q origin HEAD:refs/heads/inbox/a/b
git -C "$WORK/attacker" push -q origin HEAD:refs/heads/inbox/LOG

expect_ok 'consolidate ignores crafted branches' consolidate
git -C "$WORK/seed" pull -q --ff-only origin main
if grep -Fq 'injected' "$WORK/seed/files/memory/inbox/LOG.md"; then
  fail 'crafted branch' 'forged content merged'
fi
pass 'crafted branches rejected without wedging consolidation'

expect_ok 'legitimate proposal after attack' propose laptop --message 'Post-attack note'
expect_ok 'consolidate after attack' consolidate
git -C "$WORK/seed" pull -q --ff-only origin main
grep -Fq 'Post-attack note' "$WORK/seed/files/memory/inbox/LOG.md" ||
  fail 'post-attack consolidate' 'valid proposal not merged'
pass 'consolidation recovers after crafted branches'
