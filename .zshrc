###############
 ### General ###
 ###############
 
 # Correct wrong spellings
 setopt correct
 
 # Load colors
 autoload -U colors && colors
 for COLOR in RED GREEN YELLOW BLUE MAGENTA CYAN BLACK WHITE; do
    eval $COLOR='$fg_no_bold[${(L)COLOR}]'
    eval BOLD_$COLOR='$fg_bold[${(L)COLOR}]'
 done
 eval NC='$reset_color'
 
 ##################
 ### Completion ###
 ##################
 
# Load nvm on demand; .zshenv only sets NVM_DIR so non-interactive shells stay fast.
if [[ -s "$NVM_DIR/nvm.sh" ]]; then
  nvm() {
    unset -f nvm
    source "$NVM_DIR/nvm.sh"
    [[ -s "$NVM_DIR/bash_completion" ]] && source "$NVM_DIR/bash_completion"
    nvm "$@"
  }
fi

# Completion setup; compinit runs after zap plugins below.
autoload -Uz compinit
zstyle ':completion:*' menu select
zmodload zsh/complist
fpath=("$DOTFILES/completion_zsh" "$HOME/.zfunc" $fpath)
typeset -U fpath
# Keep zap plugins' .zcompdump/.zsh_history out of $HOME.
[[ -d "$XDG_CACHE_HOME/zsh" ]] || mkdir -p "$XDG_CACHE_HOME/zsh"
ZDOTDIR="$XDG_CACHE_HOME/zsh"

##########################
### Zap Plugin Manager ###
##########################

if [[ -f "${XDG_DATA_HOME:-$HOME/.local/share}/zap/zap.zsh" ]]; then
  source "${XDG_DATA_HOME:-$HOME/.local/share}/zap/zap.zsh"
  plug "zsh-users/zsh-autosuggestions"
  plug "zap-zsh/supercharge"
  plug "hlissner/zsh-autopair"
  plug "zsh-users/zsh-history-substring-search"
  # Only needed when a command is about to run; defer until the first preexec.
  ysu_plugin="${XDG_DATA_HOME:-$HOME/.local/share}/zap/plugins/zsh-you-should-use/you-should-use.plugin.zsh"
  if [[ -f $ysu_plugin ]]; then
    autoload -Uz add-zsh-hook
    _load_ysu() {
      add-zsh-hook -d preexec _load_ysu
      source "${XDG_DATA_HOME:-$HOME/.local/share}/zap/plugins/zsh-you-should-use/you-should-use.plugin.zsh"
    }
    add-zsh-hook preexec _load_ysu
  else
    plug "MichaelAquilina/zsh-you-should-use"
  fi
  plug "zap-zsh/completions"
  plug "zap-zsh/sudo"
  plug "zap-zsh/web-search"
  plug "jeffreytse/zsh-vi-mode"
  # Must be loaded last to highlight bindings from all other plugins.
  plug "zsh-users/zsh-syntax-highlighting"
fi

# Zap's completion plugins call compinit and override history options; finalise
# here with one cached dump and our XDG history settings, keeping compaudit on.
compinit -d "$XDG_CACHE_HOME/zsh/.zshcompdump-$ZSH_VERSION"
_comp_options+=(globdots)
# bun completions (needs compdef from compinit)
[[ -s "$BUN_INSTALL/_bun" ]] && source "$BUN_INSTALL/_bun"
HISTFILE="$XDG_CACHE_HOME/zsh/history"
HISTSIZE=10000
SAVEHIST=10000
setopt HIST_IGNORE_SPACE EXTENDED_HISTORY SHARE_HISTORY

 #######################
 ### Zedro's Scripts ###
 #######################
 
 # tmux
 alias zmux=~/.dotfiles/scripts/tmux/zmux-init.sh
 alias xmux=~/.dotfiles/scripts/tmux/zmux-kill.sh
 source ~/.dotfiles/scripts/zsh/tmux-job-done.zsh
 # metrics
 source ~/.dotfiles/scripts/zsh/project-usage.zsh

 # Check upstream official Strudel packages for updates
 alias strudel-updates="$DOTFILES/scripts/strudel/strudel-updates.sh"
 
 # Screen Recording
 # kill simplescreenrecorder
 alias kill-screenrec=~/.dotfiles/scripts/i3/kill-screenrec.sh
 
 # lulz
 alias greet=~/.dotfiles/scripts/zsh/zsh-greet.sh
 alias zshcow=~/.dotfiles/scripts/zsh/cowsay-fortune.sh
 
 #############
 ### Emoji ###
 #############

zemoji() {
    # Store the original working directory
    local OG_DIR=$(pwd)
    # Navigate to the project directory
    cd ~/.dotfiles/scripts/zemoji/ || return
    # Run the make command to set up the virtual environment and database
    make
    # Activate the virtual environment
    source .venv/bin/activate
    # Execute the Python script
    python app.py
    # Deactivate the virtual environment after the script completes
    deactivate
    cd "$OG_DIR"
}

