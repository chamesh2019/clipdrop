pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Live matugen palette from ~/.cache/ryoku/colors.json, matching the active
 * Quickshell theme and updating automatically on wallpaper changes.
 */
Singleton {
    id: root

    // Layout & motion tokens
    readonly property int drawerWidth: 368
    readonly property int drawerMargin: 10
    readonly property int edgeTriggerWidth: 3
    readonly property int radiusPanel: 16
    readonly property int radiusCard: 12
    readonly property int radiusPill: 8
    readonly property int animDuration: 220

    property var _palette: ({})

    function _c(key, fallback) {
        return (_palette && _palette[key]) ? _palette[key] : fallback;
    }

    // Material You 3 tokens from matugen
    readonly property color surface:                  _c("surface", "#1a110f")
    readonly property color surfaceContainerLowest:   _c("surfaceContainerLowest", "#140c0a")
    readonly property color surfaceContainerLow:      _c("surfaceContainerLow", "#231917")
    readonly property color surfaceContainer:         _c("surfaceContainer", "#271d1b")
    readonly property color surfaceContainerHigh:     _c("surfaceContainerHigh", "#322825")
    readonly property color surfaceContainerHighest:  _c("surfaceContainerHighest", "#3d322f")
    readonly property color onSurface:                _c("onSurface", "#f1dfda")
    readonly property color onSurfaceVariant:         _c("onSurfaceVariant", "#d8c2bc")
    readonly property color primary:                  _c("primary", "#ffb59e")
    readonly property color onPrimary:                _c("onPrimary", "#55200d")
    readonly property color primaryContainer:         _c("primaryContainer", "#723521")
    readonly property color onPrimaryContainer:       _c("onPrimaryContainer", "#ffdbd0")
    readonly property color secondary:                _c("secondary", "#e7bdb1")
    readonly property color secondaryContainer:       _c("secondaryContainer", "#5d4036")
    readonly property color onSecondaryContainer:     _c("onSecondaryContainer", "#ffdbd0")
    readonly property color tertiary:                 _c("tertiary", "#d7c68d")
    readonly property color tertiaryContainer:        _c("tertiaryContainer", "#52461a")
    readonly property color outline:                  _c("outline", "#a08d87")
    readonly property color outlineVariant:           _c("outlineVariant", "#53433f")
    readonly property color errorColor:               _c("error", "#ffb4ab")
    readonly property color errorContainer:           _c("errorContainer", "#93000a")
    readonly property color onErrorContainer:         _c("onErrorContainer", "#ffdad6")

    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    FileView {
        id: colorsFile
        path: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/ryoku/colors.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(colorsFile.text());
                if (parsed && typeof parsed === "object") {
                    root._palette = parsed;
                }
            } catch (e) {}
        }
        onFileChanged: reload()
    }
}
