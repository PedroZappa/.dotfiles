#!/bin/bash
pids=$(pgrep -x valgrind.bin 2>/dev/null) || exit 0
count=$(printf '%s\n' "$pids" | wc -l | tr -d ' ')

if [ "$count" -eq 1 ]; then
  printf '%s\n' "$pids"
elif [ "$count" -gt 1 ]; then
  printf '⚔%s\n' "$count"
fi
