#!/usr/bin/env bash
# Simple Stopwatch Script
# Press Ctrl+C to stop the timer.
#

# Load Colors from the local checkout; never fetch and execute remote shell code.
if [ -f "$HOME/.dotfiles/scripts/colors.sh" ]; then
    source "$HOME/.dotfiles/scripts/colors.sh"
elif [ -f "$HOME/colors.sh" ]; then
    source "$HOME/colors.sh"
else
    echo "Error: scripts/colors.sh not found in ~/.dotfiles" >&2
    exit 1
fi

seconds=0

# Catch Ctrl+C (SIGINT) and exit gracefully.
trap "echo; exit" SIGINT

while true; do
  # Calculate hours, minutes, and seconds.
  hrs=$(( seconds / 3600 ))
  mins=$(( (seconds % 3600) / 60 ))
  secs=$(( seconds % 60 ))
  
  # Print the elapsed time in hh:mm:ss format on the same line.
  printf "\r${BGRN}%02d:%02d:%02d${D}" "$hrs" "$mins" "$secs" 
  
  sleep 1
  seconds=$(( seconds + 1 ))
done