# Update Projects
update_env() {
    # Store the original working directory
    local OG_DIR=$(pwd)
    # Navigate to the project directory
    cd ~/.dotfiles/scripts/env/zEnv_projects || return
    # Run the make command to set up the virtual environment and database
    make
    # Activate the virtual environment
    source .venv/bin/activate
    # Execute the Python script
    python app.py
    # Deactivate the virtual environment after the script completes
    deactivate
    cd "$OG_DIR"
}

# Show top 21 Commands used (thanks totoro
toppy() {
    history | awk '{CMD[$2]++;count++;}END { for (a in CMD)print CMD[a] " " CMD[a]/count*100 "% " a;}' | grep -v "./" | column -c3 -s " " -t | sort -nr | nl |  head -n 21
}

#######################
### Zedro's Aliases ###
#######################

# NixOS
# Rebuild NixOS
nixr () {
  sudo nixos-rebuild switch --flake "$HOME/.dotfiles/nixos#znix"
}
# Rebuild w/ Debug traces
nixdbg() {
  echo "${GREEN}Rebuilding NixOS from Flake${NC} ${CWD}"
  sudo nixos-rebuild switch --flake "$HOME/.dotfiles/nixos#" --show-trace --print-build-logs --verbose || return 1
  ~/.dotfiles/nixos/result/activate
}
# nix-collect-garbage -> Removes undeclared packaged/deps and symliks
# nix-store --gc -> Optimized Nix Store
alias nixcg="sudo nix-collect-garbage -d && nix-store --gc"
alias nixlg="nix-env --list-generations"
alias nixdg="nix-env --delete-generations"

# Compiling
alias ccw='cc -Wall -Wextra -Werror -g'

# Neovim
alias v='nvim'
alias sv='sudo nvim'
alias vc='vim'
alias nvc='cd $HOME/.config/nvim && nvim'
alias clear_nvim='rm -rf ~/.local/share/nvim'
 
# git
alias ga='git add'
alias gap='git add -p'
alias gst='git status'
alias gc='git commit -m'
alias gp='git push'
alias gl='git pull'
alias gls='git pull && git submodule update --recursive --progress'
alias gcl='git clone'
alias gco='git checkout'
alias gcb='git checkout -b'
alias glgg='git log --oneline --parents --graph --all --decorate'
alias gm='git merge --stat --log'

# Live GitHub Actions list with coloured statuses. Defaults to the current
# branch and works from any subdirectory of a repo. Without -b, the branch is
# re-detected on every refresh, so checking out another branch in the watched
# worktree switches what the watcher follows.
# Usage: ghw [-b BRANCH] [-n SECONDS] [-l LIMIT] [-h]
# Refreshes cost GitHub API calls, so keep the interval >= 15s.
ghactions() {
  emulate -L zsh
  local branch='' interval=30 limit=5 opt pinned=0
  while getopts 'b:n:l:h' opt; do
    case "$opt" in
      b) branch="$OPTARG"; pinned=1 ;;
      n) interval="$OPTARG" ;;
      l) limit="$OPTARG" ;;
      h) print -r -- 'usage: ghw [-b BRANCH] [-n SECONDS] [-l LIMIT] (interval >= 15s)'; return 0 ;;
      *) print -ru2 -- 'usage: ghw [-b BRANCH] [-n SECONDS] [-l LIMIT] (interval >= 15s)'; return 2 ;;
    esac
  done
  if [[ -z "$branch" ]]; then
    branch=$(git branch --show-current 2>/dev/null)
    if [[ -z "$branch" ]]; then
      print -ru2 -- 'ghw: no current branch; use -b BRANCH'
      return 1
    fi
  fi
  if [[ ! "$interval" == <-> || ! "$limit" == <-> ]]; then
    print -ru2 -- 'ghw: -n and -l require positive integers'
    return 2
  fi
  if (( interval < 15 )); then
    print -ru2 -- "ghw: ${interval}s is too aggressive for the GitHub API; using 15s"
    interval=15
  fi
  # The watcher runs this in a subshell in its own CWD, so resolve the branch
  # there on each refresh. Fall back to the startup branch if HEAD detaches.
  local branch_code
  if (( pinned )); then
    branch_code=${(q)branch}
  else
    branch_code='$(git branch --show-current 2>/dev/null || true)'
  fi
  local dotfiles=$HOME/.dotfiles
  # On macOS, redirecting tput's stderr makes it report 80x24 instead of the
  # real terminal/pane size, so call it with stderr untouched.
  local cmd="branch=${branch_code}; branch=\${branch:-${(q)branch}}; \"$dotfiles/scripts/zsh/gh-runs.sh\" \"\$branch\" $limit | awk -v title=\"GitHub Actions · \$branch · refresh ${interval}s\" -v now=\"\$(date '+%a %d %b %Y %H:%M:%S %Z')\" -v cols=\"\$(tput cols)\" -v maxrows=\"\$(tput lines)\" -f \"$dotfiles/scripts/zsh/gh-runs.awk\""
  if (( $+commands[watch] )); then
    watch --color --no-title -n "$interval" "$cmd"
  else
    # GNU watch is not available on macOS; emulate its refresh loop. Build the
    # whole frame before clearing, so slow API calls cannot leave a blank pane.
    while true; do
      local frame
      frame=$(eval "$cmd")
      [[ -n "$frame" ]] && printf '\033[H\033[2J%s' "$frame"
      sleep "$interval"
    done
  fi
}
alias ghw=ghactions

