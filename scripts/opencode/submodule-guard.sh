#!/usr/bin/env bash
# Read-only guard for the private agent-memory submodule.
# Fails when the main repo would commit or push a gitlink pinning a commit
# that is dirty, detached, or unavailable on the submodule's origin/main.
# Local submodule state (branch, cleanliness, pushed HEAD) is checked only
# when the gitlink is staged or in pre-push, so unrelated superproject work
# is not blocked while a private memory sync is in progress. Pin validation
# still runs on every commit and push.
# Used by scripts/opencode/pre-commit, pre-push and `make check-submodule`.
set -euo pipefail

# Git hooks export superproject-relative GIT_DIR/GIT_INDEX_FILE; clear them so
# `git -C "$MEM"` discovers the submodule's own repository instead.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR \
  GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES

REPO="${GUARD_REPO:-$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
MEM="$REPO/opencode/memory"

if [[ ! -e "$MEM/.git" ]]; then
  printf 'submodule-guard: %s not initialized; skipped\n' "$MEM"
  exit 0
fi

GIT_DIR="$(git -C "$MEM" rev-parse --absolute-git-dir)"

fail() {
  printf 'submodule-guard: %s\n' "$1" >&2
  printf 'submodule-guard: reconcile opencode/memory on main and push it first\n' >&2
  exit 1
}

pinned_head="$(git -C "$REPO" ls-tree HEAD opencode/memory | awk 'NF == 4 && $2 == "commit" {print $3}')"
pinned_index="$(git -C "$REPO" ls-files --stage -- opencode/memory | awk '$1 == "160000" {print $2}')"

# A staged gitlink different from HEAD is a pointer-update commit: validate
# the new target rather than blocking the commit that repairs a stale pin.
updating_pin=0
if [[ -n "$pinned_index" && "$pinned_index" != "$pinned_head" ]]; then
  updating_pin=1
fi

check_pin() {
  local label="$1" sha="$2"
  [[ -n "$sha" && "$sha" != 0000000000000000000000000000000000000000 ]] || return 0
  git -C "$MEM" merge-base --is-ancestor "$sha" origin/main \
    || fail "$label pins $sha, which is not on memory origin/main"
}

if [[ "$updating_pin" -eq 1 || "${GUARD_MODE:-check}" == "pre-push" ]]; then
  for state in rebase-merge rebase-apply; do
    [[ -e "$GIT_DIR/$state" ]] && fail "rebase in progress in $MEM"
  done

  branch="$(git -C "$MEM" symbolic-ref -q --short HEAD || true)"
  [[ "$branch" == "main" ]] || fail "memory submodule HEAD is not on main (got '${branch:-detached}')"

  status="$(git -C "$MEM" status --porcelain --untracked-files=no)"
  [[ -z "$status" ]] || fail "uncommitted changes in $MEM"

  git -C "$MEM" rev-parse --verify -q refs/remotes/origin/main >/dev/null \
    || fail "origin/main missing in $MEM (fetch first)"

  git -C "$MEM" merge-base --is-ancestor HEAD origin/main \
    || fail "memory submodule HEAD has commits not on origin/main (push first)"
fi

if [[ "$updating_pin" -eq 0 || "${GUARD_MODE:-check}" == "pre-push" ]]; then
  check_pin "superproject HEAD" "$pinned_head"
fi
check_pin "staged gitlink" "$pinned_index"

printf 'submodule-guard: ok\n'
