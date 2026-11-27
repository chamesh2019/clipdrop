#!/usr/bin/env bash
set -euo pipefail

REPO_URL="${CLIPDROP_REPO:-https://github.com/chamesh2019/clipdrop.git}"
QS_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"
TARGET_DIR="$QS_CONFIG_DIR/clipdrop"

# Determine source directory (local repo if run from checkout, otherwise clone)
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)"
if [[ -n "$SCRIPT_DIR" && -f "$SCRIPT_DIR/shell.qml" ]]; then
    INSTALL_SRC="$SCRIPT_DIR"
else
    INSTALL_SRC="${XDG_DATA_HOME:-$HOME/.local/share}/clipdrop-src"
    if [[ -d "$INSTALL_SRC/.git" ]]; then
        git -C "$INSTALL_SRC" pull --ff-only
    else
        git clone --depth 1 "$REPO_URL" "$INSTALL_SRC"
    fi
fi

# Check dependencies
missing=()
command -v qs >/dev/null 2>&1 || missing+=("quickshell")
command -v wl-copy >/dev/null 2>&1 || missing+=("wl-clipboard")
if (( ${#missing[@]} > 0 )); then
    echo "Missing dependencies: ${missing[*]}"
    if command -v pacman >/dev/null 2>&1; then
        echo "Install with: sudo pacman -S ${missing[*]}"
    fi
    exit 1
fi

# Link into ~/.config/quickshell/clipdrop
mkdir -p "$QS_CONFIG_DIR"
if [[ -L "$TARGET_DIR" || -e "$TARGET_DIR" ]]; then
    rm -rf "$TARGET_DIR"
fi
ln -s "$INSTALL_SRC" "$TARGET_DIR"

# Add Hyprland autostart if Ryoku's ~/.config/hypr/user.lua exists
HYPR_USER="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/user.lua"
AUTOSTART_LINE="hl.exec_cmd(\"pgrep -f 'qs -p $INSTALL_SRC' >/dev/null || qs -p $INSTALL_SRC\")"
if [[ -f "$HYPR_USER" ]] && ! grep -qF "clipdrop" "$HYPR_USER"; then
    printf '\n-- Autostart ClipDrop\n%s\n' "$AUTOSTART_LINE" >> "$HYPR_USER"
    echo "Added autostart to $HYPR_USER"
fi

# Restart or start ClipDrop
existing_pid="$(ps -eo pid,args | awk -v p="$INSTALL_SRC" '$0 ~ "qs -p " p && !/awk/ {print $1}' | head -n1 || true)"
if [[ -n "$existing_pid" ]]; then
    kill "$existing_pid" || true
    sleep 0.3
fi
nohup qs -p "$INSTALL_SRC" >/tmp/clipdrop.log 2>&1 &
disown || true

echo "ClipDrop installed and running from $INSTALL_SRC (linked at $TARGET_DIR)."
