# ztimer project directory.
# Sourced by ~/.zshenv and by scripts that need the path outside zsh.
# Add new candidate locations here; the first existing directory wins.
# An existing ZTIMER_PROJECT_PATH always takes precedence.

if [[ -z ${ZTIMER_PROJECT_PATH:-} ]]; then
    for candidate in \
        "$HOME/C0D3/ztimer" \
        "$HOME/C0D3/DEV/ztimer"
    do
        if [[ -d "$candidate" ]]; then
            ZTIMER_PROJECT_PATH="$candidate"
            break
        fi
    done
    unset candidate
fi

if [[ -n ${ZTIMER_PROJECT_PATH:-} ]]; then
    export ZTIMER_PROJECT_PATH
fi
