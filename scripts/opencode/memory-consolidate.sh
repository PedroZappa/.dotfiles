#!/usr/bin/env bash
# Always-on consolidation of agent memory proposals on HA OS.
#
# Reads append-only `inbox/<host>` branches pushed by workstations, verifies
# each proposal ID against its content, records unseen blocks in
# files/memory/inbox/LOG.md, updates the processed ledger, optionally runs a
# semantic consolidator over the pending blocks, and audits + pushes main.
set -euo pipefail

SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/memory-lock.sh"
DEFAULT_REMOTE="git@github.com:PedroZappa/agent-memory.git"

usage() {
  cat <<'EOF'
Usage: memory-consolidate.sh [options]

Merge workstation `inbox/<host>` proposal branches into canonical main.
Intended to run on the always-on HA OS host; requires git + SSH to origin.

Options:
  --memory-dir PATH    Consolidation checkout (default: /share/agent-memory-consolidator)
  --remote URL         Git remote URL (default: git@github.com:PedroZappa/agent-memory.git)
  --consolidator CMD   Optional shell command run with pending proposal blocks on
                       stdin and cwd set to the checkout; may edit canonical files
  --dry-run            List pending proposal IDs; do not write or push
  -h, --help           Show this help
EOF
}

die() { printf 'memory-consolidate: %s\n' "$*" >&2; exit 1; }

MEM_DIR="${MEM_CONSOLIDATE_DIR:-/share/agent-memory-consolidator}"
REMOTE="$DEFAULT_REMOTE"
CONSOLIDATOR=""
DRY_RUN=0

while (($#)); do
  case "$1" in
    --memory-dir)   MEM_DIR="${2:?--memory-dir needs a value}"; shift 2 ;;
    --remote)       REMOTE="${2:?--remote needs a value}"; shift 2 ;;
    --consolidator) CONSOLIDATOR="${2:?--consolidator needs a value}"; shift 2 ;;
    --dry-run)      DRY_RUN=1; shift ;;
    -h|--help)      usage; exit 0 ;;
    *)              usage >&2; die "unknown option: $1" ;;
  esac
done

export GIT_TERMINAL_PROMPT=0
export GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh -o BatchMode=yes -o ConnectTimeout=10}"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/opencode-memcons.XXXXXX")"
COMMITTED=0

cleanup() {
  if (( ! DRY_RUN && ! COMMITTED )) && [[ -d "$MEM_DIR/.git" ]]; then
    git -C "$MEM_DIR" reset -q --hard HEAD 2>/dev/null || true
  fi
  memory_lock_release "${MEM_DIR}.lock"
  rm -rf "$TMP"
}
trap cleanup EXIT

if (( DRY_RUN )); then
  MEM_DIR="$TMP/checkout"
  git clone -q "$REMOTE" "$MEM_DIR"
else
  memory_lock_acquire "${MEM_DIR}.lock" ||
    die "another consolidation is already running"
  if [[ ! -e "$MEM_DIR/.git" ]]; then
    mkdir -p "$MEM_DIR"
    git clone -q "$REMOTE" "$MEM_DIR"
  fi
fi

git -C "$MEM_DIR" fetch -q origin
if ! (( DRY_RUN )); then
  git -C "$MEM_DIR" checkout -q main
  git -C "$MEM_DIR" merge --ff-only origin/main
fi

LEDGER_REL="files/memory/inbox/.processed"
LOG_REL="files/memory/inbox/LOG.md"
LEDGER="$MEM_DIR/$LEDGER_REL"
PROCESSED_IDS="$TMP/processed-ids"
: > "$PROCESSED_IDS"
[[ -f "$LEDGER" ]] && awk '{print $1}' "$LEDGER" > "$PROCESSED_IDS"

PENDING="$TMP/pending"
LEDGER_NEW="$TMP/ledger"
IDS="$TMP/ids"
written=0
: > "$PENDING"
: > "$LEDGER_NEW"
: > "$IDS"

