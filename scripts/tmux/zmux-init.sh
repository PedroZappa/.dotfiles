#!/usr/bin/env bash
# set -euo pipefail
# Enhanced ZMUX script with interactive workspace selection

# Load Colors
source ~/.dotfiles/scripts/colors.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHOOSE_PROJECT="$SCRIPT_DIR/choose-project.sh"

# Quote a path for a shell command sent to a tmux pane via send-keys.
zmux_quote() {
    local s=$1 out=""
    while [[ $s == *\'* ]]; do
        out+="${s%%\'*}'\\''"
        s=${s#*\'}
    done
    printf "'%s%s'" "$out" "$s"
}
STRUDEL_PROJECTS_ROOT="${REPOS:-$HOME/C0D3/}STRUDEL"

# Workspace Configuration
# Each workspace has: name, description, creation_function
declare -A WORKSPACES
WORKSPACES[rc]="Resource Center:create_rc_session"
WORKSPACES[dev]="Development Environment:create_dev_session"
WORKSPACES[strudel]="Strudel Development:create_strudel_session"
WORKSPACES[opencode]="OpenCode Workspace:create_opencode_session"
# Add more workspaces here in the future:
# WORKSPACES[web]="Web Development:create_web_session"
# WORKSPACES[music]="Music Production:create_music_session"

# Default settings
DEFAULT_WORKSPACES=("rc" "dev" "opencode")
INTERACTIVE=true
NON_INTERACTIVE=false
ATTACH_SESSION="DEV"

# Main pane plus a 2-row bottom strip split in half; plain shells in all three.
# Used for STRUDEL windows, where each new window's panes inherit its own cwd
# (the STRUDEL/ folder for <prefix>c), rather than the session's @project.
STRUDEL_WINDOW_LAYOUT='
    split-window -v -l 2 -c "#{pane_current_path}";
    split-window -h -t :.2 -c "#{pane_current_path}";
    select-pane -t :.1
'

# Same geometry for OPENCODE, with opencode in the main pane and cava in the
# bottom-left pane.
OPENCODE_WINDOW_LAYOUT='
    split-window -v -l 2 -c "#{@project}";
    split-window -h -t :.2 -c "#{@project}";
    send-keys -t :.2 "cava" C-m;
    send-keys -t :.1 "opencode -c" C-m;
    select-pane -t :.1
'

# Help function
show_help() {
    cat << EOF
ZMUX - Zedro's Dev Env Manager

USAGE:
    $0 [OPTIONS] [WORKING_DIRECTORY]

OPTIONS:
    -h, --help              Show this help message
    -w, --workspace LIST    Comma-separated list of workspaces to create
                           Available: ${!WORKSPACES[@]}
    -a, --attach SESSION    Session to attach to after creation (default: DEV)
    -p, --project PATH      Skip fuzzy pickers and use PATH (DEV, OPENCODE, STRUDEL)
    -n, --non-interactive   Skip interactive mode
    -l, --list             List available workspaces
    
EXAMPLES:
    $0                                   # Interactive mode
    $0 -w rc,dev,strudel ~/Projects/app  # Create specific workspaces
    $0 -p ~/C0D3/STRUDEL/strudel-nvim -w strudel
    $0 -n -w dev ~/code                  # Non-interactive, dev only
    $0 --list                            # Show available workspaces
    
WORKSPACES:
EOF
    for workspace in "${!WORKSPACES[@]}"; do
        IFS=':' read -r desc _ <<< "${WORKSPACES[$workspace]}"
        printf "    %-10s %s\n" "$workspace" "$desc"
    done
}

# List workspaces function
list_workspaces() {
    echo "${YEL}Available Workspaces:${D}"
    for workspace in "${!WORKSPACES[@]}"; do
        IFS=':' read -r desc _ <<< "${WORKSPACES[$workspace]}"
        printf "  ${GRN}%-10s${D} - %s\n" "$workspace" "$desc"
    done
}

# Parse command line arguments
parse_arguments() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -h|--help)
                show_help
                exit 0
                ;;
            -w|--workspace)
                if [[ -n $2 && $2 != -* ]]; then
                    IFS=',' read -ra SELECTED_WORKSPACES <<< "$2"
                    INTERACTIVE=false
                    shift 2
                else
                    echo "Error: --workspace requires a value" >&2
                    exit 1
                fi
                ;;
            -a|--attach)
                if [[ -n $2 && $2 != -* ]]; then
                    ATTACH_SESSION="$2"
                    shift 2
                else
                    echo "Error: --attach requires a value" >&2
                    exit 1
                fi
                ;;
            -p|--project)
                if [[ -n ${2:-} && $2 != -* ]]; then
                    PROJECT_OVERRIDE="$2"
                    shift 2
                else
                    echo "Error: --project requires a value" >&2
                    exit 1
                fi
                ;;
            -n|--non-interactive)
                INTERACTIVE=false
                NON_INTERACTIVE=true
                shift
                ;;
            -l|--list)
                list_workspaces
                exit 0
                ;;
            --)
                shift
                break
                ;;
            -*)
                echo "Unknown option: $1" >&2
                show_help
                exit 1
                ;;
            *)
                # This is the working directory
                if [[ -z ${DEV_DIR:-} ]]; then
                    DEV_DIR="$1"
                fi
                shift
                ;;
        esac
    done
}

