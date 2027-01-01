#!/usr/bin/env bash
# Read-only layout guard for the standalone private agent-memory repository.
# Ensures public dotfiles never track private memory as a gitlink or submodule,
# and that a local private checkout points at the expected private origin.
# Unlike the old submodule guard, it never inspects the private repo's HEAD or
# working tree, so sync activity cannot block commits or pushes in .dotfiles.
set -euo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR \
  GIT_OBJECT_DIRECTORY GIT_ALTERNATIVE_OBJECT_DIRECTORIES

REPO="${GUARD_REPO:-$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
MEM="${MEM_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/opencode/agent-memory}"

fail() {
  printf 'memory-layout: %s\n' "$1" >&2
  exit 1
}

if ! git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1; then
  fail "$REPO is not a git repository"
fi

if [[ -n "$(git -C "$REPO" ls-files --stage -- opencode/memory)" ]]; then
  fail "opencode/memory must not be tracked in the public repo"
fi

if [[ -f "$REPO/.gitmodules" ]] && grep -q 'agent-memory\.git' "$REPO/.gitmodules"; then
  fail "private agent-memory must not be registered in .gitmodules"
fi

if [[ -e "$MEM/.git" ]]; then
  origin="$(git -C "$MEM" remote get-url origin 2>/dev/null || true)"
  [[ "$origin" == 'git@github.com:PedroZappa/agent-memory.git' ]] \
    || fail "private memory checkout does not point to agent-memory.git (got '${origin:-none}')"
fi

printf 'memory-layout: ok\n'
