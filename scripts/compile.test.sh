#!/usr/bin/env bash
# Regression checks for compile.sh privilege and shebang handling.
# Stubs sudo/make and uses disposable fixtures so no privileged or injected
# command can affect the host.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES="$(cd "$SCRIPT_DIR/.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/compile-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/proj"

for cmd in sudo make; do
  cat > "$tmp/bin/$cmd" <<EOF
#!/usr/bin/env bash
printf '%s %s\n' "$cmd" "\$*" >> "$tmp/executed.log"
EOF
done
chmod +x "$tmp/bin"/*

run() {
  PATH="$tmp/bin:$PATH" sh "$DOTFILES/scripts/compile.sh" "$1" >/dev/null 2>&1 || true
}

failures=0
check() {
  local label=$1 expr=$2
  if eval "$expr"; then
    printf 'PASS %s\n' "$label"
  else
    printf 'FAIL %s\n' "$label" >&2
    failures=$((failures + 1))
  fi
}

printf '#ifndef X_H\n#define X_H\n#endif\n' > "$tmp/proj/sample.h"
run "$tmp/proj/sample.h"
check 'header files never invoke sudo make install' \
  '[[ ! -e "$tmp/executed.log" ]]'

printf '#!/usr/bin/env bash\ntouch %s/shebang-ran\n' "$tmp" > "$tmp/proj/sample.unknown"
run "$tmp/proj/sample.unknown"
check 'valid env shebang executes the file' '[[ -e "$tmp/shebang-ran" ]]'

printf '#!/bin/bash; touch %s/injected\n' "$tmp" > "$tmp/proj/evil.unknown"
run "$tmp/proj/evil.unknown"
check 'shebang metacharacters do not execute' '[[ ! -e "$tmp/injected" ]]'

exit "$failures"
