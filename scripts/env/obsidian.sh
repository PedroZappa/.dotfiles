# Obsidian vault paths.
# Sourced by ~/.zshenv and by scripts that need these paths outside zsh.
# Existing non-iCloud values are preserved, so a machine/session can override them.

case "$(uname -s)" in
    Darwin)
        # Desktop & Documents is iCloud-managed on macOS, so the Syncthing
        # vault lives outside ~/Documents. Never let a stale inherited iCloud
        # Obsidian path win over the Syncthing vault.
        default_vault="$HOME/Obsidian/Zedros-Vault"
        default_lyrics="$HOME/Library/Mobile Documents/iCloud~md~obsidian/Documents/lyrics.vault"
        if [[ ${OBSIDIAN_VAULT_PATH:-} == "$HOME/Library/Mobile Documents/iCloud~md~obsidian/Documents/Zedros-Vault" ]]; then
            unset OBSIDIAN_VAULT_PATH
        fi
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
