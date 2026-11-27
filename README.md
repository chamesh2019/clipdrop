# ClipDrop

A standalone **Quickshell (`qs`)** right-edge slide-in clipboard and drag-and-drop shelf for Arch Linux (Wayland / Hyprland), styled with live **matugen** Material You 3 colors.

## Features

- **Right-Edge Slide-In Drawer**: Centered vertically (`80%` height), flush to the right screen edge, with dynamic Wayland `Region` input masking so underlying windows are never blocked when collapsed.
- **Drag-Triggered by Default + Optional Hover Show**:
  - Always slides open immediately when dragging text or files to the right screen edge.
  - Toggle **Hover: ON / OFF** in the header to also open on cursor hover at the right edge (and auto-close when leaving hover).
- **Bidirectional Drag & Drop**:
  - **Drop IN**: Drag selected text (`text/plain`) or files (`text/uri-list`) onto the right edge or open drawer. Text/code files automatically load a bounded content preview.
  - **Get OUT**: Drag any card out into another app via native Wayland `Drag.Automatic`, or click a card to copy via `wl-copy` (with a separate **Copy File** pill for text files).
- **Auto-Capture Clipboard**: Watches Wayland clipboard changes via `wl-paste --watch` (**Auto: ON / OFF** toggle in header), persisting items to `~/.local/share/clipdrop/items.json` and settings to `~/.local/share/clipdrop/settings.json`.
- **Live Matugen Theme**: Watches `~/.cache/ryoku/colors.json` and updates automatically on wallpaper changes.
- **IPC Control**: Toggle/open/close from a bar button or keybind via `qs ipc`.

## One-Line Install

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/<your-user>/clipdrop/main/install.sh)"
```

Or from a local clone:

```bash
./install.sh
```

The installer links ClipDrop into `~/.config/quickshell/clipdrop`, checks `quickshell` and `wl-clipboard`, configures Hyprland autostart if `~/.config/hypr/user.lua` is present, and starts ClipDrop.

## Manual Setup & Usage

### Requirements (Arch Linux)
- `quickshell` (or `quickshell-git`)
- `wl-clipboard` (`wl-copy`, `wl-paste`)

### Run
```bash
qs -p /path/to/clipdrop
```

### IPC Commands
```bash
qs ipc -p /path/to/clipdrop call clipdrop toggle
qs ipc -p /path/to/clipdrop call clipdrop open
qs ipc -p /path/to/clipdrop call clipdrop close
```

### Hyprland Autostart
For standard `hyprland.conf`:
```ini
exec-once = qs -p /path/to/clipdrop
```

For Ryoku Lua (`~/.config/hypr/user.lua`):
```lua
hl.exec_cmd("pgrep -f 'qs -p /path/to/clipdrop' >/dev/null || qs -p /path/to/clipdrop")
```

## Project Structure

```text
clipdrop/
├── shell.qml                   # ShellRoot entrypoint & IPC handler
├── install.sh                  # One-line installer & launcher
├── services/
│   ├── ClipStore.qml           # Clipboard watcher, DnD ingestion, persistence
│   └── Theme.qml               # Live matugen palette loader
└── components/
    ├── ClipDropWindow.qml      # Right-edge PanelWindow, Region mask, drawer UI
    └── ClipCard.qml            # Card UI, Drag.Automatic source, copy actions
```
