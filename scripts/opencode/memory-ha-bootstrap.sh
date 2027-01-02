#!/usr/bin/env bash
# Bootstrap the always-on HA OS memory consolidation node over SSH.
#
# Generates the GitHub deploy key on HA OS (the private key never leaves the
# appliance), installs the consolidation scripts, pins GitHub's Ed25519 host
# key, writes the crontab and HA automation snippet, and runs a dry-run.
# All persistent files live under /share/agent-memory-tools so automatic HA
# backups of /config do not copy the write-capable deploy key.
set -euo pipefail

SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HA_BASE="/share/agent-memory-tools"
HA_TOOLS="$HA_BASE/scripts"
HA_SSH="$HA_BASE/.ssh"
HA_KEY="$HA_SSH/agent_memory_ed25519"
HA_CRON_FILE="$HA_BASE/agent-memory.cron"
HA_AUTOMATION="$HA_BASE/agent-memory-automation.yaml"
HA_LOG="$HA_BASE/consolidate.log"
CRON='15 * * * *'
GITHUB_ED25519_FP='SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU'

usage() {
  cat <<'EOF'
Usage: memory-ha-bootstrap.sh --ha-host HOST --ssh-user USER [options]

Bootstrap the HA OS consolidation node for agent-memory proposals.
Requires the `a0d7b954_ssh` add-on to be running with SSH access.

Options:
  --ha-host HOST       HA OS hostname or IP (required)
  --ssh-user USER      SSH username configured in the add-on (required)
  --ssh-port PORT      Add-on SSH port (default: 22222)
  --cron EXPR          Supercronic schedule, 5 fields, no user column (default: '15 * * * *')
  --dry-run            Print the exact remote commands; change nothing
  -h, --help           Show this help
EOF
}

die() { printf 'memory-ha-bootstrap: %s\n' "$*" >&2; exit 1; }

HA_HOST=""
SSH_USER=""
SSH_PORT=22222
DRY_RUN=0

while (($#)); do
  case "$1" in
    --ha-host)   HA_HOST="${2:?--ha-host needs a value}"; shift 2 ;;
    --ssh-user)  SSH_USER="${2:?--ssh-user needs a value}"; shift 2 ;;
    --ssh-port)  SSH_PORT="${2:?--ssh-port needs a value}"; shift 2 ;;
    --cron)      CRON="${2:?--cron needs a value}"; shift 2 ;;
    --dry-run)   DRY_RUN=1; shift ;;
    -h|--help)   usage; exit 0 ;;
    *)           usage >&2; die "unknown option: $1" ;;
  esac
done

