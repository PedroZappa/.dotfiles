#!/usr/bin/env bash
# Enforce the public/private OpenCode split:
# local credentials stay 0600 and machine-local, public dotfiles stay clean,
# and personal memory stays in a standalone private repository.
set -euo pipefail

SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/../.." && pwd)"
source "$SCRIPT_DIR/secret-rules.sh"

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/opencode"
TMPDIR_AUDIT="$(mktemp -d "${TMPDIR:-/tmp}/opencode-sec.XXXXXX")"
trap 'rm -rf "$TMPDIR_AUDIT"' EXIT
failures=0

fail() {
  printf 'FAIL %s\n' "$*" >&2
  failures=$((failures + 1))
}

# 1. Local credential files must never be symlinks into the public repo and
#    must not be group/world readable (including via macOS ACLs).
local_creds=(
  "$CONFIG_HOME/service.json"
  "$CONFIG_HOME"/opencode-notifier*.json
  "$DATA_HOME/auth.json"
  "$DATA_HOME/opencode.db"
  "$DATA_HOME/opencode.db-wal"
  "$DATA_HOME/opencode.db-shm"
)
for f in "${local_creds[@]}"; do
  [[ -e "$f" || -L "$f" ]] || continue
  if [[ -L "$f" ]]; then
    fail "local credential is a symlink: $f"
    continue
  fi
  if [[ "$(uname -s)" == Darwin ]]; then
    mode="$(stat -f '%Lp' "$f")"
    if [[ "$(ls -le "$f")" == *': '* ]]; then
      fail "local credential has ACL entries: $f"
    fi
  else
    mode="$(stat -c '%a' "$f")"
  fi
  if (( (8#$mode & 077) != 0 )); then
    fail "local credential is group/world accessible ($mode): $f"
  fi
done
if (( failures == 0 )); then
  printf 'PASS local OpenCode credential files are 0600 and not symlinks\n'
fi

# 2. Local-only filenames must not be tracked or staged in public dotfiles.
bad="$( { git -C "$REPO" ls-files -z; git -C "$REPO" diff --cached --name-only --diff-filter=ACMRT -z; } | tr '\0' '\n' | grep -E -- "$OPCODE_AUDIT_FORBIDDEN_NAMES" || true )"
if [[ -n "$bad" ]]; then
  fail "local credential filename in public repo: $(printf '%s' "$bad" | tr '\n' ' ')"
else
  printf 'PASS no local OpenCode credential filenames tracked or staged\n'
fi

# 3. Redacted scan of every staged blob in the public repo.
if ! opencode_audit_staged "$REPO" "$TMPDIR_AUDIT"; then
  fail "staged public content failed secret audit"
else
  printf 'PASS no inline credentials in staged public content\n'
fi

# 4. Personal memory must stay outside the public repo in its own private clone.
MEM="$DATA_HOME/agent-memory"
gitlink="$(git -C "$REPO" ls-files --stage opencode/memory)"
if [[ -n "$gitlink" ]]; then
  fail "opencode/memory must not be a gitlink in the public repo"
elif grep -q 'agent-memory\.git' "$REPO/.gitmodules"; then
  fail "private agent-memory must not be registered in .gitmodules"
elif [[ -e "$MEM/.git" ]] && \
     [[ "$(git -C "$MEM" remote get-url origin 2>/dev/null)" != 'git@github.com:PedroZappa/agent-memory.git' ]]; then
  fail "private memory checkout does not point to agent-memory.git"
else
  printf 'PASS personal memory is a standalone private repo\n'
fi

if (( failures > 0 )); then
  printf 'opencode security check: %d failure(s)\n' "$failures" >&2
  exit 1
fi
printf 'opencode security check: passed\n'
