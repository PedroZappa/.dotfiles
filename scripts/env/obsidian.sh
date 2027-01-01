# Obsidian vault paths.
# Sourced by ~/.zshenv and by scripts that need these paths outside zsh.
# Existing values are preserved, so a machine/session can override them.

case "$(uname -s)" in
    Darwin)
        # Syncthing shares this plain local path; syncing the iCloud Obsidian
        # folder would run two sync engines over the same files.
        default_vault="$HOME/Documents/Zedros-Vault"
        default_lyrics="$HOME/Library/Mobile Documents/iCloud~md~obsidian/Documents/lyrics.vault"
        ;;
    *)
        default_vault="$HOME/Documents/Zedros-Vault"
        default_lyrics="$HOME/Documents/lyrics.vault"
        ;;
esac

: "${OBSIDIAN_VAULT_PATH:=$default_vault}"
: "${OBSIDIAN_LYRICS_VAULT_PATH:=$default_lyrics}"

unset default_vault default_lyrics

export OBSIDIAN_VAULT_PATH OBSIDIAN_LYRICS_VAULT_PATH
