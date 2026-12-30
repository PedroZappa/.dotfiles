#!/usr/bin/env bash

# Load Colors from the local checkout; never fetch and execute remote shell code.
if [ -f "$HOME/.dotfiles/scripts/colors.sh" ]; then
    source "$HOME/.dotfiles/scripts/colors.sh"
elif [ -f "$HOME/colors.sh" ]; then
    source "$HOME/colors.sh"
else
    echo "Error: scripts/colors.sh not found in ~/.dotfiles" >&2
    exit 1
fi

echo "${GRN}${B}Create a custom dconf profile${D}"
sudo mkdir -p /etc/dconf/db/gdm.d/
echo '[org/gnome/desktop/screensaver]' | sudo tee /etc/dconf/db/gdm.d/z-screensaver > /dev/null
echo 'picture-uri="file:///$HOME/.dotfiles/wallpapers/bbln_black.jpg"' | sudo tee -a /etc/dconf/db/gdm.d/z-screensaver > /dev/null

echo "${GRN}${B}Update dconf database${D}"
sudo dconf update