# Valgrind
alias macgrind='docker run -it -v $PWD:/tmp -w /tmp valgrind:1.0'

# Glow Markdown Renderer
[[ -x "$HOME/bin/glow/glow" ]] && alias glow="$HOME/bin/glow/glow"

# alias obsidian='~/.local/share/AppImage/Obsidian-1.7.7.AppImage --no-sandbox'
[[ -x "$HOME/.local/bin/ghostty.AppImage" ]] && alias ghostty="$HOME/.local/bin/ghostty.AppImage"

# Audio
# Send / Read Streams
alias sstream="~/.dotfiles/scripts/audio/send-stream.sh"
alias rstream="~/.dotfiles/scripts/audio/read-stream.sh"

# Art beybee Art
alias toolsman="~/.dotfiles/scripts/zsh/toolsman.sh"

# Status-bar icons, separators, and tmux presentation picker (preview before applying)
alias zd-ui="$DOTFILES/scripts/zd-ui/zd-ui.py"

#################
### Greetings ###
#################

# File system Navigation
# cd || zoxide
if (( $+commands[zoxide] )); then
	eval "$(zoxide init --cmd cd zsh)"
	[[ -t 1 ]] && echo "[Running ${GREEN}zoxide${NC}! 📂]"
else
	[[ -t 1 ]] && echo "[Running ${YELLOW}cd${NC}! 📂]"
fi
# ls || eza
if (( $+commands[eza] )); then
	[[ -t 1 ]] && echo "[Running ${GREEN}eza${NC}! 📊]"
	alias ls='eza'
	alias ll='ls -al'
	alias llx='eza -laZ --total-size'
	alias llg='eza -laZ --total-size --git --git-repos'
else
	[[ -t 1 ]] && echo "[Running ${YELLOW}ls${NC}! ]"
	alias ll='ls -al --color'
fi

# Banners are decorations for real terminals only: they slow down and pollute
# pty-less shells (scp/sftp/CI/embedded terminals). Set DOTFILES_BANNERS=0 to
# disable even in interactive terminals.
if [[ -o interactive && -t 1 && ${DOTFILES_BANNERS:-1} != 0 ]]; then
	if (( $+commands[fastfetch] )); then
		fastfetch
	fi
	greet "$HOST"
	if (( $+commands[lolcat] )); then
		zshcow | lolcat
	else
		zshcow
	fi
fi
 
 # ##########################
 ### Load Starship Prompt ###
 ############################
 
 if command -v starship > /dev/null 2>&1; then
     eval "$(starship init zsh)"
 else
     ZSH_THEME="refined"
 fi
 
 #####################################
 ### Clear google-chrome Singleton* ###
 #####################################

 if [[ $USER == "passunca" ]]; then
   rm -rf ~/.config/google-chrome/Singleton*
 fi
 
(( $+commands[atuin] )) && eval "$(atuin init zsh)"

# Set up fzf key bindings and fuzzy completion (zle needs a real tty)
if (( $+commands[fzf] )) && [[ -t 0 ]]; then
  fzf-file-widget() {
    LBUFFER="${LBUFFER}$(fzf)"
    local ret=$?
    zle reset-prompt
    return $ret
  }
  zle -N fzf-file-widget
  bindkey '^F' fzf-file-widget
  source <(fzf --zsh)
fi

# On-demand keychain loader for OBSIDIAN_API_KEY (see README).
# Secrets are no longer sourced into every shell from .env.
load-obsidian-key() {
  [[ -n ${OBSIDIAN_API_KEY:-} ]] && return 0
  (( $+commands[security] )) || return 1
  OBSIDIAN_API_KEY=$(security find-generic-password -s obsidian-api-key -w 2>/dev/null) || return 1
  export OBSIDIAN_API_KEY
}
#source ${HOME}/.ghcup/env

# opencode
[[ -d "$HOME/.opencode/bin" ]] && export PATH="$HOME/.opencode/bin:$PATH"

if [[ "$TERM_PROGRAM" == "ghostty" ]]; then
    export TERM=xterm-256color
fi

# Zap plugins prepend paths again; deduplicate once at the end.
typeset -U path
export PATH
