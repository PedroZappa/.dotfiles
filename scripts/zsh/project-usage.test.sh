#!/usr/bin/env bash
# Regression checks for the `pu` / `opencode` convenience shell layer.
# Uses stub commands on an isolated HOME and PATH; never runs the real CLI or OpenCode.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p /tmp/opencode
WORK="$(mktemp -d /tmp/opencode/pu-shell-test.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

HOME_DIR="$WORK/home"
mkdir -p "$HOME_DIR/.local/bin" "$HOME_DIR/.cache"
cat > "$HOME_DIR/.local/bin/project-usage" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$WORK/calls"
printf 'STUB: %s\n' "\$*"
EOF
cat > "$HOME_DIR/.local/bin/opencode" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$WORK/opencode_calls"
exit "\${STUB_RC:-0}"
EOF
chmod +x "$HOME_DIR/.local/bin/project-usage" "$HOME_DIR/.local/bin/opencode"

OUT="$(env HOME="$HOME_DIR" PATH="$HOME_DIR/.local/bin:$PATH" \
  XDG_CACHE_HOME="$HOME_DIR/.cache" DOTFILES="$WORK" zsh -f -c "
  source $SCRIPT_DIR/project-usage.zsh
  pu sync --dry-run
  pu
  rm -f "$HOME_DIR/.cache/project-usage/last-sync"
  opencode run hello
  opencode run again
  echo rc=\$?
")"

for expected in 'STUB: sync --dry-run' 'STUB: show' 'rc=0'; do
  if ! grep -Fq -- "$expected" <<< "$OUT"; then
    printf 'FAIL missing output %q\n' "$expected" >&2
    exit 1
  fi
  printf 'PASS output %s\n' "$expected"
done

for expected in 'sync --dry-run' 'show' 'sync --quiet'; do
  if ! grep -Fxq -- "$expected" "$WORK/calls"; then
    printf 'FAIL missing call %q\n' "$expected" >&2
    exit 1
  fi
  printf 'PASS invoked project-usage %s\n' "$expected"
done

[[ "$(grep -Fc 'sync --quiet' "$WORK/calls")" == "1" ]] || {
  echo 'FAIL auto-sync was not throttled within interval' >&2; exit 1
}
printf 'PASS auto-sync throttled within interval\n'
[[ "$(grep -Fc 'run hello' "$WORK/opencode_calls")" == "1" ]] || {
  echo 'FAIL opencode wrapper did not call command opencode' >&2; exit 1
}
printf 'PASS opencode wrapper delegates cleanly\n'

RC_OUT="$(env HOME="$HOME_DIR" PATH="$HOME_DIR/.local/bin:$PATH" \
  XDG_CACHE_HOME="$HOME_DIR/.cache" DOTFILES="$WORK" STUB_RC=7 zsh -f -c "
  source $SCRIPT_DIR/project-usage.zsh
  opencode run hello
  echo rc=\$?
")"
grep -Fq 'rc=7' <<< "$RC_OUT" || { echo 'FAIL opencode exit code not preserved' >&2; exit 1; }
printf 'PASS opencode exit code preserved\n'

: > "$WORK/calls"
env HOME="$HOME_DIR" PATH="$HOME_DIR/.local/bin:$PATH" \
  XDG_CACHE_HOME="$HOME_DIR/.cache" DOTFILES="$WORK" PU_SYNC_INTERVAL=0 \
  zsh -f -c "
  source $SCRIPT_DIR/project-usage.zsh
  opencode run one
  opencode run two
" >/dev/null
[[ "$(grep -Fc 'sync --quiet' "$WORK/calls")" == "2" ]] || {
  echo 'FAIL PU_SYNC_INTERVAL=0 should force both syncs' >&2; exit 1
}
printf 'PASS PU_SYNC_INTERVAL=0 forces every sync\n'