# Interactive workspace selection
interactive_selection() {
    echo "${YEL}ZMUX${D}${PRP}: Select workspaces to create:${D}"
    echo
    
    local options=()
    local descriptions=()
    
    # Build options array
    for workspace in "${!WORKSPACES[@]}"; do
        IFS=':' read -r desc _ <<< "${WORKSPACES[$workspace]}"
        options+=("$workspace")
        descriptions+=("$desc")
    done
    
    # Add control options
    options+=("all" "default" "done")
    descriptions+=("Select all workspaces" "Select default workspaces (RC + DEV + OPENCODE)" "Finish selection")
    
    local selected=()
    local PS3="${GRN}Choose workspaces (multiple selections allowed): ${D}"
    
    while true; do
        echo
        echo "${MAG}Currently selected:${D} ${selected[*]:-none}"
        echo
        
        select opt in "${options[@]}"; do
            case $REPLY in
                "")
                    echo "Invalid selection. Please try again."
                    break
                    ;;
            esac
            
            case $opt in
                "all")
                    selected=($(printf '%s\n' "${!WORKSPACES[@]}" | sort))
                    echo "${GRN}Selected all workspaces.${D}"
                    break
                    ;;
                "default")
                    selected=("${DEFAULT_WORKSPACES[@]}")
                    echo "${GRN}Selected default workspaces.${D}"
                    break
                    ;;
                "done")
                    if [[ ${#selected[@]} -eq 0 ]]; then
                        echo "${RED}No workspaces selected. Please select at least one.${D}"
                        break
                    fi
                    SELECTED_WORKSPACES=("${selected[@]}")
                    return 0
                    ;;
                "")
                    echo "Invalid selection. Please try again."
                    break
                    ;;
                *)
                    # Check if workspace exists
                    if [[ -n ${WORKSPACES[$opt]:-} ]]; then
                        # Check if already selected
                        local already_selected=false
                        for item in "${selected[@]}"; do
                            if [[ $item == $opt ]]; then
                                already_selected=true
                                break
                            fi
                        done
                        
                        if [[ $already_selected == true ]]; then
                            echo "${YEL}$opt is already selected.${D}"
                        else
                            selected+=("$opt")
                            echo "${GRN}Added $opt to selection.${D}"
                        fi
                    else
                        echo "${RED}Invalid workspace: $opt${D}"
                    fi
                    break
                    ;;
            esac
        done
    done
}

# Detect OS function (unchanged)
detect_os() {
    case "$(uname -s)" in
        Darwin*)    echo "Mac";;
        Linux*)     echo "Linux";;
        CYGWIN*)    echo "Cygwin";;
        MINGW*)     echo "Windows";;
        *)          echo "Unknown";;
    esac
}

