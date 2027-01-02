#!/usr/bin/env bash
# Propose durable agent knowledge to the always-on HA OS memory consolidator.
#
# Workstations never write canonical memory on main. Each host owns an
# append-only branch `inbox/<host>`, pushing timestamped, audit-checked blocks
# to origin; the HA OS consolidation job merges them into main.
set -euo pipefail

SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_REMOTE="git@github.com:PedroZappa/agent-memory.git"

usage() {
  cat <<'EOF'
Usage: memory-propose.sh (--message TEXT | --file PATH | stdin) [options]

Append a durable-knowledge proposal to this host's `inbox/<host>` branch.
Git remains the authoritative transport; HA OS merges proposals into main.

Input:
  --message TEXT  Proposal text (repeatable for multiple lines)
  --file PATH     Read proposal text from a file

Options:
  --category NAME  One of preference, fact, decision, correction, task, note (default: note)
  --host NAME      Host namespace (default: short hostname, sanitized)
  --proposal-dir PATH  Local proposal checkout
                       (default: ${XDG_STATE_HOME:-$HOME/.local/state}/opencode/memory-proposals)
  --remote URL     Git remote URL (default: git@github.com:PedroZappa/agent-memory.git)
  --dry-run        Print the block and target branch; do not write or push
  -h, --help       Show this help
EOF
}

die() { printf 'memory-propose: %s\n' "$*" >&2; exit 1; }

MESSAGES=()
INPUT_FILE=""
CATEGORY="note"
HOST=""
PROPOSAL_DIR=""
REMOTE="$DEFAULT_REMOTE"
DRY_RUN=0

while (($#)); do
  case "$1" in
    --message)   MESSAGES+=("${2:?--message needs a value}"); shift 2 ;;
    --file)      INPUT_FILE="${2:?--file needs a value}"; shift 2 ;;
    --category)  CATEGORY="${2:?--category needs a value}"; shift 2 ;;
    --host)      HOST="${2:?--host needs a value}"; shift 2 ;;
    --proposal-dir) PROPOSAL_DIR="${2:?--proposal-dir needs a value}"; shift 2 ;;
    --remote)    REMOTE="${2:?--remote needs a value}"; shift 2 ;;
    --dry-run)   DRY_RUN=1; shift ;;
    -h|--help)   usage; exit 0 ;;
    *)           usage >&2; die "unknown option: $1" ;;
  esac
done

case "$CATEGORY" in
  preference|fact|decision|correction|task|note) ;;
  *) die "invalid --category '$CATEGORY'" ;;
esac

if [[ -z "$HOST" ]]; then
  HOST="$(hostname -s 2>/dev/null || printf 'unknown')"
fi
HOST="$(printf '%s' "$HOST" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9._-]/-/g; s/^-*//; s/-*$//')"
[[ -n "$HOST" ]] || die "cannot determine host namespace; pass --host"

if (( ${#MESSAGES[@]} > 0 )); then
  TEXT="$(printf '%s\n' "${MESSAGES[@]}")"
elif [[ -n "$INPUT_FILE" ]]; then
  [[ -f "$INPUT_FILE" ]] || die "file not found: $INPUT_FILE"
  TEXT="$(cat "$INPUT_FILE")"
elif [[ ! -t 0 ]]; then
  TEXT="$(cat)"
else
  usage >&2
  die "provide --message, --file, or pipe text on stdin"
fi

# Trim leading/trailing blank lines without stripping inner formatting.
TEXT="$(printf '%s\n' "$TEXT" | sed -e '/^[[:space:]]*$/d' -e 's/[[:space:]]*$//')"
[[ -n "$TEXT" ]] || die "proposal text is empty"
if [[ "$TEXT" == *"<!-- proposal:"* || "$TEXT" == *"<!-- proposal-end -->"* ]]; then
  die "proposal text must not contain proposal markers"
fi

export GIT_TERMINAL_PROMPT=0
export GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10"

STAMP="$(date -u +%Y-%m-%dT%H%M%SZ)"
ID="$(printf '%s\n%s\n%s\n' "$HOST" "$CATEGORY" "$TEXT" | git hash-object --stdin)"
BLOCK="$(printf '<!-- proposal: %s -->\n## %s — %s — %s\n\n%s\n' "$ID" "$STAMP" "$HOST" "$CATEGORY" "$TEXT")"
BRANCH="inbox/$HOST"
INBOX_REL="files/memory/inbox/$HOST.md"

if (( DRY_RUN )); then
  printf 'dry-run: would append to %s on %s\n\n%s\n' "$INBOX_REL" "$BRANCH" "$BLOCK"
  exit 0
fi

PROPOSAL_DIR="${PROPOSAL_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/opencode/memory-proposals}"
LOCK="${PROPOSAL_DIR}.lock"

acquire_lock() {
  if mkdir "$LOCK" 2>/dev/null; then
    printf '%s\n' "$$" > "$LOCK/pid"
    return 0
  fi
  if [[ -f "$LOCK/pid" ]] && kill -0 "$(cat "$LOCK/pid")" 2>/dev/null; then
    printf 'memory-propose: another proposal is already running\n' >&2
    return 1
  fi
  rm -rf "$LOCK"
  if mkdir "$LOCK" 2>/dev/null; then
    printf '%s\n' "$$" > "$LOCK/pid"
    return 0
  fi
  printf 'memory-propose: could not acquire lock\n' >&2
  return 1
}

acquire_lock || exit 1
trap 'rm -rf "$LOCK"' EXIT

if [[ ! -e "$PROPOSAL_DIR/.git" ]]; then
  mkdir -p "$PROPOSAL_DIR"
  git clone -q "$REMOTE" "$PROPOSAL_DIR"
fi

git -C "$PROPOSAL_DIR" fetch -q origin

if git -C "$PROPOSAL_DIR" show-ref --verify --quiet "refs/heads/$BRANCH"; then
  git -C "$PROPOSAL_DIR" checkout -q "$BRANCH"
  if git -C "$PROPOSAL_DIR" show-ref --verify --quiet "refs/remotes/origin/$BRANCH"; then
    git -C "$PROPOSAL_DIR" pull -q --rebase --autostash origin "$BRANCH"
  fi
elif git -C "$PROPOSAL_DIR" show-ref --verify --quiet "refs/remotes/origin/$BRANCH"; then
  git -C "$PROPOSAL_DIR" checkout -q -b "$BRANCH" "origin/$BRANCH"
else
  git -C "$PROPOSAL_DIR" checkout -q -b "$BRANCH" origin/main
fi

INBOX="$PROPOSAL_DIR/$INBOX_REL"
mkdir -p "$(dirname "$INBOX")"
touch "$INBOX"
if grep -Fq "<!-- proposal: $ID -->" "$INBOX"; then
  printf 'memory-propose: identical proposal already on %s\n' "$BRANCH"
  exit 0
fi

{
  [[ -s "$INBOX" ]] && printf '\n'
  printf '%s\n' "$BLOCK"
} >> "$INBOX"

git -C "$PROPOSAL_DIR" add -- "$INBOX_REL"
git -C "$PROPOSAL_DIR" diff --cached --check
MEM_AUDIT_DIR="$PROPOSAL_DIR" "$SCRIPT_DIR/memory-audit.sh"

git -C "$PROPOSAL_DIR" commit -q -m "memory(proposal): ${HOST} ${STAMP}"
git -C "$PROPOSAL_DIR" push -q origin "HEAD:refs/heads/$BRANCH"
printf 'memory-propose: pushed %s (%s) to %s\n' "$ID" "$INBOX_REL" "$BRANCH"
