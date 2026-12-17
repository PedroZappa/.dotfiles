#!/usr/bin/env bash
# Emit a TSV stream for the ghw watcher: one H header, R run rows and the J
# job rows belonging to each run. gh-runs.awk turns it into a coloured table.
set -euo pipefail

branch=${1:-dev}
limit=${2:-5}
tmp=$(mktemp)
tmpdir=$(mktemp -d)
trap 'rm -f "$tmp"; rm -rf "$tmpdir"' EXIT

gh run list --branch "$branch" --limit "$limit" \
  --json databaseId,displayTitle,status,conclusion,workflowName,headBranch,event,createdAt,startedAt,updatedAt \
  > "$tmp"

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
ids=()
for ((i = 0; i < count; i++)); do
  ids+=("$(jq -r --argjson i "$i" ".[$i].databaseId" "$tmp")")
  gh run view "${ids[$i]}" --json jobs --jq "$jobs_jq" > "$tmpdir/jobs.$i" &
done
wait || true

for ((i = 0; i < count; i++)); do
  jq -r --argjson i "$i" ".[$i] | $run_row" "$tmp"
  cat "$tmpdir/jobs.$i"
done
