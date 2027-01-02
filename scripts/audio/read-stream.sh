#!/usr/bin/env bash
set -euo pipefail

# Load Colors
source ~/.dotfiles/scripts/colors.sh

ffmpeg -analyzeduration 0 -probesize 100 \
    -protocol_whitelist "file,udp,rtp" \
    -i ~/stream.sdp -f sdl "RTP Stream"
