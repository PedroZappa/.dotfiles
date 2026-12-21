#!/usr/bin/env bash
# Emit a TSV stream for the ghw watcher: one H header, R run rows and the J
# job rows belonging to each run. gh-runs.awk turns it into a coloured table.
#
# GitHub API safeguard: check the free /rate_limit endpoint before fetching,
# cache completed runs/jobs so they are not re-requested on every refresh, and
# fall back to cached data with a warning instead of hammering a 403/429.
set -euo pipefail

branch=${1:-dev}
limit=${2:-5}
min_remaining=${GHW_MIN_REMAINING:-100}
tmp=$(mktemp)
tmpdir=$(mktemp -d)
trap 'rm -f "$tmp"; rm -rf "$tmpdir"' EXIT

cache_root=${XDG_CACHE_HOME:-$HOME/.cache}/ghw
key=$(printf '%s-%s' "$branch" "$limit" | tr -c '[:alnum:]_.-' '_')
cache="$cache_root/$key"
mkdir -p "$cache"
cooldown_file="$cache/cooldown"

warn() { printf 'W\t%s\n' "$1"; }

# GET /rate_limit does not count against the quota. A failure here means the
# token is missing/invalid, so stop making API calls and show cached data.
remaining=$(gh api rate_limit --jq '.resources.core.remaining' 2>/dev/null || printf '0')
fetch=0
if (( remaining >= min_remaining )); then
  fetch=1
else
  warn "rate limit: ${remaining} requests left (need ${min_remaining}); using cache"
fi

# A 403/429 can still happen even when /rate_limit looks healthy (stale token,
# secondary limit). Back off instead of retrying every refresh.
now=$(date +%s)
if [[ -s "$cooldown_file" ]] && (( now < $(< "$cooldown_file") )); then
  fetch=0
  warn "cooling down after a GitHub 403; using cache until $(jq -rn --argjson t "$(< "$cooldown_file")" '$t | strftime("%H:%M:%S UTC")')"
fi

if (( fetch )); then
  if gh run list --branch "$branch" --limit "$limit" \
      --json databaseId,displayTitle,status,conclusion,workflowName,headBranch,event,createdAt,startedAt,updatedAt \
      > "$tmp" 2> "$tmpdir/list.err"; then
    cp "$tmp" "$cache/runs.json"
  else
    err=$(tr '\n' ' ' < "$tmpdir/list.err")
    warn "gh run list failed: $err"
    if [[ "$err" == *'rate limit'* || "$err" == *'403'* ]]; then
      printf '%s\n' "$(( $(date +%s) + 600 ))" > "$cooldown_file"
    fi
    fetch=0
  fi
fi

if (( ! fetch )) && [[ -s "$cache/runs.json" ]]; then
  cp "$cache/runs.json" "$tmp"
fi

printf 'H\t\tTITLE\tSTATUS\tRUNTIME\tSTARTED\tWORKFLOW\tBRANCH\tEVENT\tID\n'

run_row='
  def dur($s): if $s < 60 then "\($s)s"
    elif $s < 3600 then "\($s / 60 | floor)m\($s % 60)s"
    else "\($s / 3600 | floor)h\($s % 3600 / 60 | floor)m" end;
  . as $r |
  [(if $r.conclusion == "success" then "✓"
    elif $r.conclusion == "failure" then "✗" else "○" end),
   $r.displayTitle,
   ($r.status + " " + ($r.conclusion // "-")),
   dur(if $r.status == "completed"
       then ($r.updatedAt | fromdateiso8601) - ($r.createdAt | fromdateiso8601)
       else (now - ($r.createdAt | fromdateiso8601) | floor)
       end),
   ($r.startedAt | fromdateiso8601 | strftime("%d %b %H:%M")),
   $r.workflowName, $r.headBranch, $r.event,
   ($r.databaseId | tostring)] | ["R"] + . | @tsv
'

jobs_jq='
  def dur($s): if $s < 60 then "\($s)s"
    elif $s < 3600 then "\($s / 60 | floor)m\($s % 60)s"
    else "\($s / 3600 | floor)h\($s % 3600 / 60 | floor)m" end;
  def jobdur:
    if .status == "completed" then
      (if (.completedAt // "") == "" or .completedAt == "0001-01-01T00:00:00Z" then -1
       else ((.completedAt | fromdateiso8601) - (.startedAt | fromdateiso8601) | floor) end)
    elif .status == "in_progress" then
      (if (.startedAt // "") == "" or .startedAt == "0001-01-01T00:00:00Z" then -1
       else (now - (.startedAt | fromdateiso8601) | floor) end)
    else -1 end as $secs
    | if $secs < 0 then "-" else dur($secs) end;
  def joblabel:
    sub("^required \\("; "R ") | sub("^advisory \\("; "A ") | sub("\\)$"; "")
    | gsub("ubuntu-latest"; "ubuntu") | gsub("macos-latest"; "mac")
    | gsub(", node 24"; "") | gsub(", "; " ") | gsub("nvim "; "")
    | gsub("v0.11.0"; "0.11") | .[0:24];
  .jobs as $jobs |
  (($jobs | map(select(.conclusion != "skipped")) | .[]) |
   [(if .conclusion == "success" then "✓"
     elif .conclusion == "failure" then "✗"
     elif .status == "in_progress" then "●" else "○" end),
   jobdur,
   (.name | joblabel),
    (if .conclusion == "" or .conclusion == null then .status else .conclusion end)]
    | ["J"] + . | @tsv),
  (($jobs | map(select(.conclusion == "skipped")) | length) as $skipped |
   if $skipped > 0 then ["J", "-", "", "+\($skipped) skipped", ""] | @tsv else empty end)
'

count=$(jq 'length' "$tmp")
for ((i = 0; i < count; i++)); do
  IFS=$'\t' read -r id status < <(
    jq -r --argjson i "$i" '.[$i] | [(.databaseId | tostring), .status] | @tsv' "$tmp"
  )
  jobs_file="$cache/jobs.$id.json"
  have_cached=0
  if [[ -s "$jobs_file" ]]; then have_cached=1; fi

  # Completed runs never change again; reuse their cached jobs.
  if [[ "$status" == "completed" ]] && (( have_cached )); then
    cp "$jobs_file" "$tmpdir/jobs.$i"
    continue
  fi

  if (( fetch )); then
    if gh run view "$id" --json jobs --jq "$jobs_jq" > "$tmpdir/jobs.$i" 2> "$tmpdir/jobs.err"; then
      if [[ "$status" == "completed" ]]; then
        cp "$tmpdir/jobs.$i" "$jobs_file"
      fi
      continue
    fi
    if grep -Eq 'rate limit|403' "$tmpdir/jobs.err"; then
      printf '%s\n' "$(( $(date +%s) + 600 ))" > "$cooldown_file"
      warn "gh run view hit a GitHub limit; using cache"
    fi
  fi

  if (( have_cached )); then
    cp "$jobs_file" "$tmpdir/jobs.$i"
  else
    : > "$tmpdir/jobs.$i"
  fi
done

for ((i = 0; i < count; i++)); do
  jq -r --argjson i "$i" ".[$i] | $run_row" "$tmp"
  cat "$tmpdir/jobs.$i"
done