while IFS= read -r ref; do
  [[ -n "$ref" ]] || continue
  branch="${ref#refs/remotes/origin/}"
  host="${branch#inbox/}"
  # Reject/narrow nested or invalid inbox namespaces without wedging later runs.
  [[ "$host" =~ ^[a-z0-9][a-z0-9._-]*$ ]] || {
    printf 'memory-consolidate: ignoring invalid inbox ref %s\n' "$branch" >&2
    continue
  }
  rel="files/memory/inbox/$host.md"
  if ! git -C "$MEM_DIR" cat-file -e "$ref:$rel" 2>/dev/null; then
    continue
  fi
  git -C "$MEM_DIR" show "$ref:$rel" | awk -v ledger="$PROCESSED_IDS" -v source="$branch" '
    BEGIN {
      while ((getline line < ledger) > 0) {
        split(line, parts, /[[:space:]]+/)
        if (parts[1] != "") seen[parts[1]]=1
      }
      close(ledger)
    }
    function emit() {
      if (id == "") return
      if (bad || block !~ /^<!-- proposal: /) {
        printf "memory-consolidate: ignoring malformed proposal in %s\n", source > "/dev/stderr"
        return
      }
      if (seen[id]) return
      print id
      printf "%s", block
      print "<!-- proposal-end -->"
    }
    /^<!-- proposal: / {
      emit()
      id = $0
      sub(/^<!-- proposal: /, "", id)
      sub(/ -->$/, "", id)
      block = "<!-- proposal: " id " -->\n"
      bad = (id !~ /^[0-9a-f]{40}$/)
      next
    }
    id != "" {
      if ($0 == "<!-- proposal-end -->" || $0 ~ /^<!-- proposal: /) bad = 1
      block = block $0 "\n"
    }
    END { emit() }
  ' | while IFS= read -r id; do
    [[ "$id" =~ ^[0-9a-f]{40}$ ]] || continue
    block=""
    while IFS= read -r line && [[ "$line" != "<!-- proposal-end -->" ]]; do
      block+="$line"$'\n'
    done
    header="$(printf '%s\n' "$block" | sed -n '2p')"
    [[ "$header" =~ ^##\ [0-9TZ:-]+\ —\ ([a-z0-9][a-z0-9._-]*)\ —\ (preference|fact|decision|correction|task|note)$ ]] || continue
    hdr_host="${BASH_REMATCH[1]}"
    category="${BASH_REMATCH[2]}"
    [[ "$hdr_host" == "$host" ]] || continue
    # Verify the content-addressed ID so forged or tampered blocks are rejected.
    text="$(printf '%s\n' "$block" | tail -n +4)"
    text="${text%$'\n'}"
    expected="$(printf '%s\n%s\n%s\n' "$hdr_host" "$category" "$text" | git -C "$MEM_DIR" hash-object --stdin)"
    [[ "$expected" == "$id" ]] || {
      printf 'memory-consolidate: ignoring forged proposal id %s in %s\n' "$id" "$branch" >&2
      continue
    }
    printf '%s\n' "$id" >> "$IDS"
    (( written > 0 )) && printf '\n' >> "$PENDING"
    printf '%s' "$block" >> "$PENDING"
    written=$((written + 1))
    printf '%s %s\n' "$id" "$branch" >> "$LEDGER_NEW"
  done
done < <(git -C "$MEM_DIR" for-each-ref --format='%(refname)' 'refs/remotes/origin/inbox/*')

if [[ ! -s "$PENDING" ]]; then
  printf 'memory-consolidate: no pending proposals\n'
  exit 0
fi

count="$(wc -l < "$IDS" | tr -d ' ')"
if (( DRY_RUN )); then
  printf 'dry-run: %s pending proposal(s)\n' "$count"
  cat "$IDS"
  exit 0
fi

mkdir -p "$MEM_DIR/files/memory/inbox"
{
  [[ -f "$MEM_DIR/$LOG_REL" && -s "$MEM_DIR/$LOG_REL" ]] && printf '\n'
  cat "$PENDING"
} >> "$MEM_DIR/$LOG_REL"
{
  [[ -f "$LEDGER" ]] && cat "$LEDGER"
  cat "$LEDGER_NEW"
} > "$TMP/ledger.all"
cp "$TMP/ledger.all" "$LEDGER"

git -C "$MEM_DIR" add -- "$LOG_REL" "$LEDGER_REL"

if [[ -n "$CONSOLIDATOR" ]]; then
  if ! (cd "$MEM_DIR" && bash -c "$CONSOLIDATOR" < "$PENDING"); then
    die "consolidator command failed; nothing committed"
  fi
  paths=()
  for p in README.md .gitignore files docs scripts skills; do
    [[ -e "$MEM_DIR/$p" ]] && paths+=("$p")
  done
  (( ${#paths[@]} > 0 )) && git -C "$MEM_DIR" add -- "${paths[@]}"
fi

git -C "$MEM_DIR" diff --cached --check
MEM_AUDIT_REQUIRED=1 MEM_AUDIT_DIR="$MEM_DIR" "$SCRIPT_DIR/memory-audit.sh"
git -C "$MEM_DIR" commit -q -m "memory(consolidate): ${count} proposal(s)"
git -C "$MEM_DIR" push -q origin main
COMMITTED=1
printf 'memory-consolidate: merged %s proposal(s) into main\n' "$count"
