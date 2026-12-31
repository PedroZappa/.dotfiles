# Mark a tmux window with the palette's green when a command takes at least
# $TMUX_JOB_DONE_MIN_SECONDS (default 3) and succeeds while its pane is not
# visible, or the palette's red when it fails. ~/.tmux.conf clears the marker
# when the window is selected.
#
# Source from .zshrc: source ~/.dotfiles/scripts/zsh/tmux-job-done.zsh

if [[ -z ${TMUX:-} ]]; then
  return 0
fi

zmodload zsh/datetime

_tmux_job_done_min=${TMUX_JOB_DONE_MIN_SECONDS:-3}
if [[ ! $_tmux_job_done_min == <-> ]]; then
  _tmux_job_done_min=3
fi

typeset -g _tmux_job_done_start

_tmux_job_done_preexec() {
  [[ -n ${TMUX_PANE:-} ]] && _tmux_job_done_start=$EPOCHREALTIME
}

_tmux_job_done_precmd() {
  local exit_status=$?
  local start=${_tmux_job_done_start:-}
  _tmux_job_done_start=
  [[ -n $start && -n ${TMUX_PANE:-} ]] || return 0
  (( EPOCHREALTIME - start >= _tmux_job_done_min )) || return 0

  # Skip the alert if this pane is currently on screen: the job was checked.
  local state
  state=$(tmux list-panes -a -F '#{pane_id}#{window_active}#{pane_active}' 2>/dev/null) || return 0
  local -a panes
  panes=(${(f)state})
  (( ${panes[(Ie)${TMUX_PANE}11]} )) && return 0

  # Read the palette hex values in a subshell so this hook never changes the
  # shell's own color variables.
  local -a palette
  palette=("${(@f)$(source "${DOTFILES:-$HOME/.dotfiles}/scripts/colors.sh" 2>/dev/null \
    && printf '%s\n%s\n' "$ZD_BASE_GREEN" "$ZD_BASE_RED")}")
  (( ${#palette} == 2 )) || return 0

  local color=${palette[1]}
  (( exit_status != 0 )) && color=${palette[2]}
  tmux set-option -wq -t "$TMUX_PANE" @job_done "$color"
  # Redraw attached clients now instead of waiting for status-interval.
  tmux refresh-client 2>/dev/null || true
}

autoload -Uz add-zsh-hook
add-zsh-hook preexec _tmux_job_done_preexec
add-zsh-hook precmd _tmux_job_done_precmd
