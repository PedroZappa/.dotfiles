#!/usr/bin/env bash
# Atomic advisory lock shared by the agent-memory sync scripts.
# Uses a symlink whose target is the owner PID; creation is atomic on
# Linux and macOS, avoiding mkdir-then-write TOCTOU races.
# Compatible with bash 3.2.

MEMORY_LOCK=""

memory_lock_acquire() {
  local lock="$1" target
  MEMORY_LOCK=""
  if ln -s "$$" "$lock" 2>/dev/null; then
    MEMORY_LOCK="$lock"
    return 0
  fi
  target="$(readlink "$lock" 2>/dev/null || true)"
  if [[ "$target" =~ ^[1-9][0-9]*$ ]] && kill -0 "$target" 2>/dev/null; then
    return 1
  fi
  # Stale lock: remove only if it still points to the same dead PID.
  if [[ "$(readlink "$lock" 2>/dev/null || true)" == "$target" ]]; then
    rm -f "$lock"
    if ln -s "$$" "$lock" 2>/dev/null; then
      MEMORY_LOCK="$lock"
      return 0
    fi
  fi
  return 1
}

memory_lock_release() {
  local lock="$1" target
  [[ "$MEMORY_LOCK" == "$lock" ]] || return 0
  target="$(readlink "$lock" 2>/dev/null || true)"
  if [[ "$target" == "$$" ]]; then
    rm -f "$lock"
  fi
  MEMORY_LOCK=""
}
