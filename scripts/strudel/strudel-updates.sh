#!/usr/bin/env bash
# Check the live Strudel REPL (strudel.cc) and all official @strudel/* packages
# pinned in the local STRUDEL projects for newer published versions.
# Portable across Linux and macOS; used by the systemd timer and the
# `strudel-updates` zsh command.
set -euo pipefail

PROJECTS="${STRUDEL_PROJECTS:-${REPOS:-$HOME/C0D3}/STRUDEL}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/strudel-updates"
STATE_FILE="$STATE_DIR/state.json"
LOG_FILE="$STATE_DIR/check.log"
mkdir -p "$STATE_DIR"
work="$(mktemp -d "${TMPDIR:-/tmp}/strudel-updates.XXXXXX")"
trap 'rm -rf "$work"' EXIT

stamp() {
  date -u +%Y-%m-%dT%H%M%SZ
}

# Print the published version of every pinned @strudel/* package, noting any
# version skew with the local projects.
print_versions() {
  awk -F'\t' '
    NR == FNR { pinned[$1] = $2; next }
    {
      note = ""
      if ($1 in pinned && pinned[$1] != $2) note = "  (pinned " pinned[$1] ")"
      printf "  %-26s %s%s\n", $1, $2, note
    }
  ' "$work/pins.tsv" "$work/versions.tsv" | sort -k1,1
}

notify() {
  local message=$1 escaped
  case "$(uname -s)" in
    Darwin)
      escaped=$message
      escaped=${escaped//\\/\\\\}
      escaped=${escaped//\"/\\\"}
      escaped=${escaped//$'\n'/\\n}
      osascript -e "display notification \"$escaped\" with title \"Strudel update\"" >/dev/null
      ;;
    *)
      if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Strudel REPL" -u normal "Strudel update" "$message"
      else
        printf 'strudel-updates: notify-send not found; see %s\n' "$LOG_FILE" >&2
        return 1
      fi
      ;;
  esac
}

# Emit "package<TAB>pinned_version" for every @strudel/* dependency in the
# projects, ignoring installed node_modules and build output.
collect_pins() {
  local file
  while IFS= read -r -d '' file; do
    jq -r '
      [.dependencies, .devDependencies, .optionalDependencies]
      | map(select(type == "object"))
      | add // {}
      | to_entries[]
      | select(.key | startswith("@strudel/"))
      | "\(.key)\t\(.value)"
    ' "$file"
  done < <(find "$PROJECTS" -name package.json \
    -not -path '*/node_modules/*' -not -path '*/.git/*' -not -path '*/dist/*' \
    -not -path '*/target/*' -not -path '*/tests/fixtures/*' \
    -print0)
}

previous="$(cat "$STATE_FILE" 2>/dev/null || true)"
etag=""
if [[ -n "$previous" ]]; then
  etag="$(jq -r '.etag // ""' <<< "$previous")"
fi

# Conditional GET avoids re-downloading the 3 MB REPL page on unchanged runs.
args=(-sS --connect-timeout 10 --max-time 30 -o "$work/repl.html" -D "$work/repl.hdr" -w '%{http_code}')
if [[ -n "$etag" ]]; then
  args+=(-H "If-None-Match: $etag")
fi
code="$(curl "${args[@]}" https://strudel.cc/)"
if [[ "$code" == "304" ]]; then
  bundle="$(jq -r '.bundle' <<< "$previous")"
elif [[ "$code" == "200" ]]; then
  bundle="$(grep -oE '/_astro/Repl\.[A-Za-z0-9_-]+\.js' "$work/repl.html" | head -n 1 || true)"
  etag="$(awk 'tolower($1) ~ /^etag:/ { sub(/^[^:]*:/, ""); gsub(/^[[:space:]]+|[[:space:]]+$/, ""); gsub(/\r/, ""); print; exit }' "$work/repl.hdr")"
else
  printf 'strudel-updates: strudel.cc returned HTTP %s\n' "$code" >&2
  exit 1
fi
if [[ -z "$bundle" || "$bundle" == "null" ]]; then
  printf 'strudel-updates: could not determine deployed REPL bundle\n' >&2
  exit 1
fi

pins="$(collect_pins | sort -u)"
if [[ -z "$pins" ]]; then
  printf 'strudel-updates: no @strudel/* dependencies found under %s\n' "$PROJECTS" >&2
  exit 1
fi
printf '%s\n' "$pins" > "$work/pins.tsv"

# Fetch published versions concurrently with bounded parallelism.
printf '%s\n' "$pins" | cut -f1 | sed 's|^@strudel/||' | sort -u |
  grep -E '^[A-Za-z0-9._-]+$' |
  xargs -P 8 -n1 sh -c '
    set -e
    name=$1
    case $name in
      ""|*[!A-Za-z0-9._-]*) exit 0 ;;
    esac
    version=$(curl -fsSL --connect-timeout 10 --max-time 30 "https://registry.npmjs.org/@strudel/$name/latest" | jq -er ".version")
    printf "@strudel/%s\t%s\n" "$name" "$version"
  ' _ > "$work/versions.tsv"

