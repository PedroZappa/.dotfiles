#!/usr/bin/env bash
# Regression checks for the portable Strudel update watcher.
# Uses mocked curl/notify-send/osascript and an isolated state directory so no
# real API calls or desktop notifications are made.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES="$(cd "$SCRIPT_DIR/../.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/strudel-updates-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin" "$tmp/state" "$tmp/projects/app" "$tmp/projects/lib"
cat > "$tmp/projects/app/package.json" <<'EOF'
{"dependencies": {"@strudel/core": "1.3.0"}, "optionalDependencies": {"@strudel/repl": "1.4.0"}}
EOF
cat > "$tmp/projects/lib/package.json" <<'EOF'
{"devDependencies": {"@strudel/core": "1.3.0"}, "dependencies": []}
EOF

cat > "$tmp/bin/curl" <<'EOF'
#!/usr/bin/env bash
out="" hdr="" fmt="" etag="" url=""
while (( $# )); do
  case "$1" in
    -o) out=$2; shift 2 ;;
    -D) hdr=$2; shift 2 ;;
    -w) fmt=$2; shift 2 ;;
    -H) [[ "$2" == If-None-Match:* ]] && etag=${2#if-None-Match:}; shift 2 ;;
    -fsSL|-sS) shift ;;
    --connect-timeout|--max-time) shift 2 ;;
    *) url=$1; shift ;;
  esac
done
case "$url" in
  https://strudel.cc/)
    if [[ -n "$etag" && "$etag" == "${TEST_ETAG:-}" ]]; then
      code=304
      body=""
    else
      code=200
      body="<astro-island component-url=\"/_astro/${TEST_BUNDLE:-Repl.B7l_1VKZ}.js\"></astro-island>"
    fi
    [[ -n "$out" ]] && printf '%s' "$body" > "$out"
    [[ -n "$hdr" ]] && printf 'ETag: "%s"\r\n' "${TEST_ETAG:-v1}" > "$hdr"
    [[ -n "$fmt" ]] && printf '%s' "$code"
    ;;
  https://registry.npmjs.org/@strudel/*/latest)
    if [[ "${TEST_FAIL_NPM:-0}" == 1 ]]; then
      printf 'curl: (22) mock failure\n' >&2
      exit 22
    fi
    pkg=${url#https://registry.npmjs.org/@strudel/}
    pkg=${pkg%/latest}
    version=1.0.0
    [[ "$pkg" == core ]] && version=${TEST_CORE_VERSION:-1.3.0}
    [[ "$pkg" == repl ]] && version=${TEST_REPL_VERSION:-1.4.0}
    printf '{"version": "%s"}\n' "$version"
    ;;
  *) printf 'unexpected url: %s\n' "$url" >&2; exit 1 ;;
esac
EOF
cat > "$tmp/bin/notify-send" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$(printf '%s' "$*" | tr '\n' '|')" >> "$TEST_NOTIFY_LOG"
EOF
cat > "$tmp/bin/osascript" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$TEST_OSA_LOG"
EOF
cat > "$tmp/bin/uname" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "${TEST_UNAME:-Linux}"
EOF
chmod +x "$tmp/bin"/*

run() {
  HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" STRUDEL_PROJECTS="$tmp/projects" \
    TEST_NOTIFY_LOG="$tmp/notify.log" TEST_OSA_LOG="$tmp/osa.log" \
    PATH="$tmp/bin:$PATH" bash "$DOTFILES/scripts/strudel/strudel-updates.sh" 2>&1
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

out="$(run)"
check 'baseline records pinned packages without notifying' \
  '[[ "$out" == *"baseline: REPL /_astro/Repl.B7l_1VKZ.js, 2 @strudel/* packages"* && ! -f "$tmp/notify.log" ]]'
check 'baseline prints package versions' \
  '[[ "$out" == *"@strudel/core              1.3.0"* && "$out" == *"@strudel/repl              1.4.0"* ]]'
check 'baseline state has versions and etag' \
  '[[ "$(jq -r ".versions[\"@strudel/core\"]" "$tmp/state/strudel-updates/state.json")" == "1.3.0" && "$(jq -r ".versions[\"@strudel/repl\"]" "$tmp/state/strudel-updates/state.json")" == "1.4.0" && "$(jq -r ".etag" "$tmp/state/strudel-updates/state.json")" == "\"v1\"" ]]'

out="$(run)"
check '304 conditional GET stays quiet on the desktop' \
  '[[ "$out" == *"Strudel up to date"* && ! -f "$tmp/notify.log" ]]'

out="$(TEST_CORE_VERSION=1.4.0 TEST_BUNDLE=Repl.NEW12 TEST_ETAG=v2 run)"
check 'reports both bundle and package changes in one notification' \
  '[[ "$out" == *"Deployed REPL updated: /_astro/Repl.NEW12.js"* && "$out" == *"@strudel/core 1.3.0 -> 1.4.0 (pinned: 1.3.0)"* && "$(wc -l < "$tmp/notify.log" | tr -d " ")" == "1" ]]'
check 'version table flags pins behind upstream' \
  '[[ "$out" == *"@strudel/core              1.4.0  (pinned 1.3.0)"* ]]'
check 'updated etag is persisted' \
  '[[ "$(jq -r ".etag" "$tmp/state/strudel-updates/state.json")" == "\"v2\"" ]]'

out="$(TEST_UNAME=Darwin TEST_REPL_VERSION=1.5.0 run)"
check 'macOS uses osascript with escaped newlines' \
  '[[ -f "$tmp/osa.log" && "$(grep -c "Strudel update" "$tmp/osa.log" | tr -d " ")" == "1" ]] && grep -qF "\\n" "$tmp/osa.log"'

check 'uses portable date format for macOS BSD date' \
  'grep -qF "date -u +%Y-%m-%dT%H%M%SZ" "$DOTFILES/scripts/strudel/strudel-updates.sh" && ! grep -qF "date -Is" "$DOTFILES/scripts/strudel/strudel-updates.sh"'

check 'fetches packages in parallel and uses conditional GET' \
  'grep -qF "xargs -P 8" "$DOTFILES/scripts/strudel/strudel-updates.sh" && grep -qF "If-None-Match:" "$DOTFILES/scripts/strudel/strudel-updates.sh"'

state_before="$(cat "$tmp/state/strudel-updates/state.json")"
out="$(TEST_FAIL_NPM=1 run)" || true
check 'failed npm fetch aborts instead of writing bad state' \
  '[[ "$out" == *"curl: (22) mock failure"* ]] && [[ "$(cat "$tmp/state/strudel-updates/state.json")" == "$state_before" ]]'

check 'zshrc exposes the strudel-updates command' \
  'grep -qF "alias strudel-updates=" "$DOTFILES/.zshrc"'

# A dependency name with shell metacharacters must never reach sh -c.
printf '{"dependencies": {"@strudel/core": "1.3.0", "@strudel/x; touch %s/injected": "1.0.0"}}\n' "$tmp" \
  > "$tmp/projects/lib/package.json"
out="$(run)"
check 'malicious package name is ignored without executing shell' \
  '[[ ! -e "$tmp/injected" && "$out" != *"@strudel/touch"* && "$out" != *"@strudel/x"* ]]'

exit "$failures"
