#!/usr/bin/env bash
# Enforce the public/private OpenCode split:
# local credentials stay 0600 and machine-local, public dotfiles stay clean,
# and personal memory stays in the private submodule.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/opencode"
failures=0

fail() {
  printf 'FAIL %s\n' "$*" >&2
  failures=$((failures + 1))
}

# 1. Local credential files must never be symlinks into the public repo, and
#    must not be group/world readable.
for f in "$CONFIG_HOME/service.json" "$DATA_HOME/auth.json" "$DATA_HOME/opencode.db"; do
  [[ -e "$f" ]] || continue
  if [[ -L "$f" ]]; then
    fail "local credential is a symlink: $f"
    continue
  fi
  if [[ "$(uname -s)" == Darwin ]]; then
    mode="$(stat -f '%Lp' "$f")"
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
secret_names='(^|/)(service\.json|auth\.json|opencode\.db($|-)|opencode-notifier.*\.json)$'
bad="$( { git -C "$REPO" ls-files; git -C "$REPO" diff --cached --name-only; } | grep -E "$secret_names" || true )"
if [[ -n "$bad" ]]; then
  fail "local OpenCode credential file in public repo: $bad"
else
  printf 'PASS no local OpenCode credential files tracked or staged\n'
fi

# 3. No inline credentials in public OpenCode config, agents, commands, skills.
credential_pattern='oc_sk_[A-Za-z0-9]|gh[pousr]_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9]{16,}|AKIA[0-9A-Z]{16}|"password"[[:space:]]*:|Bearer[[:space:]]+[A-Za-z0-9._-]{16,}'
files="$(git -C "$REPO" ls-files opencode | grep -v '^opencode/memory$' || true)"
bad=""
if [[ -n "$files" ]]; then
  bad="$(printf '%s\n' "$files" | xargs grep -nE "$credential_pattern" || true)"
fi
if [[ -n "$bad" ]]; then
  fail "possible credential in public opencode files: $bad"
else
  printf 'PASS no inline credentials in public opencode files\n'
fi

# 4. Personal memory must remain a gitlink to the private repo.
gitlink="$(git -C "$REPO" ls-files --stage opencode/memory)"
if [[ "$gitlink" != 160000\ * ]]; then
  fail "opencode/memory is not a submodule gitlink"
elif ! grep -q 'url = git@github.com:PedroZappa/agent-memory.git' "$REPO/.gitmodules"; then
  fail "opencode/memory does not point to the private repo"
else
  printf 'PASS personal memory is a private submodule\n'
fi

if (( failures > 0 )); then
  printf 'opencode security check: %d failure(s)\n' "$failures" >&2
  exit 1
fi
printf 'opencode security check: passed\n'