if grep -qEv '^@strudel/[^[:space:]]+[[:space:]]+[^[:space:]]+$' "$work/versions.tsv"; then
  printf 'strudel-updates: unexpected version response\n' >&2
  exit 1
fi
count="$(wc -l < "$work/versions.tsv" | tr -d ' ')"
current="$(jq -Rs --arg bundle "$bundle" --arg etag "$etag" '
  split("\n") | map(select(length > 0) | split("\t"))
  | {bundle: $bundle, etag: $etag, versions: (map({key: .[0], value: .[1]}) | from_entries)}
' "$work/versions.tsv")"

if [[ -z "$previous" ]]; then
  printf '%s\n' "$current" > "$STATE_FILE"
  printf '%s baseline: REPL %s, %s @strudel/* packages\n' \
    "$(stamp)" "$bundle" "$count" >> "$LOG_FILE"
  printf 'Strudel baseline: REPL %s, %s @strudel/* packages\n' "$bundle" "$count"
  print_versions
  exit 0
fi

changes=()
if [[ "$(jq -r .bundle <<< "$previous")" != "$bundle" ]]; then
  changes+=("Deployed REPL updated: $bundle")
fi

while IFS=$'\t' read -r name old new; do
  pinned="$(printf '%s\n' "$pins" | awk -F'\t' -v p="$name" '$1 == p { print $2 }' | paste -sd, -)"
  if [[ "$old" == "none" ]]; then
    changes+=("$name $new (pinned: $pinned)")
  else
    changes+=("$name $old -> $new (pinned: $pinned)")
  fi
done < <(jq -nr --argjson prev "$previous" --argjson cur "$current" '
  [ ($cur.versions | to_entries[]) as $e
    | select(($prev.versions[$e.key] // null) != $e.value)
    | {name: $e.key, old: ($prev.versions[$e.key] // "none"), new: $e.value} ]
  | .[] | "\(.name)\t\(.old)\t\(.new)"
')

printf '%s checked: REPL %s, %s @strudel/* packages\n' \
  "$(stamp)" "$bundle" "$count" >> "$LOG_FILE"

if (( ${#changes[@]} > 0 )); then
  printf '%s\n' "$current" > "$STATE_FILE"
  message="$(printf '%s\n' "${changes[@]}")"
  printf '%s\n' "$message"
  print_versions
  printf '%s updates:\n%s\n' "$(stamp)" "$message" >> "$LOG_FILE"
  if ! notify "$message"; then
    printf 'strudel-updates: notification failed; see %s\n' "$LOG_FILE" >&2
  fi
else
  printf 'Strudel up to date: REPL %s, %s @strudel/* packages\n' "$bundle" "$count"
  print_versions
fi
