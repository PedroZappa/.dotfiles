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

if [ -z "$TMUX" ]; then
  echo "${RED}Error: This script must be run inside a tmux session.${D}"
  exit 1
fi

validate_ipv4() {
  local ip="$1" octet
  [[ $ip =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || return 1
  for octet in ${ip//./ }; do
    (( octet <= 255 )) || return 1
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
if [[ ! $PORT =~ ^[0-9]+$ ]] || (( PORT < 1 || PORT > 65535 )); then
  echo "${RED}Error: port must be an integer between 1 and 65535.${D}" >&2
  exit 1
fi

N_CH=2
RATE=44100
INTERFACE=default
CODEC=pcm_s16le

q() { printf '%q' "$1"; }
cmd="ffmpeg -f alsa -ac $(q "$N_CH") -ar $(q "$RATE") -i $(q "$INTERFACE") \
  -acodec $(q "$CODEC") -f rtp $(q "rtp://$IP2SEND:$PORT") -sdp_file $(q stream.sdp)"

tmux set-option remain-on-exit on
tmux split-window -h -- "$cmd"

echo -e "${MAG}Transferring stream information to Receiver:${D}"
sleep 1
scp -- "stream.sdp" "${DEST_USER}@${IP2SEND}:${DEST_PATH}"
