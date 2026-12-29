#!/usr/bin/env bash
# Sync the private agent-memory submodule with origin/main.
# Runs on Linux and macOS; intended for a timer or manual invocation.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MEM="$REPO/opencode/memory"

if [[ ! -d "$MEM" ]]; then
  printf 'memory-sync: missing %s (run git submodule update --init opencode/memory)\n' "$MEM" >&2
  exit 1
fi
if [[ ! -e "$MEM/.git" ]]; then
  printf 'memory-sync: %s is not a git checkout\n' "$MEM" >&2
  exit 1
fi

GIT_DIR="$(git -C "$MEM" rev-parse --absolute-git-dir)"
LOCK="$GIT_DIR/memory-sync.lock"
if ! mkdir "$LOCK" 2>/dev/null; then
  printf 'memory-sync: another sync is already running\n' >&2
  exit 0
fi
trap 'rmdir "$LOCK" 2>/dev/null || true' EXIT

# Submodule init leaves HEAD detached; commits there would never be pushed.
if ! git -C "$MEM" symbolic-ref -q HEAD >/dev/null; then
  if [[ -n "$(git -C "$MEM" status --porcelain)" ]]; then
    printf 'memory-sync: detached HEAD with local changes; run git -C "%s" checkout main\n' "$MEM" >&2
    exit 1
  fi
  git -C "$MEM" checkout -q main
fi

git -C "$MEM" pull --rebase --autostash origin main
git -C "$MEM" add -A

if git -C "$MEM" diff --cached --quiet; then
  printf 'memory-sync: no local changes\n'
  exit 0
fi

host="$(hostname -s 2>/dev/null || hostname)"
stamp="$(date -u +%Y-%m-%dT%H%MZ)"
git -C "$MEM" commit -q -m "memory: sync ${host} ${stamp}"
git -C "$MEM" push -q origin main
printf 'memory-sync: pushed changes from %s\n' "$host"