# Workspace creation functions
create_rc_session() {
    echo "${GRN}Creating RC (Resource Center) session...${D}"
    
    # Create RC session
    tmux new-session -d -s RC
    
    # Create .dotfiles RC window
    tmux rename-window -t RC:1 '.dotfiles'
    tmux send-keys -t RC:1 'cd $HOME/.dotfiles' C-m
    tmux send-keys -t RC:1 'git pull' C-m
    tmux send-keys -t RC:1 'git submodule update --init --recursive' C-m

    # Create obsidian RC window as a plain vault shell; launch the app by hand.
    tmux new-window -t RC:2 -n 'obsidian' -c "$OBSIDIAN_VAULT_PATH"
    tmux send-keys -t RC:2 "cd $(zmux_quote "$OBSIDIAN_VAULT_PATH")" C-m
    if command -v eza &> /dev/null; then
        tmux send-keys -t RC:2 'eza -al' C-m
    else
        tmux send-keys -t RC:2 'll' C-m
    fi
    
    # Create Btop window
    tmux new-window -t RC:3 -n 'Btop'
    tmux send-keys -t RC:3 'btop' C-m
    
    # Create ztimer window when the project is available on this machine
    if [[ -n ${ZTIMER_PROJECT_PATH:-} && -d "$ZTIMER_PROJECT_PATH" ]]; then
        tmux new-window -t RC:5 -n 'ztimer' -c "$ZTIMER_PROJECT_PATH"
        tmux send-keys -t RC:5 "cd $(zmux_quote "$ZTIMER_PROJECT_PATH")" C-m
        if command -v eza &> /dev/null; then
            tmux send-keys -t RC:5 'eza -al' C-m
        else
            tmux send-keys -t RC:5 'll' C-m
        fi
    fi
}

# Shared project resolution: -p override > fzf picker > non-interactive default.
# Prints the absolute project path to stdout; returns 1 when skipped or invalid.
resolve_project() {
    local label=$1 root=$2 maxdepth=$3 default_dir=$4
    local project
    if [[ -n ${PROJECT_OVERRIDE:-} ]]; then
        project="$PROJECT_OVERRIDE"
    elif [[ $NON_INTERACTIVE == true ]]; then
        project="$default_dir"
        echo "${YEL}Non-interactive mode: using default $label project $project${D}" >&2
    else
        project="$("$CHOOSE_PROJECT" --root "$root" --maxdepth "$maxdepth" --prompt "$label project > ")" || {
            echo "${YEL}No project selected; skipping $label session${D}"
            return 1
        }
    fi

    if [[ ! -d $project ]]; then
        echo "${RED}$label project directory not found: $project${D}" >&2
        return 1
    fi
    printf '%s\n' "$project"
}

# Session-name-conditional hook gives OPENCODE and STRUDEL their 3-pane layouts
# on every new window; other sessions stay single-pane. Initial windows are
# laid out explicitly after @project is set (after-new-session fires too early).
install_layout_hooks() {
    local hook_cmd="if-shell -F '#{==:#{session_name},OPENCODE}' '$OPENCODE_WINDOW_LAYOUT'; if-shell -F '#{==:#{session_name},STRUDEL}' '$STRUDEL_WINDOW_LAYOUT'"
    tmux set-hook -g after-new-window "$hook_cmd"
}

create_dev_session() {
    echo "${GRN}Creating DEV (Development) session...${D}"

    local project="${DEV_PROJECT:-}"
    if [[ ! -d $project ]]; then
        echo "${RED}DEV project directory not found: $project${D}" >&2
        return 1
    fi

    # -c sets each pane's cwd from birth; @project lets future hooks reuse it.
    tmux new-session -d -s DEV -c "$project"
    tmux set-option -t DEV @project "$project"

    tmux rename-window -t DEV:1 "$(basename "$project")"
}

create_strudel_session() {
    echo "${GRN}Creating Strudel (Audio Programming) session...${D}"

    local project
    project="$(resolve_project STRUDEL "$STRUDEL_PROJECTS_ROOT" 1 "$STRUDEL_PROJECTS_ROOT/strudel.zedro")" || return 1

    tmux new-session -d -s STRUDEL -c "$project"
    tmux set-option -t STRUDEL @project "$project"

    tmux split-window -v -l 2 -c "$project" -t STRUDEL:1
    tmux split-window -h -c "$project" -t STRUDEL:1.2
    tmux select-pane -t STRUDEL:1.1
    tmux rename-window -t STRUDEL:1 "$(basename "$project")"
}

create_opencode_session() {
    echo "${GRN}Creating OPENCODE (OpenCode) session...${D}"

    local dir="${DEV_PROJECT:-}"
    if [[ ! -d $dir ]]; then
        echo "${RED}OPENCODE project directory not found: $dir${D}" >&2
        return 1
    fi
    tmux new-session -d -s OPENCODE -c "$dir"
    tmux set-option -t OPENCODE @project "$dir"

    # Replace the initial blank window so it gets the hook layout as well.
    tmux new-window -t OPENCODE -n 'opencode' -c "$dir"
    tmux kill-window -t OPENCODE:1
}

