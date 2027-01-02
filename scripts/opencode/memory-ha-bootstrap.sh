#!/usr/bin/env bash
# Bootstrap the always-on HA OS memory consolidation node over SSH.
#
# Generates the GitHub deploy key on HA OS (the private key never leaves the
# appliance), installs the consolidation scripts, configures SSH, writes the
# crontab and HA automation snippet, and runs a consolidation dry-run.
set -euo pipefail

SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HA_TOOLS="/config/agent-memory-tools"
HA_SSH="/config/.ssh"
HA_KEY="$HA_SSH/agent_memory_ed25519"
HA_CRON_FILE="/config/agent-memory.cron"
HA_AUTOMATION="/config/agent-memory-automation.yaml"
HA_LOG="/config/agent-memory-consolidate.log"
CRON='15 * * * *'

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

[[ -n "$HA_HOST" && -n "$SSH_USER" ]] || { usage >&2; die "--ha-host and --ssh-user are required"; }
[[ "$CRON" == *' '* ]] || die "--cron must be a 5-field crontab expression"

for tool in ssh scp; do
  command -v "$tool" >/dev/null 2>&1 || die "$tool is required"
done
for script in memory-consolidate.sh memory-audit.sh secret-rules.sh; do
  [[ -f "$SCRIPT_DIR/$script" ]] || die "missing $SCRIPT_DIR/$script"
done

TARGET="$SSH_USER@$HA_HOST"
RUN_REMOTE="ssh -p $SSH_PORT $TARGET"
RUN_INTERACTIVE="ssh -t -p $SSH_PORT $TARGET"
COPY_REMOTE="scp -P $SSH_PORT"

SSH_PREFIX="GIT_SSH_COMMAND='ssh -F $HA_SSH/config -o BatchMode=yes -o ConnectTimeout=10'"
CRON_LINE="$CRON $SSH_PREFIX $HA_TOOLS/memory-consolidate.sh >> $HA_LOG 2>&1"
AUTOMATION_YAML="alias: Consolidate agent memory
triggers:
  - trigger: time_pattern
    hours: /1
actions:
  - action: hassio.addon_stdin
    data:
      addon: a0d7b954_ssh
      input: >-
        $SSH_PREFIX $HA_TOOLS/memory-consolidate.sh
        >> $HA_LOG 2>&1
"

if (( DRY_RUN )); then
  printf 'dry-run: target %s (port %s)\n' "$TARGET" "$SSH_PORT"
  printf '  local: install %s, %s, %s to %s\n' \
    memory-consolidate.sh memory-audit.sh secret-rules.sh "$HA_TOOLS"
  printf '  remote: generate ed25519 deploy key at %s (private key stays on HA OS)\n' "$HA_KEY"
  printf '  remote: write %s/config and known_hosts, verify github.com host key\n' "$HA_SSH"
  printf '  remote: write %s with: %s\n' "$HA_CRON_FILE" "$CRON_LINE"
  printf '  remote: write %s\n' "$HA_AUTOMATION"
  printf '  remote: run %s/memory-consolidate.sh --dry-run\n' "$HA_TOOLS"
  exit 0
fi

printf '==> Installing scripts into %s on %s\n' "$HA_TOOLS" "$TARGET"
$RUN_REMOTE "mkdir -p '$HA_TOOLS' '$HA_SSH' && chmod 700 '$HA_SSH'"
$COPY_REMOTE "$SCRIPT_DIR/memory-consolidate.sh" \
  "$SCRIPT_DIR/memory-audit.sh" \
  "$SCRIPT_DIR/secret-rules.sh" \
  "$TARGET:$HA_TOOLS/"
$RUN_REMOTE "chmod +x '$HA_TOOLS'/*.sh"

printf '==> Checking deploy key on HA OS\n'
key_exists="$($RUN_REMOTE "test -f '$HA_KEY' && printf yes || printf no")"
if [[ "$key_exists" != yes ]]; then
  $RUN_REMOTE "ssh-keygen -t ed25519 -N '' -f '$HA_KEY' -C 'haos-memory-consolidator'"
  printf '\nAdd this public key to GitHub as a deploy key on\n'
  printf 'https://github.com/PedroZappa/agent-memory/settings/keys\n'
  printf 'with **Allow write access** enabled:\n\n'
  $RUN_REMOTE "cat '$HA_KEY.pub'"
  printf '\n'
  read -r -p 'Press Enter after adding the deploy key (Ctrl-C to abort): '
else
  printf '  existing key found; assuming it is already a GitHub deploy key\n'
fi

printf '==> Configuring SSH client and host key\n'
$RUN_REMOTE "cat > '$HA_SSH/config' <<'EOF'
Host github.com
  IdentityFile $HA_KEY
  IdentitiesOnly yes
  UserKnownHostsFile $HA_SSH/known_hosts
EOF
chmod 600 '$HA_SSH/config' '$HA_KEY'"
$RUN_INTERACTIVE "ssh -F '$HA_SSH/config' -o StrictHostKeyChecking=ask -T git@github.com" || true
$RUN_REMOTE "ssh-keygen -F github.com -f '$HA_SSH/known_hosts' >/dev/null" ||
  die "github.com host key not saved on HA OS; accept it interactively before continuing"

printf '==> Writing crontab and HA automation snippet\n'
$RUN_REMOTE "printf '%s\n' '$CRON_LINE' > '$HA_CRON_FILE'"
$RUN_REMOTE "cat > '$HA_AUTOMATION' <<'EOF'
$AUTOMATION_YAML
EOF"

printf '==> Verifying consolidation dry-run on HA OS\n'
$RUN_REMOTE "$SSH_PREFIX '$HA_TOOLS/memory-consolidate.sh' --dry-run"
printf '\nBootstrap complete. Schedule with either:\n'
printf '  - HA automation from %s (supercronic not required), or\n' "$HA_AUTOMATION"
printf '  - Alpine package `supercronic` + init command `supercronic %s &`\n' "$HA_CRON_FILE"
