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
git -C "$WORK" reset -q -- fixture.txt

expect_reject() {
  local name="$1" pattern="$2" out
  if out="$(opencode_audit_staged "$WORK" "$AUDIT_TMP" 2>&1)"; then
    printf 'FAIL %s not rejected\n' "$name" >&2
    return 1
  fi
  if [[ "$out" != *"$pattern"* ]]; then
    printf 'FAIL %s wrong diagnostic (expected %s): %s\n' "$name" "$pattern" "$out" >&2
    return 1
  fi
  printf 'PASS %s rejected by %s\n' "$name" "$pattern"
}

printf '\000KEY=%s\n' "$KEY_32" > "$WORK/binary.txt"
git -C "$WORK" add -- binary.txt
expect_reject 'NUL-prefixed secret blob' 'binary/NUL blob staged'
git -C "$WORK" reset -q -- binary.txt

ln -s "$HOME/.config/opencode/service.json" "$WORK/link"
git -C "$WORK" add -- link
expect_reject 'symlink to local credential' 'symlink staged'
git -C "$WORK" reset -q -- link

printf '%s\n' 'placeholder' > "$WORK/agent_memory_ed25519"
git -C "$WORK" add -- agent_memory_ed25519
expect_reject 'HA deploy key filename' 'forbidden filename staged'
git -C "$WORK" reset -q -- agent_memory_ed25519
