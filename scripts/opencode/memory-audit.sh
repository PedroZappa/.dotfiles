#!/usr/bin/env bash
# Audit staged changes in the private agent-memory repository before commit.
# Reports file:line locations only; never prints matched secret values.
set -euo pipefail

SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/../.." && pwd)"
source "$SCRIPT_DIR/secret-rules.sh"

MEM="${MEM_AUDIT_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/opencode/agent-memory}"
if [[ ! -e "$MEM/.git" ]]; then
  printf 'memory-audit: private memory checkout not present; skipped\n'
  exit 0
fi

TMPDIR_AUDIT="$(mktemp -d "${TMPDIR:-/tmp}/opencode-mem.XXXXXX")"
trap 'rm -rf "$TMPDIR_AUDIT"' EXIT

if ! opencode_audit_staged "$MEM" "$TMPDIR_AUDIT"; then
  printf 'memory-audit: commit aborted\n' >&2
  exit 1
fi
printf 'memory-audit: passed\n'
