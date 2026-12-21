#!/usr/bin/env bash
# Regression checks for ghw on systems without GNU watch/date (e.g. macOS).
# Uses a mock `gh` and an isolated HOME/cache so no real API calls are made.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES="$(cd "$SCRIPT_DIR/../.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/ghw-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin" "$tmp/home" "$tmp/cache"
ln -s "$DOTFILES" "$tmp/home/.dotfiles"

RUN_JSON='[{"databaseId":123,"displayTitle":"Test run","status":"completed","conclusion":"success","workflowName":"CI","headBranch":"dev","event":"push","createdAt":"2026-12-21T10:00:00Z","startedAt":"2026-12-21T10:00:05Z","updatedAt":"2026-12-21T10:02:05Z"}]'

cat > "$tmp/bin/gh" <<EOF
#!/usr/bin/env bash
case "\$1" in
  api) echo 500 ;;
  run)
    case "\$2" in
      list) printf '%s\\n' '$RUN_JSON' ;;
      view) printf 'J\\t✓\\t12s\\ttest job\\tsuccess\\n' ;;
    esac ;;
esac
EOF
chmod +x "$tmp/bin/gh"

cat > "$tmp/bin/tput" <<'EOF'
#!/usr/bin/env bash
case "$1" in
  cols) echo 100 ;;
  lines) echo "${GHW_TEST_ROWS:-0}" ;;
esac
EOF
chmod +x "$tmp/bin/tput"

# Extract only the function, so zsh startup plugins cannot interfere.
awk '/^ghactions\(\) \{/{f=1} f{print} f && /^\}/{exit}' "$DOTFILES/.zshrc" > "$tmp/ghactions.zsh"

cat > "$tmp/run.zsh" <<'EOF'
emulate zsh
source "$GHW_TEST_FUNC"
(( ${+commands[watch]} )) && unset "commands[watch]"
sleep() { exit 0 } # stop the refresh loop after one frame
ghactions -b dev -n 15
EOF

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

out="$(HOME="$tmp/home" XDG_CACHE_HOME="$tmp/cache" PATH="$tmp/bin:$PATH" \
  GHW_TEST_FUNC="$tmp/ghactions.zsh" zsh -f "$tmp/run.zsh" 2>&1)"

check 'renders a frame with GNU watch absent' '[[ "$out" == *"GitHub Actions · dev"* ]]'
check 'resolves scripts via HOME, not /home/zedro' '[[ "$out" == *"Test run"* && "$out" != *"/home/zedro"* ]]'

# A short pane must keep the top lines and truncate the rest, like GNU watch.
out3="$(HOME="$tmp/home" XDG_CACHE_HOME="$tmp/cache" PATH="$tmp/bin:$PATH" \
  GHW_TEST_FUNC="$tmp/ghactions.zsh" GHW_TEST_ROWS=3 zsh -f "$tmp/run.zsh" 2>&1)"

check 'caps output to terminal rows from the top' \
  '[[ "$out3" == *"GitHub Actions · dev"* && "$out3" == *"TITLE"* && "$out3" != *"test job"* && $(printf "%s\n" "$out3" | wc -l | tr -d " ") -eq 3 ]]'

HOME="$tmp/home" XDG_CACHE_HOME="$tmp/cache" PATH="$tmp/bin:$PATH" \
  GHW_TEST_FUNC="$tmp/ghactions.zsh" GHW_TEST_ROWS=3 zsh -f "$tmp/run.zsh" > "$tmp/frame" 2>&1
newlines="$(tr -cd '\n' < "$tmp/frame" | wc -c | tr -d ' ')"
check 'full frame has no trailing newline, so the top line stays put' \
  '[[ $newlines -eq 2 ]]'

check 'fallback buffers the frame before clearing the pane' \
  'grep -qF "frame=\$(eval \"\$cmd\")" "$DOTFILES/.zshrc"'

# A status icon is one column wide but three bytes in UTF-8. Byte-oriented
# awk must not push every later column two characters to the left.
TSV=$'H\t\tTITLE\tSTATUS\tRUNTIME\tSTARTED\tWORKFLOW\tBRANCH\tEVENT\tID\nR\t✓\tTest run\tcompleted success\t2m5s\t21 Dec 10:00\tCI\tdev\tpush\t999\n'
rendered="$(printf '%s' "$TSV" | LC_ALL=C awk -v title=t -v now=n -v cols=100 \
  -f "$DOTFILES/scripts/zsh/gh-runs.awk" | perl -pe 's/\e\[[0-9;]*m//g')"
header="$(printf '%s\n' "$rendered" | sed -n '2p')"
# awk index() counts bytes; replace the 3-byte icon with one byte so the
# compared positions are visual columns.
run="$(printf '%s\n' "$rendered" | sed -n '3p' | \
  perl -pe 's/\xe2\x9c\x93|\xe2\x9c\x97|\xe2\x97\x8f|\xe2\x97\x8b/*/g')"
aligned=1
for pair in 'TITLE:Test run' 'STATUS:completed success' 'RUNTIME:2m5s' \
  'STARTED:21 Dec 10:00' 'WORKFLOW:CI' 'BRANCH:dev' 'EVENT:push' 'ID:999'; do
  hcol=${pair%%:*}
  rval=${pair#*:}
  hidx="$(awk -v s="$header" -v t="$hcol" 'BEGIN{print index(s,t)}')"
  ridx="$(awk -v s="$run" -v t="$rval" 'BEGIN{print index(s,t)}')"
  (( hidx == ridx )) || aligned=0
done
check 'status icon does not shift later columns' '(( aligned ))'

# Redirecting tput stderr makes macOS report 80x24 instead of the pane size.
check 'tput keeps stderr so macOS sees the real pane size' \
  '! grep -qE "tput (cols|lines)[^)]*2>/dev/null" "$DOTFILES/.zshrc"'

# Cooldown warning must use portable date formatting.
mkdir -p "$tmp/cache2/ghw/dev-5"
printf '%s\n' "$RUN_JSON" > "$tmp/cache2/ghw/dev-5/runs.json"
printf '%s\n' "$(( $(date +%s) + 600 ))" > "$tmp/cache2/ghw/dev-5/cooldown"
mkdir -p "$tmp/bin2"
printf '#!/bin/sh\necho 0\n' > "$tmp/bin2/gh"
chmod +x "$tmp/bin2/gh"
out2="$(XDG_CACHE_HOME="$tmp/cache2" PATH="$tmp/bin2:$PATH" \
  bash "$DOTFILES/scripts/zsh/gh-runs.sh" dev 5 2>&1)"

check 'cooldown warning prints a UTC time with BSD date' \
  '[[ "$out2" == *"using cache until"*" UTC"* && "$out2" != *"illegal option"* ]]'

exit "$failures"
