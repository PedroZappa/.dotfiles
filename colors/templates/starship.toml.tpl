# Colors derived from colors/zedro-dracula.toml (Zedro Dracula).
# Regenerate/adjust the palette there and keep these hex values in sync.
# Get editor completions based on the config schema
"$schema" = 'https://starship.rs/config-schema.json'

# https://starship.rs/config/#prompt
# Default Prompt for reference
format = '''
$virtualenv$directory$git_branch$git_commit$git_status$c$cmd_duration$python$nix_shell$shlvl
$jobs$hostname$username $shell $character
'''
right_format = "$status${custom.minitalk}${custom.valgrind}$localip$time $battery$os"

continuation_prompt = '▶▶ '
# Don't print a new line at the start of the prompt
add_newline = false
# Wait 10 milliseconds for starship to check files under the current directory.
scan_timeout = 77

[localip]
ssh_only = true
format = '[$localipv4]($style) '
style = "bold dimmed {{base.fg}}"
disabled = false

[battery]
full_symbol = "🔋"
charging_symbol = "🔌"
discharging_symbol = "⚡"

[[battery.display]]
threshold = 30
style = "bold {{base.red}}"

[character]
format = "$symbol "
error_symbol = "[❭](bold {{base.red}})"
success_symbol = "[❭](bold {{base.yellow}})"
vimcmd_symbol = "[❭ ](bold {{base.green}})"
vimcmd_replace_one_symbol = "[❭ ](bold {{base.purple}})"
vimcmd_replace_symbol = "[❭ ](bold {{base.purple}})"
vimcmd_visual_symbol = "[❭ ](bold {{base.yellow}})"

[directory]
read_only = " 󰌾"
truncate_to_repo = true
style = "bold {{base.cyan}} underline"
truncation_length = 4
truncation_symbol = "../"
format = "[$path]($style)[$lock_symbol]($lock_style) "

[git_branch]
symbol = " "
style = "bold {{base.pink}}"
format = "[on](bold dimmed {{base.fg}})[ ⟪ ](bold {{base.green}})[$symbol$branch(:$remote_branch)]($style)[ ⟫ ](bold {{base.green}})"

[git_commit]
commit_hash_length = 7
tag_symbol = '🔖 '
format = '[\($hash$tag\)]($style) '
style = "bold {{base.yellow}}"
only_detached = true
disabled = false

[git_state]
# format = '([\[$conflicted$renamed$modified$staged$behind$deleted\]]($style) )'
format = '\([$state( $progress_current/$progress_total)]($style)\) '
cherry_pick = '[🍒 PICKING](bold {{base.red}})'
merge = '[󰘭 MERGING](bold {{base.red}})'
rebase = '[󰘭 REBASING](bold {{base.red}})'
revert = '[⎌ REVERTING](bold {{base.red}})'
bisect = '[󰃻 BISECTING](bold {{base.red}})'
disabled = false

[git_status]
format = '([\[$ahead_behind$all_status\]]($style) )'
conflicted = '🏳'
ahead = "🏃${count}"
behind = "🐢 ×${count}"
diverged = "🔱 🏃${ahead_count} 🐢 ×${behind_count}"
up_to_date = '✓'
untracked = '🤷'
stashed = '📦'
modified = '📝'
staged = '[++\($count\)](bold {{base.yellow}})'
renamed = '👅'
deleted = ''

[shell]
format = '[$indicator]($style)'
fish_indicator = '󰈺'
bash_indicator = ''
zsh_indicator = ''
powershell_indicator = '_'
cmd_indicator = ''
unknown_indicator = '?sh'
style = 'bold {{base.yellow}}'
disabled = false

[shlvl]
disabled = false
format = '[$symbol$shlvl]($style)'
style = 'bold {{base.green}}'
repeat = true
symbol = '❯'
repeat_offset = 1
threshold = 0

[cmd_duration]
min_time = 100  # miliseconds
format = "[](bold {{base.cyan}}) [took](bold dimmed {{base.fg}}) [$duration]($style) "
style = "bold {{base.yellow}}"
disabled = false

[status]
format = ' [$symbol$int $signal_name]($style) '
pipestatus_format = '[\[$pipestatus\] => [$symbol$int$common_meaning$signal_name$maybe_int]($style)](bold {{base.cyan}}) '
pipestatus_separator = '[|](bold {{base.cyan}})'
style = 'fg:{{base.yellow}}'
symbol = '[](bold {{base.red}}) '
success_symbol = ' '
not_found_symbol = '[](bold {{base.red}}) '
sigint_symbol = '[](bold {{base.red}})  '
signal_symbol = '󱐌 '
recognize_signal_code = true
map_symbol = true
pipestatus = true
disabled = false

[hostname]
ssh_symbol = " "
ssh_only = false
format = '[\[](bold {{base.green}})[$hostname]($style)[\]](bold {{base.green}})'
trim_at = "-"
style = "bold {{base.yellow}}"
disabled = false

