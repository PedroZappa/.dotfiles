#!/usr/bin/env bash
# Regression checks for the standalone private-memory layout guard.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD="$SCRIPT_DIR/memory-layout.sh"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/opencode-layout.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

git -C "$WORK" init -q "$WORK/super"
git -C "$WORK/super" config user.email test@example.com
git -C "$WORK/super" config user.name Test
printf 'public\n' > "$WORK/super/public.txt"
git -C "$WORK/super" add public.txt
git -C "$WORK/super" commit -qm public

expect_pass() {
  if out="$(GUARD_REPO="$WORK/super" MEM_HOME="${TEST_MEM:-$WORK/absent}" "$GUARD" 2>&1)"; then
    printf 'PASS %s\n' "$1"
  else
    printf 'FAIL %s (expected pass): %s\n' "$1" "$out" >&2
    return 1
  fi
}

expect_fail() {
  local name="$1" pattern="$2" out
  if out="$(GUARD_REPO="$WORK/super" MEM_HOME="${TEST_MEM:-$WORK/absent}" "$GUARD" 2>&1)"; then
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

expect_pass 'clean public repo without private checkout'

# Private repo state must never affect public commits or pushes.
git -C "$WORK" init -q "$WORK/mem"
git -C "$WORK/mem" config user.email test@example.com
git -C "$WORK/mem" config user.name Test
printf 'private\n' > "$WORK/mem/note.txt"
git -C "$WORK/mem" add note.txt
git -C "$WORK/mem" commit -qm private
git -C "$WORK/mem" remote add origin git@github.com:PedroZappa/agent-memory.git
printf 'dirty\n' >> "$WORK/mem/note.txt"
if out="$(GUARD_REPO="$WORK/super" MEM_HOME="$WORK/mem" "$GUARD" 2>&1)"; then
  printf 'PASS dirty detached private checkout does not block public repo\n'
else
  printf 'FAIL private state blocked public repo: %s\n' "$out" >&2
  exit 1
fi

TEST_MEM="$WORK/mem"
git -C "$WORK/mem" remote set-url origin git@example.com:someone/else.git
expect_fail 'private checkout with wrong origin is rejected' 'does not point to agent-memory.git'
git -C "$WORK/mem" remote set-url origin git@github.com:PedroZappa/agent-memory.git
expect_pass 'private checkout with correct origin'
unset TEST_MEM

# Reintroducing a gitlink or .gitmodules entry must fail.
git -C "$WORK/super" update-index --add --cacheinfo "160000,$(git -C "$WORK/mem" rev-parse HEAD),opencode/memory"
expect_fail 'memory gitlink in public repo is rejected' 'must not be tracked'
git -C "$WORK/super" update-index --force-remove opencode/memory

cat > "$WORK/super/.gitmodules" <<'EOF'
[submodule "opencode/memory"]
	path = opencode/memory
	url = git@github.com:PedroZappa/agent-memory.git
EOF
expect_fail 'memory entry in .gitmodules is rejected' 'must not be registered'
rm "$WORK/super/.gitmodules"
expect_pass 'recovered clean layout'

if out="$(GIT_DIR="$WORK/super/.git" GIT_INDEX_FILE=.git/index GUARD_REPO="$WORK/super" MEM_HOME="$WORK/absent" "$GUARD" 2>&1)"; then
  printf 'PASS hook env does not leak into guard\n'
else
  printf 'FAIL hook env leaked into guard: %s\n' "$out" >&2
  exit 1
fi