[[ "$HA_HOST" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || die "invalid --ha-host: $HA_HOST"
[[ "$SSH_USER" =~ ^[A-Za-z0-9_.-]+$ ]] || die "invalid --ssh-user: $SSH_USER"
[[ "$SSH_PORT" =~ ^[0-9]+$ ]] && (( 10#$SSH_PORT > 0 && 10#$SSH_PORT < 65536 )) ||
  die "invalid --ssh-port: $SSH_PORT"

read -r -a CRON_FIELDS <<< "$CRON"
(( ${#CRON_FIELDS[@]} == 5 )) || die "--cron must have exactly 5 fields"
for field in "${CRON_FIELDS[@]}"; do
  [[ "$field" =~ ^[0-9*,/-]+$ ]] || die "invalid --cron field: $field"
done

for tool in ssh scp base64 ssh-keyscan ssh-keygen; do
  command -v "$tool" >/dev/null 2>&1 || die "$tool is required"
done
for script in memory-consolidate.sh memory-audit.sh secret-rules.sh; do
  [[ -f "$SCRIPT_DIR/$script" ]] || die "missing $SCRIPT_DIR/$script"
done

TARGET="$SSH_USER@$HA_HOST"
SSH=(ssh -p "$SSH_PORT" "${TARGET}")
SCP=(scp -P "$SSH_PORT")
SSH_PREFIX="GIT_SSH_COMMAND='ssh -F $HA_SSH/config -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=10'"
CRON_LINE="$CRON $SSH_PREFIX $HA_TOOLS/memory-consolidate.sh >> $HA_LOG 2>&1"

# Derive the HA automation trigger from common cron patterns; otherwise fall
# back to hourly and note the divergence.
MIN_FIELD="${CRON_FIELDS[0]}"
if [[ "$MIN_FIELD" =~ ^[0-9]+$ ]]; then
  AUTO_TRIGGER="    minutes: $MIN_FIELD
    hours: /1"
elif [[ "$MIN_FIELD" =~ ^\*/[0-9]+$ ]]; then
  AUTO_TRIGGER="    minutes: ${MIN_FIELD#*/}
    hours: /1"
else
  AUTO_TRIGGER="    hours: /1"
fi
AUTOMATION_YAML="alias: Consolidate agent memory
triggers:
  - trigger: time_pattern
$AUTO_TRIGGER
actions:
  - action: hassio.addon_stdin
    data:
      addon: a0d7b954_ssh
      input: >-
        $SSH_PREFIX $HA_TOOLS/memory-consolidate.sh
        >> $HA_LOG 2>&1
"

remote_write() {
  local path="$1" content="$2" encoded
  encoded="$(printf '%s' "$content" | base64 | tr -d '\n')"
  "${SSH[@]}" "printf '%s' '$encoded' | base64 -d > '$path'"
}

if (( DRY_RUN )); then
  printf 'dry-run: target %s (port %s)\n' "$TARGET" "$SSH_PORT"
  printf '  local: install %s, %s, %s to %s\n' \
    memory-consolidate.sh memory-audit.sh secret-rules.sh "$HA_TOOLS"
  printf '  remote: generate ed25519 deploy key at %s (private key stays on HA OS)\n' "$HA_KEY"
  printf '  remote: pin GitHub Ed25519 host key fingerprint %s\n' "$GITHUB_ED25519_FP"
  printf '  remote: write %s with: %s\n' "$HA_CRON_FILE" "$CRON_LINE"
  printf '  remote: write %s\n' "$HA_AUTOMATION"
  printf '  remote: run %s/memory-consolidate.sh --dry-run\n' "$HA_TOOLS"
  exit 0
fi

printf '==> Installing scripts into %s on %s\n' "$HA_TOOLS" "$TARGET"
"${SSH[@]}" "mkdir -p '$HA_TOOLS' '$HA_SSH' && chmod 700 '$HA_BASE' '$HA_SSH'"
"${SCP[@]}" "$SCRIPT_DIR/memory-consolidate.sh" \
  "$SCRIPT_DIR/memory-audit.sh" \
  "$SCRIPT_DIR/secret-rules.sh" \
  "$TARGET:$HA_TOOLS/"
"${SSH[@]}" "chmod +x '$HA_TOOLS'/*.sh"

printf '==> Checking deploy key on HA OS\n'
key_exists="$("${SSH[@]}" "test -f '$HA_KEY' && printf yes || printf no")"
if [[ "$key_exists" != yes ]]; then
  "${SSH[@]}" "ssh-keygen -t ed25519 -N '' -f '$HA_KEY' -C 'haos-memory-consolidator'"
  printf '\nAdd this public key to GitHub as a deploy key on\n'
  printf 'https://github.com/PedroZappa/agent-memory/settings/keys\n'
  printf 'with **Allow write access** enabled:\n\n'
  "${SSH[@]}" "cat '$HA_KEY.pub'"
  printf '\n'
  read -r -p 'Press Enter after adding the deploy key (Ctrl-C to abort): '
else
  printf '  existing key found; assuming it is already a GitHub deploy key\n'
fi

printf '==> Pinning GitHub Ed25519 host key\n'
host_key="$("${SSH[@]}" 'ssh-keyscan -T 10 -t ed25519 github.com 2>/dev/null')"
[[ -n "$host_key" ]] || die "ssh-keyscan failed on HA OS"
fp="$(printf '%s\n' "$host_key" | ssh-keygen -lf - | awk '{print $2}')"
[[ "$fp" == "$GITHUB_ED25519_FP" ]] ||
  die "GitHub host key fingerprint mismatch: $fp (expected $GITHUB_ED25519_FP)"
remote_write "$HA_SSH/known_hosts" "github.com $host_key"
remote_write "$HA_SSH/config" "Host github.com
  IdentityFile $HA_KEY
  IdentitiesOnly yes
  UserKnownHostsFile $HA_SSH/known_hosts
  StrictHostKeyChecking yes
"
"${SSH[@]}" "chmod 600 '$HA_SSH/config' '$HA_SSH/known_hosts' '$HA_KEY'"

printf '==> Writing crontab and HA automation snippet\n'
remote_write "$HA_CRON_FILE" "$CRON_LINE
"
remote_write "$HA_AUTOMATION" "$AUTOMATION_YAML"
"${SSH[@]}" "chmod 600 '$HA_CRON_FILE' '$HA_AUTOMATION'"

printf '==> Verifying consolidation dry-run on HA OS\n'
"${SSH[@]}" "$SSH_PREFIX '$HA_TOOLS/memory-consolidate.sh' --dry-run"
printf '\nBootstrap complete. Schedule with either:\n'
printf '  - HA automation from %s, or\n' "$HA_AUTOMATION"
printf '  - Alpine package `supercronic` + init command `supercronic %s &`\n' "$HA_CRON_FILE"
