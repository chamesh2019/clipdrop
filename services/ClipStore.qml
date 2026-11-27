pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Persistent clipboard + drag-and-drop store.
 * - Auto-captures Wayland clipboard changes via `wl-paste --watch`.
 * - Accepts dropped text snippets and file URIs (with bounded text previews).
 * - Copies snippets, file contents, or file URIs back out via `wl-copy`.
 */
Singleton {
    id: root

    property var items: []
    property bool autoCapture: true
    property bool hoverShow: false
    property string searchQuery: ""
    property string statusToast: ""
    property int maxItems: 80

    readonly property string dataDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/clipdrop"
    readonly property string storePath: dataDir + "/items.json"
    readonly property string settingsPath: dataDir + "/settings.json"

    property string _lastSelfCopyKey: ""
    property double _lastSelfCopyTime: 0
    property bool _loaded: false
    property bool _settingsLoaded: false

    readonly property var filteredItems: {
        const q = searchQuery.trim().toLowerCase();
        const list = items || [];
        if (q.length === 0) return list;
        return list.filter(it => {
            if ((it.title || "").toLowerCase().indexOf(q) !== -1) return true;
            if ((it.text || "").toLowerCase().indexOf(q) !== -1) return true;
            if ((it.path || "").toLowerCase().indexOf(q) !== -1) return true;
            if ((it.preview || "").toLowerCase().indexOf(q) !== -1) return true;
            return false;
        });
    }

    Component.onCompleted: {
        initDirProc.running = true;
    }

    function showToast(msg) {
        statusToast = msg;
        toastTimer.restart();
    }

    Timer {
        id: toastTimer
        interval: 1800
        onTriggered: root.statusToast = ""
    }

    // Ensure ~/.local/share/clipdrop exists before loading/saving
    Process {
        id: initDirProc
        command: ["mkdir", "-p", root.dataDir]
        onExited: {
            storeFile.reload();
            settingsFile.reload();
        }
    }

    FileView {
        id: settingsFile
        path: root.settingsPath
        blockLoading: false
        printErrors: false
        onLoaded: {
            if (!root._settingsLoaded) {
                root._settingsLoaded = true;
                try {
                    const raw = settingsFile.text();
                    if (raw && raw.trim().length > 0) {
                        const s = JSON.parse(raw);
                        if (typeof s.autoCapture === "boolean") root.autoCapture = s.autoCapture;
                        if (typeof s.hoverShow === "boolean") root.hoverShow = s.hoverShow;
                    }
                } catch (e) {}
            }
        }
        onLoadFailed: {
            root._settingsLoaded = true;
        }
    }

    onAutoCaptureChanged: if (_settingsLoaded) _saveSettings()
    onHoverShowChanged: if (_settingsLoaded) _saveSettings()

    function _saveSettings() {
        const payload = JSON.stringify({
            autoCapture: root.autoCapture,
            hoverShow: root.hoverShow
        }, null, 2);
        saveSettingsProc.environment = ({
            CLIPDROP_JSON: payload,
            CLIPDROP_PATH: root.settingsPath,
            CLIPDROP_DIR: root.dataDir
        });
        saveSettingsProc.running = true;
    }

    Process {
        id: saveSettingsProc
        command: ["sh", "-c", "mkdir -p \"$CLIPDROP_DIR\" && printf '%s' \"$CLIPDROP_JSON\" > \"$CLIPDROP_PATH\""]
    }

    FileView {
        id: storeFile
        path: root.storePath
        blockLoading: false
        printErrors: false
        onLoaded: {
            if (!root._loaded) {
                root._loaded = true;
                try {
                    const raw = storeFile.text();
                    if (raw && raw.trim().length > 0) {
                        const parsed = JSON.parse(raw);
                        if (Array.isArray(parsed)) {
                            root.items = parsed;
                        }
                    }
                } catch (e) {
                    console.warn("ClipDrop: failed to parse items.json:", e);
                }
            }
        }
        onLoadFailed: {
            root._loaded = true;
        }
    }

    Timer {
        id: saveDebounce
        interval: 250
        onTriggered: root._persistNow()
    }

    function _scheduleSave() {
        saveDebounce.restart();
    }

    function _persistNow() {
        const payload = JSON.stringify(root.items, null, 2);
        saveProc.environment = ({ CLIPDROP_JSON: payload, CLIPDROP_PATH: root.storePath, CLIPDROP_DIR: root.dataDir });
        saveProc.running = true;
    }

    Process {
        id: saveProc
        command: ["sh", "-c", "mkdir -p \"$CLIPDROP_DIR\" && printf '%s' \"$CLIPDROP_JSON\" > \"$CLIPDROP_PATH\""]
    }

    // ---- Sort helper: pinned items first, then newest timestamp ----
    function _sortAndTrim(list) {
        const pinned = [];
        const unpinned = [];
        for (let i = 0; i < list.length; i++) {
            if (list[i].pinned) pinned.push(list[i]);
            else unpinned.push(list[i]);
        }
        pinned.sort((a, b) => (b.timestamp || 0) - (a.timestamp || 0));
        unpinned.sort((a, b) => (b.timestamp || 0) - (a.timestamp || 0));
        const keptUnpinned = unpinned.slice(0, Math.max(10, root.maxItems - pinned.length));
        return pinned.concat(keptUnpinned);
    }

    function _makeId() {
        return Date.now().toString(36) + "-" + Math.random().toString(36).slice(2, 7);
    }

    // ---- Add Text Snippet ----
    function addText(text, sourceLabel) {
        if (!text || text.trim().length === 0) return;
        const normalized = text;
        const now = Date.now();

        // Deduplicate by exact text match (bump timestamp, preserve pinned)
        const next = [];
        let existing = null;
        for (let i = 0; i < items.length; i++) {
            const it = items[i];
            if (it.kind === "text" && it.text === normalized) {
                existing = it;
            } else {
                next.push(it);
            }
        }

        const lines = normalized.split(/\r?\n/);
        const firstLine = lines.find(l => l.trim().length > 0) || normalized.trim();
        const title = firstLine.trim().slice(0, 64);

        const item = {
            id: existing ? existing.id : _makeId(),
            kind: "text",
            title: title,
            text: normalized,
            preview: normalized.slice(0, 600),
            lineCount: lines.length,
            charCount: normalized.length,
            pinned: existing ? !!existing.pinned : false,
            source: sourceLabel || "drop",
            timestamp: now
        };

        next.unshift(item);
        items = _sortAndTrim(next);
        _scheduleSave();
    }

    // ---- Add File URI(s) ----
    function _decodeUriToPath(uri) {
        let p = String(uri || "").trim();
        if (p.startsWith("file://")) p = p.slice(7);
        try {
            p = decodeURIComponent(p);
        } catch (e) {}
        return p;
    }

    function _isLikelyTextExt(ext) {
        const textExts = {
            "txt": true, "md": true, "markdown": true, "json": true, "jsonc": true,
            "yaml": true, "yml": true, "toml": true, "ini": true, "conf": true,
            "cfg": true, "env": true, "csv": true, "tsv": true, "xml": true,
            "html": true, "css": true, "scss": true, "js": true, "mjs": true,
            "ts": true, "tsx": true, "jsx": true, "qml": true, "py": true,
            "rs": true, "go": true, "c": true, "h": true, "cpp": true, "hpp": true,
            "java": true, "kt": true, "sh": true, "bash": true, "zsh": true,
            "fish": true, "sql": true, "lua": true, "nix": true, "log": true,
            "diff": true, "patch": true, "gitignore": true, "dockerfile": true
        };
        return !!textExts[(ext || "").toLowerCase()];
    }

    function addUrls(urls, sourceLabel) {
        if (!urls || urls.length === 0) return;
        const now = Date.now();
        let next = items.slice();
        const pathsToPreview = [];

        for (let u = 0; u < urls.length; u++) {
            const rawUri = String(urls[u] || "").trim();
            if (!rawUri || rawUri.startsWith("#")) continue;
            const filePath = _decodeUriToPath(rawUri);
            if (!filePath) continue;
            const canonicalUri = rawUri.startsWith("file://") ? rawUri : ("file://" + encodeURI(filePath));

            const parts = filePath.split("/");
            const name = parts[parts.length - 1] || filePath;
            const dotIdx = name.lastIndexOf(".");
            const ext = (dotIdx > 0 && dotIdx < name.length - 1) ? name.slice(dotIdx + 1).toLowerCase() : "";

            let existing = null;
            next = next.filter(it => {
                if (it.kind === "file" && it.path === filePath) {
                    existing = it;
                    return false;
                }
                return true;
            });

            const itemId = existing ? existing.id : _makeId();
            const item = {
                id: itemId,
                kind: "file",
                title: name,
                name: name,
                ext: ext,
                path: filePath,
                uri: canonicalUri,
                preview: existing ? (existing.preview || "") : "",
                isTextFile: _isLikelyTextExt(ext),
                pinned: existing ? !!existing.pinned : false,
                source: sourceLabel || "drop",
                timestamp: now + u
            };
            next.unshift(item);
            pathsToPreview.push({ id: itemId, path: filePath });
        }

        items = _sortAndTrim(next);
        _scheduleSave();

        for (let p = 0; p < pathsToPreview.length; p++) {
            _loadFilePreview(pathsToPreview[p].id, pathsToPreview[p].path);
        }
    }

    function _loadFilePreview(itemId, filePath) {
        const comp = Qt.createComponent("PreviewLoader.qml");
        // Inline dynamic Process via createQmlObject so parallel drops don't collide
        const proc = Qt.createQmlObject(`
            import QtQuick
            import Quickshell.Io
            Process {
                property string targetId: ""
                property string outText: ""
                stdout: StdioCollector {
                    onStreamFinished: parent.outText = text
                }
            }
        `, root, "PreviewProc");
        proc.targetId = itemId;
        proc.command = [
            "sh", "-c",
            "if [ -f \"$1\" ]; then mime=$(file -b --mime-type \"$1\" 2>/dev/null); case \"$mime\" in text/*|application/json|application/javascript|application/xml|application/x-shellscript|inode/x-empty) head -c 16384 \"$1\" 2>/dev/null ;; esac; fi",
            "sh", filePath
        ];
        proc.onExited.connect(function() {
            const txt = proc.outText || "";
            if (txt.length > 0) {
                const updated = root.items.map(it => {
                    if (it.id === proc.targetId) {
                        return Object.assign({}, it, {
                            preview: txt.slice(0, 800),
                            isTextFile: true
                        });
                    }
                    return it;
                });
                root.items = updated;
                root._scheduleSave();
            }
            proc.destroy();
        });
        proc.running = true;
    }

    // ---- Card Actions ----
    function togglePin(id) {
        const next = items.map(it => {
            if (it.id === id) {
                return Object.assign({}, it, { pinned: !it.pinned });
            }
            return it;
        });
        items = _sortAndTrim(next);
        _scheduleSave();
    }

    function removeItem(id) {
        items = items.filter(it => it.id !== id);
        _scheduleSave();
    }

    function clearUnpinned() {
        items = items.filter(it => !!it.pinned);
        _scheduleSave();
        showToast("Cleared unpinned items");
    }

    // ---- Copy Out via wl-copy ----
    function copyText(text, toastMsg) {
        if (!text) return;
        _lastSelfCopyKey = "text:" + text;
        _lastSelfCopyTime = Date.now();
        copyProc.environment = ({ CLIPDROP_VAL: text });
        copyProc.command = ["sh", "-c", "printf '%s' \"$CLIPDROP_VAL\" | wl-copy"];
        copyProc.running = true;
        showToast(toastMsg || "Copied to clipboard");
    }

    function copyFileContents(path, name) {
        if (!path) return;
        _lastSelfCopyKey = "file-content:" + path;
        _lastSelfCopyTime = Date.now();
        copyProc.environment = ({});
        copyProc.command = ["sh", "-c", "wl-copy < \"$1\"", "sh", path];
        copyProc.running = true;
        showToast("Copied contents of " + (name || "file"));
    }

    function copyFileUri(uri, name) {
        if (!uri) return;
        _lastSelfCopyKey = "uri:" + uri;
        _lastSelfCopyTime = Date.now();
        copyProc.environment = ({ CLIPDROP_URI: uri });
        copyProc.command = ["sh", "-c", "printf '%s\\n' \"$CLIPDROP_URI\" | wl-copy --type text/uri-list"];
        copyProc.running = true;
        showToast("Copied file " + (name || ""));
    }

    Process {
        id: copyProc
    }

    // ---- Auto-capture Wayland clipboard via wl-paste --watch ----
    Process {
        id: clipWatchProc
        running: root.autoCapture
        command: ["wl-paste", "--watch", "echo", "CHANGE"]
        stdout: SplitParser {
            onRead: line => {
                if (line.trim() === "CHANGE" && root.autoCapture) {
                    // Ignore events triggered by our own wl-copy within 900ms
                    if (Date.now() - root._lastSelfCopyTime < 900) return;
                    if (!clipReadTypesProc.running) {
                        clipReadTypesProc.running = true;
                    }
                }
            }
        }
    }

    Process {
        id: clipReadTypesProc
        command: ["wl-paste", "--list-types"]
        property string typesOut: ""
        stdout: StdioCollector {
            onStreamFinished: clipReadTypesProc.typesOut = text
        }
        onExited: code => {
            if (code !== 0) return;
            const types = clipReadTypesProc.typesOut || "";
            if (types.indexOf("text/uri-list") !== -1) {
                if (!clipReadUriProc.running) clipReadUriProc.running = true;
            } else if (types.indexOf("text/plain") !== -1) {
                if (!clipReadTextProc.running) clipReadTextProc.running = true;
            }
        }
    }

    Process {
        id: clipReadUriProc
        command: ["wl-paste", "--type", "text/uri-list"]
        property string outText: ""
        stdout: StdioCollector {
            onStreamFinished: clipReadUriProc.outText = text
        }
        onExited: code => {
            if (code !== 0) return;
            const lines = (clipReadUriProc.outText || "").split(/\r?\n/).filter(l => l.trim().length > 0);
            if (lines.length === 0) return;
            if (Date.now() - root._lastSelfCopyTime < 900 && root._lastSelfCopyKey === ("uri:" + lines[0])) return;
            root.addUrls(lines, "clipboard");
        }
    }

    Process {
        id: clipReadTextProc
        command: ["wl-paste", "--no-newline", "--type", "text/plain"]
        property string outText: ""
        stdout: StdioCollector {
            onStreamFinished: clipReadTextProc.outText = text
        }
        onExited: code => {
            if (code !== 0) return;
            const txt = clipReadTextProc.outText || "";
            if (txt.trim().length === 0) return;
            if (Date.now() - root._lastSelfCopyTime < 900 && root._lastSelfCopyKey === ("text:" + txt)) return;
            root.addText(txt, "clipboard");
        }
    }
}
