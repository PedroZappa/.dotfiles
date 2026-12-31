#!/usr/bin/env bash

# Internet segment for the tmux status bar.
# Prints a colour-coded connectivity dot, the active interface icon and the
# round-trip time to 1.1.1.1, e.g. "● 󰤨 23ms".
# Results are cached for $TTL seconds so status-bar redraws stay instant.
# Works on macOS and Linux (including Omarchy/Arch).

# shellcheck source=../colors.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../colors.sh"

PING_TARGET=1.1.1.1
TTL=15
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/tmux"
CACHE_FILE="$CACHE_DIR/net-${ZD_PALETTE}"

ICON_WIFI='󰤨' # nf-md-wifi
ICON_ETH='󰀼'  # nf-md-ethernet

os="$(uname -s)"

# Serve a fresh-enough cache entry immediately: no ping on every redraw.
now="$(date +%s)"
cached_at=0
cached_line=""
if [[ -r "$CACHE_FILE" ]]; then
    IFS='|' read -r cached_at cached_line < "$CACHE_FILE" || cached_at=0
    [[ "$cached_at" =~ ^[0-9]+$ ]] || cached_at=0
fi
if (( now - cached_at < TTL )) && [[ -n "$cached_line" ]]; then
    printf '%s\n' "$cached_line"
    exit 0
fi

# Find the default-route interface and decide whether it is wireless.
iface=""
wifi_dev=""
wifi_devs=""
case "$os" in
    Darwin)
        iface="$(route -n get default 2>/dev/null | awk '/^[[:space:]]*interface:/ {print $2; exit}')"
        wifi_dev="$(networksetup -listallhardwareports 2>/dev/null | awk '/Hardware Port: Wi-Fi/{f=1; next} f && /Device:/{print $2; exit}')"
        ;;
    Linux)
        iface="$(ip route show default 2>/dev/null | awk '{for (i=1; i<=NF; i++) if ($i == "dev") {print $(i+1); exit}}')"
        if [[ -z "$iface" ]]; then
            iface="$(route -n 2>/dev/null | awk '$1 == "0.0.0.0" {print $8; exit}')"
        fi
        if command -v iw >/dev/null 2>&1; then
            wifi_devs="$(iw dev 2>/dev/null | awk '$1 == "Interface" {print $2}')"
        fi
        ;;
esac

icon="$ICON_WIFI"
case "$os" in
    Darwin)
        [[ -n "$wifi_dev" && "$iface" == "$wifi_dev" ]] || icon="$ICON_ETH"
        ;;
    Linux)
        if [[ -z "$iface" ]] || { [[ ! -d "/sys/class/net/$iface/wireless" ]] && ! grep -qw "$iface" <<<"$wifi_devs"; }; then
            icon="$ICON_ETH"
        fi
        ;;
esac

# One ping with a hard timeout; parse the RTT.
case "$os" in
    Darwin) ping_args=(-t 1) ;;
    Linux)  ping_args=(-W 1 -w 2) ;;
    *)      ping_args=() ;;
esac

ms=""
if command -v ping >/dev/null 2>&1; then
    if ping_out="$(ping -c 1 -n "${ping_args[@]}" "$PING_TARGET" 2>/dev/null)"; then
        ms="$(awk -F'time=' '/time=/ {split($2, a, " "); print a[1]; exit}' <<<"$ping_out")"
    fi
fi

if [[ -n "$ms" ]]; then
    ms_int="$(printf '%.0f' "$ms" 2>/dev/null)"
    [[ "$ms_int" =~ ^[0-9]+$ ]] || ms_int=""
fi

if [[ -n "${ms_int:-}" ]]; then
    if (( ms_int < 50 )); then
        color="$ZD_BASE_GREEN"
    elif (( ms_int < 150 )); then
        color="$ZD_BASE_YELLOW"
    else
        color="$ZD_BASE_RED"
    fi
    value="${ms_int}ms"
else
    color="$ZD_BASE_RED"
    value="--"
fi

# The segment itself has the bar's black surface (from colors/tmux-dracula.conf); only
# the dot's foreground is colour-coded. #[default] restores the base style.
segment="#[fg=${color}]●#[default] ${icon} ${value} "

# Cache atomically so concurrent redraws never read a partial file.
if mkdir -p "$CACHE_DIR" 2>/dev/null; then
    tmp="$CACHE_DIR/net.$$.tmp"
    trap 'rm -f "$tmp"' EXIT
    if printf '%s|%s\n' "$(date +%s)" "$segment" > "$tmp"; then
        mv -f "$tmp" "$CACHE_FILE"
    fi
fi
printf '%s\n' "$segment"
