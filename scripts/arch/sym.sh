#!/usr/bin/env bash

# Color Codes note remains the same
# bash -c 'for c in {0..255}; do tput setaf $c; tput setaf $c | cat -v; echo =$c; done'

# Enable error handling
# set -euo pipefail

# Load Colors from the local checkout only (never fetch and source remote code).
if [ -d ~/.dotfiles ] && [ -f ~/.dotfiles/scripts/colors.sh ]; then
    source ~/.dotfiles/scripts/colors.sh
elif [ -f ~/colors.sh ]; then
    source ~/colors.sh
else
    echo "Error: scripts/colors.sh not found in ~/.dotfiles" >&2
    exit 1
fi

# Check bash version for associative array support
if [ "${BASH_VERSINFO:-0}" -lt 4 ]; then
    echo "Error: This script requires bash version 4.0 or higher (use scripts/setup.sh on macOS)." >&2
    exit 1
fi

# Get $SUDO_USER home directory without eval
if [ -n "$SUDO_USER" ] && command -v getent >/dev/null 2>&1; then
    HOME=$(getent passwd "$SUDO_USER" | cut -d: -f6)
fi

# Detect OS
detect_os() {
    case "$(uname -s)" in
        Darwin*)    echo "Mac";;
        Linux*)     echo "Linux";;
        CYGWIN*)    echo "Cygwin";;
        MINGW*)     echo "Windows";;
        *)          echo "Unknown";;
    esac
}

OS=$(detect_os)
echo "Detected OS: ${MAG}${OS}${D}"

# Associative array defining source and target FILES
declare -A FILES=(
    ["$HOME/.dotfiles/ghostty"]="$HOME/.config/ghostty"
    ["$HOME/.dotfiles/.zshrc"]="$HOME/.zshrc"
    ["$HOME/.dotfiles/.zshenv"]="$HOME/.zshenv"
    ["$HOME/.dotfiles/nushell/"]="$HOME/.config/nushell"
    ["$HOME/.dotfiles/.gitconfig"]="$HOME/.gitconfig"
    ["$HOME/.dotfiles/starship.toml"]="$HOME/.config/starship.toml"
    ["$HOME/.dotfiles/.gdbinit"]="$HOME/.gdbinit"
    ["$HOME/.dotfiles/.lnav"]="$HOME/.config/.lnav"
    ["$HOME/.dotfiles/.editorconfig"]="$HOME/.editorconfig"
    ["$HOME/.dotfiles/.vimrc"]="$HOME/.vimrc"
    ["$HOME/.dotfiles/nvim/"]="$HOME/.config/nvim"
    ["$HOME/.dotfiles/fzf"]="$HOME/.config/fzf"
    ["$HOME/.dotfiles/omarchy/zedro-dracula/"]="$HOME/.config/omarchy/themes/zedro-dracula"
    ["$HOME/.dotfiles/.clang-format"]="$HOME/.clang-format"
    # ["$HOME/.dotfiles/.tmux.conf.local"]="$HOME/.tmux.conf.local"
    ["$HOME/.dotfiles/.tmux.conf"]="$HOME/.tmux.conf"
    ["$HOME/.dotfiles/kitty/"]="$HOME/.config/kitty"
    ["$HOME/.dotfiles/btop/"]="$HOME/.config/btop"
    ["$HOME/.dotfiles/bat/"]="$HOME/.config/bat"
    ["$HOME/.dotfiles/atuin/"]="$HOME/.config/atuin"
    ["$HOME/.dotfiles/posting/"]="$HOME/.config/posting/"
    #["$HOME/.dotfiles/hypr/"]="$HOME/.config/hypr"
    #["$HOME/.dotfiles/fuzzel.ini"]="$HOME/.config/fuzzel.ini/"
    #["$HOME/.dotfiles/waybar/"]="$HOME/.config/waybar"
    #["$HOME/.dotfiles/eww/"]="$HOME/.config/eww"
    ["$HOME/.dotfiles/spotify-player/"]="$HOME/.config/spotify-player"
    #["$HOME/.dotfiles/.mcphost.json"]="$HOME/.mcphost.json"
    ["$HOME/.dotfiles/opencode/opencode.json"]="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/opencode.json"
    ["$HOME/.dotfiles/opencode/cli.json"]="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/cli.json"
    ["$HOME/.dotfiles/opencode/AGENTS.md"]="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/AGENTS.md"
    ["$HOME/.dotfiles/opencode/commands"]="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/commands"
    ["$HOME/.dotfiles/opencode/agents"]="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/agents"
    ["$HOME/.dotfiles/opencode/themes/"]="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/themes"
)

# Add VSCode
if [[ "$OS" == "Mac" ]]; then
  FILES["$HOME/.dotfiles/code/settings.json"]="$HOME/Library/Application Support/Code/User/settings.json"
elif [[ "$OS" == "Linux" ]]; then
  FILES["$HOME/.dotfiles/code/settings.json"]="$HOME/.config/Code/User/settings.json"
elif [[ "$OS" == "Windows" ]]; then
  APPDATA=$(cygpath -w "$USERPROFILE")
  FILES["$HOME/.dotfiles/code/settings.json"]="$APPDATA/Code/User/settings.json"
fi

# Define the backup directory with timestamp
BACKUP_DIR="$HOME/.dotfiles_bak/$(date +%Y%m%d_%H%M%S)"
(umask 077; mkdir -p "$BACKUP_DIR")

# Create symlinks to .dotfiles
create_symlink() {
    local SRC="$1"
    local DEST="$2"

    # Check if source exists
    if [ ! -e "$SRC" ]; then
        echo "${RED}Error: Source $SRC does not exist${D}" >&2
        return 1
    fi

    # Preserve a consumer machine's local OpenCode config
    if { [ "$SRC" = "$HOME/.dotfiles/opencode/opencode.json" ] || [ "$SRC" = "$HOME/.dotfiles/opencode/cli.json" ]; } && [ -f "$DEST" ] && [ ! -L "$DEST" ]; then
        echo "${YEL}Skipping local consumer config: $DEST${D}" >&2
        return 0
    fi

    # Backup existing destination if it exists
    if [ -e "$DEST" ] || [ -L "$DEST" ]; then
        local BASENAME=$(basename "$SRC")
        mv "$DEST" "$BACKUP_DIR/${BASENAME}_bak"
        echo "${YEL}Moved existing ${PRP}$SRC ${YEL}to ${PRP}$BACKUP_DIR/${BASENAME}_bak${D}"
    fi

    # Create the symlink
    ln -s "$SRC" "$DEST"
    echo "${YEL}Created symlink from ${GRN}$SRC ${YEL}to ${PRP}$DEST${D}"
}

# Create symlinks with error tracking
ERRORS=0
for SRC in "${!FILES[@]}"; do
    DEST=${FILES[$SRC]}
    if ! create_symlink "$SRC" "$DEST"; then
        ((ERRORS++))
    fi
done

# Final status message
if [ $ERRORS -eq 0 ]; then
    echo "${B}${GRN}󰄬 ${PRP}${USER}${YEL}'s .dotfiles symlinking completed successfully. ${GRN}💻${D}"
else
    echo "${B}${RED}󰄮 ${PRP}${USER}${YEL}'s .dotfiles symlinking completed with $ERRORS errors. ${RED}⚠${D}" >&2
    exit 1
fi
