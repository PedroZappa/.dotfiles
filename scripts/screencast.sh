#!/usr/bin/env bash
# start|stop screencast

set -o errexit
set -o pipefail

PIDFILE="${HOME}/.screencast.pid"
OUTFILE="/tmp/out.avi"

pid="$(cat "$PIDFILE" 2>/dev/null || true)"
if [[ -n "$pid" && -r "/proc/$pid/comm" && "$(cat "/proc/$pid/comm")" == ffmpeg ]] &&
   tr '\0' ' ' < "/proc/$pid/cmdline" | grep -Fq -- "$OUTFILE"; then

  kill "$pid"
  for _ in $(seq 1 50); do
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.1
  done
  rm -f "$PIDFILE"

  FINALFILE="${HOME}/Videos/ScreenCasts/screencast--$(date +'%Y-%m-%d--%H-%M-%S').avi"
  mkdir -p "$(dirname "$FINALFILE")"
  mv -- "$OUTFILE" "$FINALFILE"
else
  rm -f "$PIDFILE"
  SCREENRES="$(xrandr -q --current | grep '*' | head -n1 | awk '{print $1}')"
  echo $$ > "$PIDFILE"

  # exec replaces this PID with ffmpeg; audio options belong to the output.
  exec ffmpeg -y \
    -f pulse -i default \
    -f x11grab -r 25 -s "$SCREENRES" -i :0.0 \
    -c:v libx264 -c:a libvorbis -ac 2 \
    "$OUTFILE"
fi
