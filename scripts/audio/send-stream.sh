#!/usr/bin/env bash
set -euo pipefail

source ~/.dotfiles/scripts/colors.sh

# Configure locally via STREAM_IP / STREAM_USER or -i / -u flags.
IP2SEND="${STREAM_IP:-}"
DEST_USER="${STREAM_USER:-}"
DEST_PATH="~/"
PORT=3333

while getopts "u:i:p:" opt; do
  case $opt in
    u) DEST_USER=$OPTARG ;;
    i) IP2SEND=$OPTARG ;;
    p) PORT=$OPTARG ;;
    *) echo "Usage: $0 [-u user] [-i IP] [-p port]"; exit 1 ;;
  esac
done

if [ -z "${TMUX:-}" ]; then
  echo "${RED}Error: This script must be run inside a tmux session.${D}"
  exit 1
fi

validate_ipv4() {
  local ip="$1" octet
  [[ $ip =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || return 1
  for octet in ${ip//./ }; do
    (( 10#$octet <= 255 )) || return 1
  done
}

if ! validate_ipv4 "$IP2SEND"; then
  echo "${RED}Error: provide a valid IPv4 address via -i or STREAM_IP.${D}" >&2
  exit 1
fi
if [[ ! $DEST_USER =~ ^[a-z_][a-z0-9_-]*$ ]]; then
  echo "${RED}Error: provide a valid username via -u or STREAM_USER.${D}" >&2
  exit 1
fi
if [[ ! $PORT =~ ^[0-9]+$ ]] || (( 10#$PORT < 1 || 10#$PORT > 65535 )); then
  echo "${RED}Error: port must be an integer between 1 and 65535.${D}" >&2
  exit 1
fi

N_CH=2
RATE=44100
INTERFACE=default
# RFC 3551 L16 is big-endian; pcm_s16le gets an undocumented dynamic RTP PT.
CODEC=pcm_s16be
SDP_FILE="${TMPDIR:-/tmp}/opencode-stream-$$.sdp"
rm -f "$SDP_FILE"

q() { printf '%q' "$1"; }
cmd="tmux set-option -p remain-on-exit on; ffmpeg -f alsa -ac $(q "$N_CH") -ar $(q "$RATE") -i $(q "$INTERFACE") \
  -acodec $(q "$CODEC") -f rtp $(q "rtp://$IP2SEND:$PORT") -sdp_file $(q "$SDP_FILE")"

tmux split-window -h -- "$cmd"

for _ in $(seq 1 50); do
  [[ -s "$SDP_FILE" ]] && break
  sleep 0.1
done
if [[ ! -s "$SDP_FILE" ]]; then
  echo "${RED}Error: ffmpeg did not produce $SDP_FILE.${D}" >&2
  exit 1
fi

echo -e "${MAG}Transferring stream information to Receiver:${D}"
scp -- "$SDP_FILE" "${DEST_USER}@${IP2SEND}:${DEST_PATH}stream.sdp"
rm -f "$SDP_FILE"
