#!/usr/bin/env bash
# Sync the standalone private agent-memory repository with origin/main.
# Runs on Linux and macOS; intended for a timer or manual invocation.
set -euo pipefail

SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MEM="${MEM_SYNC_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/opencode/agent-memory}"
PULL_ONLY=0

case "${1:-}" in
  --pull-only) PULL_ONLY=1; shift ;;
  "") ;;
  *) printf 'memory-sync: unknown option: %s\n' "$1" >&2; exit 1 ;;
esac

export GIT_TERMINAL_PROMPT=0
export GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10"

if [[ ! -e "$MEM/.git" ]]; then
  printf 'memory-sync: missing %s (run scripts/setup.sh or clone PedroZappa/agent-memory.git)\n' "$MEM" >&2
  exit 1
fi

GIT_DIR="$(git -C "$MEM" rev-parse --absolute-git-dir)"
LOCK="$GIT_DIR/memory-sync.lock"

acquire_lock() {
  if mkdir "$LOCK" 2>/dev/null; then
    printf '%s\n' "$$" > "$LOCK/pid"
    return 0
  fi
  if [[ -f "$LOCK/pid" ]] && kill -0 "$(cat "$LOCK/pid")" 2>/dev/null; then
    printf 'memory-sync: another sync is already running\n' >&2
    return 1
  fi
  rm -rf "$LOCK"
  if mkdir "$LOCK" 2>/dev/null; then
    printf '%s\n' "$$" > "$LOCK/pid"
    return 0
  fi
  printf 'memory-sync: could not acquire lock\n' >&2
  return 1
}

if ! acquire_lock; then
  exit 0
fi
trap 'rm -rf "$LOCK"' EXIT

for state in rebase-merge rebase-apply; do
  if [[ -e "$GIT_DIR/$state" ]]; then
    printf 'memory-sync: rebase in progress; resolve it before syncing\n' >&2
    exit 1
  fi
done

# Detached HEAD commits would never be pushed.
if ! git -C "$MEM" symbolic-ref -q HEAD >/dev/null; then
  if [[ -n "$(git -C "$MEM" status --porcelain --untracked-files=no)" ]]; then
    printf 'memory-sync: detached HEAD with local changes; run git -C "%s" checkout main\n' "$MEM" >&2
    exit 1
  fi
  git -C "$MEM" checkout -q main
fi

if (( PULL_ONLY )); then
  if [[ -n "$(git -C "$MEM" status --porcelain)" ]]; then
    printf 'memory-sync: pull-only mode refuses local changes; use make memory-propose to submit new knowledge\n' >&2
    exit 1
  fi
  git -C "$MEM" checkout -q main
  git -C "$MEM" pull -q --ff-only origin main
  printf 'memory-sync: pulled canonical main (read-only)\n'
  exit 0
fi

# Stage known content paths before the pull so untracked notes participate
# in --autostash and arbitrary files are never swept into a commit.
stage_paths=()
for p in README.md .gitignore files docs scripts skills; do
  [[ -e "$MEM/$p" ]] && stage_paths+=("$p")
done
if (( ${#stage_paths[@]} > 0 )); then
  git -C "$MEM" add -- "${stage_paths[@]}"
fi
git -C "$MEM" pull --rebase --autostash origin main

if git -C "$MEM" diff --cached --quiet; then
  printf 'memory-sync: no local changes\n'
  exit 0
fi

git -C "$MEM" diff --cached --check
"$SCRIPT_DIR/memory-audit.sh"

stamp="$(date -u +%Y-%m-%dT%H%MZ)"
git -C "$MEM" commit -q -m "memory: sync ${stamp}"
git -C "$MEM" push -q origin main
printf 'memory-sync: pushed memory changes\n'