[username]
format = '[\[](bold {{base.green}})[$user]($style)[\]](bold {{base.green}})'
style_user = "bold {{base.purple}}"
style_root = 'black bold'
disabled = false
show_always = true

[os]
format = "[$symbol]($style)"
style = "bold dimmed {{base.fg}}"
disabled = false

[sudo]
symbol = "👩🏻‍💻 "
style = "bold dimmed {{base.fg}}"
disabled = false

[jobs]
format = '[$symbol$number]($style)'
style = "bold {{base.purple}}"
symbol = '✦'
number_threshold = 2
symbol_threshold = 0

[time]
time_format = "%T"
format = "[󱫫 $time]($style)"
style = "bold {{base.green}}"
disabled = false

[aws]
symbol = "  "

[buf]
symbol = " "

[c]
symbol = " "
format = '[via](bold dimmed {{base.fg}}) [$symbol$name $version]($style) '
commands = [[ 'cc', '--version' ], [ 'gcc', '--version' ], [ 'clang', '--version' ]]

[conda]
symbol = " "

[dart]
symbol = " "

[docker_context]
symbol = " "

[custom.dockerfile]
detect_files = ["Dockerfile"] # can specify filters but wildcards are not supported
format = "[ 🐋]({{base.purple}} bold)"
symbol = "🐋"

[elixir]
symbol = " "

[elm]
symbol = " "

[fossil_branch]
symbol = " "

[golang]
symbol = " "

[guix_shell]
symbol = " "

[haskell]
symbol = " "

[haxe]
symbol = " "

[hg_branch]
symbol = " "

[java]
symbol = " "

[julia]
symbol = " "

[lua]
symbol = " "

[memory_usage]
symbol = "󰍛 "

[meson]
symbol = "󰔷 "

[nim]
symbol = "󰆥 "

[nix_shell]
symbol = "  "
impure_msg = '[💩](bold {{base.red}})'
pure_msg = '[😇](bold {{base.green}})'
unknown_msg = '[unknown](bold {{base.yellow}})'
format = 'via [$symbol$state( \($name\))](bold {{base.purple}}) '
style = 'bold {{base.purple}}'
disabled = false
# heuristic = true

[nodejs]
symbol = " "
format = '\[[$symbol($version)]($style)\]'

[os.symbols]
Alpaquita = " "
Alpine = " "
Amazon = " "
Android = " "
Arch = " "
Artix = " "
CentOS = " "
Debian = " "
DragonFly = " "
Emscripten = " "
EndeavourOS = " "
Fedora = " "
FreeBSD = " "
Garuda = "󰛓 "
Gentoo = " "
HardenedBSD = "󰞌 "
Illumos = "󰈸 "
Linux = " "
Mabox = " "
Macos = " "
Manjaro = " "
Mariner = " "
MidnightBSD = " "
Mint = " "
NetBSD = " "
NixOS = " "
OpenBSD = "󰈺 "
openSUSE = " "
OracleLinux = "󰌷 "
Pop = " "
Raspbian = " "
Redhat = " "
RedHatEnterprise = " "
Redox = "󰀘 "
Solus = "󰠳 "
SUSE = " "
Ubuntu = "[](bold {{base.red}})"
Unknown = " "
Windows = "󰍲 "

[package]
symbol = "󰏗 "

[pijul_channel]
symbol = " "

[python]
symbol = " "
format = 'via [${symbol}${pyenv_prefix}(${version} )(\($virtualenv\) )]($style)'
# format = '[($virtualenv )]($style)'
version_format = 'v${raw}'
detect_extensions = ['py']
detect_files = ['.python-version', 'Pipfile', '__init__.py', 'pyproject.toml', 'requirements.txt', 'setup.py', 'tox.ini']
detect_folders = []
pyenv_version_name = true
pyenv_prefix = ""
style = "bold {{base.yellow}}"

[rlang]
symbol = "󰟔 "

[ruby]
symbol = " "

[rust]
symbol = " "

[scala]
symbol = " "

[custom.valgrind]
when  = "pgrep -x valgrind.bin >/dev/null 2>&1"
command = "~/.dotfiles/scripts/starship/valgrind-pid.sh"
format = "[⟪ ](bold {{base.red}})[$symbol]($style) [$output](dimmed underline)[ ⟫](bold {{base.red}}) "
style = "dimmed {{base.fg}}"
symbol = "󱗀"

# kubernetes
[kubernetes]
symbol = "⛵ "
style = "bold dimmed {{base.green}}"
disabled = false

# [custom.minitalk]
# when  = "pidof server"
# command = "~/.dotfiles/scripts/starship/minitalk-pid.sh"
# format = "[⟪ ](bold {{base.red}})[$symbol]($style) [$output](dimmed underline)[ ⟫](bold {{base.red}}) "
# style = "dimmed {{base.fg}}"
# symbol = "󰏶"