# Example template for adding new workspaces
# create_web_session() {
#     echo "${GRN}Creating Web Development session...${D}"
#     tmux new-session -d -s WEB
#     tmux rename-window -t WEB:1 'frontend'
#     tmux send-keys -t WEB:1 "cd '$DEV_DIR'" C-m
#     tmux new-window -t WEB:2 -n 'backend'
#     tmux send-keys -t WEB:2 "cd '$DEV_DIR'" C-m
#     # Add more web-specific setup here
# }

# Main execution function
main() {
    # Initialize
    echo "${YEL}ZMUX${D}${PRP}: Initializing Dev Env...${D} ${GRN}${D}"
    
    # System detection
    OS=$(detect_os)
    ARCH=$(uname -m)
    echo "Detected OS: ${MAG}${OS}${D}"
    echo "Detected architecture: ${MAG}${ARCH}${D}"
    
    # Project/vault paths come from ~/.zshenv. The shared env files also
    # handle zmux being launched from a non-zsh parent process.
    for env_file in obsidian.sh ztimer.sh; do
        source "${DOTFILES:-$HOME/.dotfiles}/scripts/env/$env_file"
    done
    
    # Set working directory
    if [[ -z ${DEV_DIR:-} ]]; then
        DEV_DIR=$HOME
    fi
    
    # Handle zoxide/directory resolution; used as the non-interactive default
    # project for DEV and OPENCODE.
    FULL_DEV_DIR="$DEV_DIR"
    if command -v zoxide &> /dev/null; then
        FULL_DEV_DIR=$(zoxide query "$DEV_DIR" 2>/dev/null || printf '%s' "$DEV_DIR")
    fi
    [[ -n $FULL_DEV_DIR ]] || FULL_DEV_DIR="$DEV_DIR"
    
    # Interactive or non-interactive selection
    if [[ $INTERACTIVE == true && ${#SELECTED_WORKSPACES[@]} -eq 0 ]]; then
        interactive_selection
    elif [[ ${#SELECTED_WORKSPACES[@]} -eq 0 ]]; then
        # Use default workspaces if none specified
        SELECTED_WORKSPACES=("${DEFAULT_WORKSPACES[@]}")
    fi
    
    echo
    echo "${YEL}Creating selected workspaces:${D} ${SELECTED_WORKSPACES[*]}"
    echo

    # DEV and OPENCODE share one project pick across all of C0D3, even when
    # only one of the two workspaces was requested.
    DEV_PROJECT=""
    local needs_dev_project=false
    for workspace in "${SELECTED_WORKSPACES[@]}"; do
        if [[ $workspace == dev || $workspace == opencode ]]; then
            needs_dev_project=true
            break
        fi
    done
    if [[ $needs_dev_project == true ]]; then
        DEV_PROJECT="$(resolve_project 'DEV/OPENCODE' "${REPOS:-$HOME/C0D3/}" 2 "$FULL_DEV_DIR")" || {
            DEV_PROJECT=""
            echo "${YEL}Skipping DEV and OPENCODE sessions${D}"
        }
    fi

    # tmux needs a running server before global hooks can be installed.
    BOOT_SESSION="_ZMUX_BOOT_$$"
    tmux new-session -d -s "$BOOT_SESSION"
    install_layout_hooks

    # Create selected workspaces
    for workspace in "${SELECTED_WORKSPACES[@]}"; do
        if [[ -n ${WORKSPACES[$workspace]:-} ]]; then
            IFS=':' read -r _ func_name <<< "${WORKSPACES[$workspace]}"
            if command -v "$func_name" >/dev/null 2>&1; then
                "$func_name"
            else
                echo "${RED}Error: Function $func_name not found for workspace $workspace${D}"
            fi
        else
            echo "${RED}Error: Unknown workspace: $workspace${D}"
        fi
    done
    
    tmux kill-session -t "$BOOT_SESSION" 2>/dev/null || true

    echo
    echo "${GRN}All selected workspaces created successfully!${D}"
    echo
    
    # Attach to the specified session
    if tmux has-session -t "$ATTACH_SESSION" 2>/dev/null; then
        echo "${GRN}Attaching to $ATTACH_SESSION session...${D}"
        tmux attach-session -t "$ATTACH_SESSION:1"
    else
        echo "${YEL}Session $ATTACH_SESSION not found. Available sessions:${D}"
        tmux list-sessions
        echo
        echo "${YEL}Please attach manually using: tmux attach-session -t <session-name>${D}"
    fi
    
    echo "${YEL}ZMUX${D}${PRP}: Dev Env ${RED}Destroyed!${D} 💣"
}

# Parse command line arguments
parse_arguments "$@"

# Run main function
main

