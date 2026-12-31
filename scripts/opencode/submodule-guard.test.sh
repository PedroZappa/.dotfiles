#!/usr/bin/env bash
# Regression checks for the agent-memory submodule guard.
# Uses disposable git repos so no real submodule or remote is touched.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD="$SCRIPT_DIR/submodule-guard.sh"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/opencode-subguard.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

git -C "$WORK" init -q --bare "$WORK/memory-origin.git"
git -C "$WORK" clone -q "$WORK/memory-origin.git" "$WORK/mem"
git -C "$WORK/mem" config user.email test@example.com
git -C "$WORK/mem" config user.name Test
printf 'base\n' > "$WORK/mem/note.txt"
git -C "$WORK/mem" add note.txt
git -C "$WORK/mem" commit -qm base
git -C "$WORK/mem" branch -M main
git -C "$WORK/mem" push -q -u origin main
BASE="$(git -C "$WORK/mem" rev-parse HEAD)"

git -C "$WORK" init -q "$WORK/super"
git -C "$WORK/super" config user.email test@example.com
git -C "$WORK/super" config user.name Test
git -C "$WORK/super" update-index --add --cacheinfo "160000,$BASE,opencode/memory"
git -C "$WORK/super" commit -qm 'pin memory'
mkdir -p "$WORK/super/opencode"
git -C "$WORK" clone -q "$WORK/memory-origin.git" "$WORK/super/opencode/memory"
MEM="$WORK/super/opencode/memory"
git -C "$MEM" config user.email test@example.com
git -C "$MEM" config user.name Test

expect_pass() {
  if out="$(GUARD_REPO="$WORK/super" "$GUARD" 2>&1)"; then
    printf 'PASS %s\n' "$1"
  else
    printf 'FAIL %s (expected pass): %s\n' "$1" "$out" >&2
    return 1
  fi
}

expect_fail() {
  local name="$1" pattern="$2" out
  if out="$(GUARD_REPO="$WORK/super" "$GUARD" 2>&1)"; then
    printf 'FAIL %s (expected failure): %s\n' "$name" "$out" >&2
    return 1
  fi
  if [[ "$out" == *"$pattern"* ]]; then
    printf 'PASS %s\n' "$name"
  else
    printf 'FAIL %s (wrong diagnostic, expected %s): %s\n' "$name" "$pattern" "$out" >&2
    return 1
  fi
}

expect_pass 'clean main with pushed pin'

printf 'dirty\n' >> "$MEM/note.txt"
expect_fail 'uncommitted submodule content' 'uncommitted changes'
git -C "$MEM" checkout -q -- note.txt

git -C "$MEM" checkout -q --detach HEAD
expect_fail 'detached HEAD' 'not on main'
git -C "$MEM" checkout -q main

printf 'local\n' >> "$MEM/note.txt"
git -C "$MEM" commit -qam 'local coda'
UNPUSHED="$(git -C "$MEM" rev-parse HEAD)"
expect_fail 'unpushed commit on main' 'commits not on origin/main'

git -C "$MEM" reset -q --hard origin/main
git -C "$WORK/super" update-index --cacheinfo "160000,$UNPUSHED,opencode/memory"
expect_fail 'staged gitlink pins unpushed commit' 'staged gitlink pins'
git -C "$WORK/super" update-index --cacheinfo "160000,$BASE,opencode/memory"
expect_pass 'recovered clean state'

# Remediation: allow a commit that replaces a stale HEAD pin with a pushed one.
git -C "$WORK/super" update-index --cacheinfo "160000,$UNPUSHED,opencode/memory"
git -C "$WORK/super" commit -qm 'pin unpushed commit'
expect_fail 'stale HEAD pin' 'superproject HEAD pins'
git -C "$WORK/super" update-index --cacheinfo "160000,$BASE,opencode/memory"
expect_pass 'remediation stage with valid pin'
if out="$(GUARD_MODE=pre-push GUARD_REPO="$WORK/super" "$GUARD" 2>&1)"; then
  printf 'FAIL pre-push ignores stale HEAD pin\n' >&2
  exit 1
else
  printf 'PASS pre-push blocks stale HEAD pin despite staged fix\n'
fi
git -C "$WORK/super" update-index --cacheinfo "160000,$BASE,opencode/memory"

if out="$(GIT_DIR="$WORK/super/.git" GIT_INDEX_FILE=.git/index GUARD_REPO="$WORK/super" "$GUARD" 2>&1)"; then
  printf 'PASS hook env does not leak into submodule\n'
else
  printf 'FAIL hook env leaked into submodule: %s\n' "$out" >&2
  exit 1
fi

git -C "$WORK" init -q "$WORK/empty"
if out="$(GUARD_REPO="$WORK/empty" "$GUARD" 2>&1)"; then
  printf 'PASS missing submodule skipped\n'
else
  printf 'FAIL missing submodule skipped: %s\n' "$out" >&2
  exit 1
fi
