#!/usr/bin/env bash
# Refresh the standalone private agent-memory repository from origin/main.
# Workstations are read-only by default; --allow-write is an explicit escape
# hatch that still runs the fail-closed secret audit before pushing.
# Runs on Linux and macOS; intended for a timer or manual invocation.
set -euo pipefail

SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/memory-lock.sh"
MEM="${MEM_SYNC_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/opencode/agent-memory}"
PULL_ONLY=1

case "${1:-}" in
  --pull-only)   PULL_ONLY=1; shift ;;
  --allow-write) PULL_ONLY=0; shift ;;
  "") ;;
  *) printf 'memory-sync: unknown option: %s\n' "$1" >&2; exit 1 ;;
esac

export GIT_TERMINAL_PROMPT=0
export GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh -o BatchMode=yes -o ConnectTimeout=10}"

if [[ ! -e "$MEM/.git" ]]; then
  printf 'memory-sync: missing %s (run scripts/setup.sh or clone PedroZappa/agent-memory.git)\n' "$MEM" >&2
  exit 1
fi

GIT_DIR="$(git -C "$MEM" rev-parse --absolute-git-dir)"
LOCK="$GIT_DIR/memory-sync.lock"

if ! memory_lock_acquire "$LOCK"; then
  printf 'memory-sync: another sync is already running\n' >&2
  exit 0
fi
trap 'memory_lock_release "$LOCK"' EXIT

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
MEM_AUDIT_REQUIRED=1 MEM_AUDIT_DIR="$MEM" "$SCRIPT_DIR/memory-audit.sh"

stamp="$(date -u +%Y-%m-%dT%H%MZ)"
git -C "$MEM" commit -q -m "memory: sync ${stamp}"
git -C "$MEM" push -q origin main
printf 'memory-sync: pushed memory changes\n'
