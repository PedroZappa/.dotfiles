#!/usr/bin/env bash
# set -euo pipefail
# -e : Exit immediately if a command exits with a non-zero status;
# -u : Treat unset variables as an error and exit;
# -o pipeline : Set the exit status to the last command in the pipeline that failed.

# Color Codes
# Run the following command to get list of available colors
# bash -c 'for c in {0..255}; do tput setaf $c; tput setaf $c | cat -v; echo =$c; done'

# Load Colors from the local checkout; never fetch and execute remote shell code.
if [ -f "$HOME/.dotfiles/scripts/colors.sh" ]; then
    source "$HOME/.dotfiles/scripts/colors.sh"
elif [ -f "$HOME/colors.sh" ]; then
    source "$HOME/colors.sh"
else
    echo "Error: scripts/colors.sh not found in ~/.dotfiles" >&2
    exit 1
fi

# Install tpm (Tmux Plugin Manager)
install_tpm() {
	if [[ ! -d "$HOME/.tmux/plugins/tpm" ]]; then
		echo "${YEL}Installing tpm...${D}"
		git clone https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm"
		echo "${YEL}${B}tpm installation complete.${PRP} 󰩑 ${D}"
	else
		echo "${YEL}tpm already installed. ${PRP} 󰩑 ${D}"
	fi
}

install_tpm
