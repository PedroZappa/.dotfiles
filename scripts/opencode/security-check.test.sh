#!/usr/bin/env bash
# Regression checks for the shared secret-audit rules in secret-rules.sh.
# Uses a disposable git repo so no real credentials or staged files are touched.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/secret-rules.sh"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/opencode-secrules.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
git -C "$WORK" init -q
AUDIT_TMP="$WORK/audit"
mkdir -p "$AUDIT_TMP"

KEY_32='0123456789abcdef0123456789abcdef'
KEY_64='abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789+/'

check_detect() {
  local name="$1" content="$2" expect_label="$3" out
  printf '%s\n' "$content" > "$WORK/fixture.txt"
  git -C "$WORK" add -- fixture.txt
  out="$(opencode_audit_staged "$WORK" "$AUDIT_TMP" 2>&1 || true)"
  git -C "$WORK" reset -q -- fixture.txt
  if [[ $out == *"suspected $expect_label at fixture.txt:"* ]]; then
    printf 'PASS %s detected by %s\n' "$name" "$expect_label"
  else
    printf 'FAIL %s not detected (expected %s): %s\n' "$name" "$expect_label" "$out" >&2
    return 1
  fi
}

check_detect 'bare KEY=32hex' "KEY=$KEY_32" 'generic-key-assignment'
check_detect 'uppercase APPID=32hex' "APPID=$KEY_32" 'generic-key-assignment'
check_detect 'uppercase API_KEY' "API_KEY='$KEY_64'" 'secret-assignment'

printf '%s\n' 'KEY="${OPENWEATHER_API_KEY:?set OPENWEATHER_API_KEY}"' > "$WORK/fixture.txt"
git -C "$WORK" add -- fixture.txt
if out="$(opencode_audit_staged "$WORK" "$AUDIT_TMP" 2>&1)"; then
  printf 'PASS env-var reference is not flagged\n'
else
  printf 'FAIL env-var reference flagged: %s\n' "$out" >&2
  exit 1
fi
