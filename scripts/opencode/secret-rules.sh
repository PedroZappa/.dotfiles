#!/usr/bin/env bash
# Shared secret-audit rules for public dotfiles and the private memory repo.
# Reports file:line locations only; never prints matched secret values.
# Compatible with bash 3.2 (macOS).

OPCODE_AUDIT_FORBIDDEN_NAMES='(^|/)(service\.json|auth\.json|credentials.*|\.env(\..*)?|id_rsa.*|id_ed25519.*|\.npmrc|\.pypirc|.*\.(pem|key|p12|pfx)|opencode\.db(-.*)?|.*\.sqlite(-.*)?|.*\.sync-conflict-.*)$'

OPCODE_AUDIT_RULES=(
  'opencode-api-key|oc_sk_[A-Za-z0-9]'
  'github-token|gh[pousr]_[A-Za-z0-9]{20,}'
  'openai-style-key|sk-(proj-)?[A-Za-z0-9]{16,}'
  'aws-access-key|AKIA[0-9A-Z]{16}'
  'tailscale-key|tskey-[A-Za-z0-9_-]{16,}'
  'slack-token|xox[baprs]-[A-Za-z0-9-]{16,}'
  'google-api-key|AIza[0-9A-Za-z_-]{30,}'
  'private-key-header|-----BEGIN [A-Z ]*PRIVATE KEY-----'
  'password-literal|"password"[[:space:]]*:[[:space:]]*"[^"]+"'
  'secret-assignment|(api[_-]?key|token|secret)[[:space:]]*[:=][[:space:]]*[[:graph:]]{16,}'
  'generic-key-assignment|(^|[[:space:]])(key|appid|passwd|pwd|credential)[[:space:]]*[:=][[:space:]]*[[:punct:]]?[A-Za-z0-9+/=_-]{24,}'
  'bearer-token|Bearer[[:space:]]+[A-Za-z0-9._-]{16,}'
)

OPCODE_AUDIT_MAX_BYTES=1048576

# Audits staged blobs (added/copied/modified/renamed/type-changed) in <repo>.
# Uses a caller-provided temp dir and materializes each blob once.
# Prints FAIL lines to stderr; returns 1 on any failure, 0 otherwise.
opencode_audit_staged() {
  local repo="$1" tmpdir="$2" path size blob label pat hits line failures=0
  local -a paths=()

  git -C "$repo" rev-parse --is-inside-work-tree >/dev/null || return 1
  while IFS= read -r -d '' path; do
    [[ -n "$path" ]] && paths+=("$path")
  done < <(git -C "$repo" diff --cached --name-only --diff-filter=ACMRT -z)

  (( ${#paths[@]} > 0 )) || return 0

  for path in "${paths[@]}"; do
    if printf '%s\n' "$path" | grep -Eq -- "$OPCODE_AUDIT_FORBIDDEN_NAMES"; then
      printf 'FAIL forbidden filename staged: %s\n' "$path" >&2
      failures=$((failures + 1))
    fi
    git -C "$repo" cat-file -e ":$path" 2>/dev/null || continue
    size="$(git -C "$repo" cat-file -s ":$path")"
    if (( size > OPCODE_AUDIT_MAX_BYTES )); then
      printf 'FAIL staged blob over %s bytes (%s): %s\n' "$OPCODE_AUDIT_MAX_BYTES" "$size" "$path" >&2
      failures=$((failures + 1))
    fi
    blob="$tmpdir/blob"
    git -C "$repo" cat-file -p ":$path" > "$blob"
    if ! grep -Iq . "$blob"; then
      continue
    fi
    for rule in "${OPCODE_AUDIT_RULES[@]}"; do
      label="${rule%%|*}"
      pat="${rule#*|}"
      hits="$(grep -inE -- "$pat" "$blob" | cut -d: -f1 | head -5 || true)"
      for line in $hits; do
        printf 'FAIL suspected %s at %s:%s\n' "$label" "$path" "$line" >&2
        failures=$((failures + 1))
      done
    done
  done
  return $(( failures > 0 ))
}
