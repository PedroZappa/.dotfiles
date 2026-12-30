#!/usr/bin/env bash
# Regression check for _arduino-cli: typed words must not be eval'd.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/opencode/arduino-comp.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

cat > "$tmp/bin/arduino-cli" <<'EOF'
#!/usr/bin/env bash
printf 'board\n:4\n'
EOF
chmod +x "$tmp/bin/arduino-cli"

PATH="$tmp/bin:$PATH" zsh -c '
  autoload -Uz compinit
  compinit -C -d "$1/zcompdump"
  # Stub completion builtins so the function can run outside a live ZLE context.
  _describe() { :; }
  _tags() { :; }
  compadd() { :; }
  source "$2/completion_zsh/_arduino-cli"
  words=(arduino-cli "\$(touch $1/injected)" board)
  CURRENT=3
  _arduino-cli
' _ "$tmp" "$ROOT" >/dev/null 2>&1

if [[ -e "$tmp/injected" ]]; then
  printf 'FAIL eval executed command substitution in completion words\n' >&2
  exit 1
fi
printf 'PASS completion words are passed as argv, not eval\x27d\n'
