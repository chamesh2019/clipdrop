import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../services"

PanelWindow {
    id: win

    property bool drawerOpen: false
    property bool pinnedOpen: false
    property bool openedByDrag: false
    property bool openedByHover: false
    property bool draggingOut: false
    property bool searchFocused: false

    readonly property bool shouldAutoHide: (openedByDrag || (ClipStore.hoverShow && openedByHover)) && !pinnedOpen && !draggingOut

    function openFromButton() {
        openedByDrag = false;
        openedByHover = false;
        drawerOpen = true;
        leaveTimer.stop();
    }

    function openFromDrag() {
        openedByDrag = true;
        drawerOpen = true;
        leaveTimer.stop();
    }

    function openFromHover() {
        openedByHover = true;
        drawerOpen = true;
        leaveTimer.stop();
    }

    function toggle() {
        if (drawerOpen) {
            close();
        } else {
            openFromButton();
        }
    }

    function close() {
        leaveTimer.stop();
        hoverDwellTimer.stop();
        drawerOpen = false;
        openedByDrag = false;
        openedByHover = false;
        searchFocused = false;
    }

    anchors {
        top: true
        bottom: true
        right: true
    }

    implicitWidth: Theme.drawerWidth + 8
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "clipdrop"
    WlrLayershell.keyboardFocus: (drawerOpen && searchFocused)
        ? WlrKeyboardFocus.OnDemand
        : WlrKeyboardFocus.None

    // Dynamic input mask:
    // - When closed: ONLY the 3px right-edge DropArea strip accepts input.
    // - When open/animating: covers the centered 80%-height drawer flush to the right edge.
    mask: Region {
        item: maskProxy
    }

    Item {
        id: maskProxy
        readonly property real openSpan: Math.max(Theme.edgeTriggerWidth, win.width - drawerContainer.x)
        x: win.width - openSpan
        y: (win.width - drawerContainer.x > Theme.edgeTriggerWidth) ? drawerContainer.y : 0
        width: openSpan
        height: (win.width - drawerContainer.x > Theme.edgeTriggerWidth) ? drawerContainer.height : win.height
    }

    // Leave debounce: auto-closes when opened by drag, or when hoverShow is enabled and cursor leaves
    Timer {
        id: leaveTimer
        interval: 360
        onTriggered: {
            if (win.shouldAutoHide && !drawerDrop.containsDrag && !drawerHover.hovered && !edgeHoverTrigger.hovered) {
                win.close();
            }
        }
    }

    Timer {
        id: hoverDwellTimer
        interval: 70
        onTriggered: {
            if (ClipStore.hoverShow && edgeHoverTrigger.hovered && !win.drawerOpen) {
                win.openFromHover();
            }
        }
    }

    // 3px right-edge trigger strip:
    // - Always opens on drag (DropArea.entered)
    // - Opens on cursor hover only when ClipStore.hoverShow is enabled
    DropArea {
        id: edgeDropTrigger
        anchors {
            top: parent.top
            bottom: parent.bottom
            right: parent.right
        }
        width: Theme.edgeTriggerWidth

        onEntered: drag => {
            win.openFromDrag();
        }

        HoverHandler {
            id: edgeHoverTrigger
            enabled: ClipStore.hoverShow
            onHoveredChanged: {
                if (hovered && ClipStore.hoverShow && !win.drawerOpen) {
                    hoverDwellTimer.restart();
                } else if (!hovered) {
                    hoverDwellTimer.stop();
                    if (win.shouldAutoHide && !drawerHover.hovered) {
                        leaveTimer.restart();
                    }
                }
            }
        }
    }

    // Subtle edge indicator only while dragging over the edge
    Rectangle {
        anchors {
            right: parent.right
            verticalCenter: parent.verticalCenter
        }
        width: 3
        height: 96
        radius: 2
        color: Theme.primary
        opacity: edgeDropTrigger.containsDrag ? 0.9 : 0.0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }

    // Sliding drawer container (80% height, vertically centered, flush to right edge)
    Item {
        id: drawerContainer
        width: Theme.drawerWidth
        height: Math.round(win.height * 0.80)
        y: Math.round((win.height - height) / 2)
        x: win.drawerOpen ? (win.width - Theme.drawerWidth) : win.width

        Behavior on x {
            NumberAnimation {
                duration: Theme.animDuration
                easing.type: Easing.OutCubic
            }
        }

        HoverHandler {
            id: drawerHover
            onHoveredChanged: {
                if (hovered) {
                    leaveTimer.stop();
                } else if (win.shouldAutoHide) {
                    leaveTimer.restart();
                }
            }
        }

        DropArea {
            id: drawerDrop
            anchors.fill: parent

            onEntered: drag => {
                leaveTimer.stop();
            }
            onExited: {
                if (win.shouldAutoHide && !drawerHover.hovered) {
                    leaveTimer.restart();
                }
            }
            onDropped: drop => {
                let handled = false;
                if (drop.hasUrls && drop.urls && drop.urls.length > 0) {
                    ClipStore.addUrls(drop.urls, "drop");
                    handled = true;
                } else if (drop.hasText && drop.text && drop.text.trim().length > 0) {
                    ClipStore.addText(drop.text, "drop");
                    handled = true;
                } else {
                    const uriStr = drop.getDataAsString("text/uri-list");
                    if (uriStr && uriStr.trim().length > 0) {
                        ClipStore.addUrls(uriStr.split(/\r?\n/), "drop");
                        handled = true;
                    } else {
                        const txtStr = drop.getDataAsString("text/plain");
                        if (txtStr && txtStr.trim().length > 0) {
                            ClipStore.addText(txtStr, "drop");
                            handled = true;
                        }
                    }
                }
                if (handled) {
                    drop.acceptProposedAction();
                    ClipStore.showToast("Added to ClipDrop");
                }
                if (win.shouldAutoHide && !drawerHover.hovered) {
                    leaveTimer.restart();
                }
            }
        }

        // Main panel surface
        Rectangle {
            id: panelBg
            anchors.fill: parent
            topLeftRadius: Theme.radiusPanel
            bottomLeftRadius: Theme.radiusPanel
            topRightRadius: 0
            bottomRightRadius: 0
            color: Theme.alpha(Theme.surface, 0.96)
            border.width: 1
            border.color: drawerDrop.containsDrag ? Theme.primary : Theme.outlineVariant

            Behavior on border.color { ColorAnimation { duration: 140 } }

            ColumnLayout {
                anchors {
                    fill: parent
                    margins: 12
                }
                spacing: 10

                // Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "ClipDrop"
                        color: Theme.onSurface
                        font.pixelSize: 15
                        font.weight: Font.Bold
                    }

                    Rectangle {
                        radius: 6
                        color: Theme.surfaceContainerHigh
                        implicitWidth: countTxt.implicitWidth + 10
                        implicitHeight: 18

                        Text {
                            id: countTxt
                            anchors.centerIn: parent
                            text: ClipStore.items.length
                            color: Theme.primary
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Hover-show toggle
                    Rectangle {
                        radius: Theme.radiusPill
                        color: ClipStore.hoverShow ? Theme.primaryContainer : Theme.surfaceContainerHigh
                        implicitWidth: hoverTxt.implicitWidth + 10
                        implicitHeight: 24

                        Text {
                            id: hoverTxt
                            anchors.centerIn: parent
                            text: ClipStore.hoverShow ? "Hover: ON" : "Hover: OFF"
                            color: ClipStore.hoverShow ? Theme.onPrimaryContainer : Theme.onSurfaceVariant
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                ClipStore.hoverShow = !ClipStore.hoverShow;
                                ClipStore.showToast(ClipStore.hoverShow ? "Edge hover enabled" : "Edge hover disabled");
                            }
                        }
                    }

                    // Auto-capture toggle
                    Rectangle {
                        radius: Theme.radiusPill
                        color: ClipStore.autoCapture ? Theme.primaryContainer : Theme.surfaceContainerHigh
                        implicitWidth: autoTxt.implicitWidth + 10
                        implicitHeight: 24

                        Text {
                            id: autoTxt
                            anchors.centerIn: parent
                            text: ClipStore.autoCapture ? "Auto: ON" : "Auto: OFF"
                            color: ClipStore.autoCapture ? Theme.onPrimaryContainer : Theme.onSurfaceVariant
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ClipStore.autoCapture = !ClipStore.autoCapture
                        }
                    }

                    // Pin drawer toggle
                    Rectangle {
                        radius: Theme.radiusPill
                        color: win.pinnedOpen ? Theme.primaryContainer : Theme.surfaceContainerHigh
                        implicitWidth: 26
                        implicitHeight: 24

                        Text {
                            anchors.centerIn: parent
                            text: "📌"
                            font.pixelSize: 11
                            opacity: win.pinnedOpen ? 1.0 : 0.6
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.pinnedOpen = !win.pinnedOpen
                        }
                    }

                    // Clear unpinned
                    Rectangle {
                        radius: Theme.radiusPill
                        color: clearMouse.containsMouse ? Theme.errorContainer : Theme.surfaceContainerHigh
                        implicitWidth: 44
                        implicitHeight: 24

                        Text {
                            anchors.centerIn: parent
                            text: "Clear"
                            color: clearMouse.containsMouse ? Theme.onErrorContainer : Theme.onSurfaceVariant
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }

                        MouseArea {
                            id: clearMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ClipStore.clearUnpinned()
                        }
                    }

                    // Close button
                    Rectangle {
                        radius: Theme.radiusPill
                        color: closeMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                        implicitWidth: 24
                        implicitHeight: 24

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            color: Theme.onSurfaceVariant
                            font.pixelSize: 11
                        }

                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.close()
                        }
                    }
                }

                // Search box
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 32
                    radius: Theme.radiusPill
                    color: Theme.surfaceContainerLow
                    border.width: 1
                    border.color: searchInput.activeFocus ? Theme.primary : Theme.outlineVariant

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 10
                            rightMargin: 8
                        }
                        spacing: 6

                        TextInput {
                            id: searchInput
                            Layout.fillWidth: true
                            color: Theme.onSurface
                            font.pixelSize: 12
                            clip: true
                            text: ClipStore.searchQuery
                            onTextChanged: ClipStore.searchQuery = text
                            onActiveFocusChanged: win.searchFocused = activeFocus
                            Keys.onEscapePressed: {
                                searchInput.focus = false;
                                win.close();
                            }

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: "Search clips or files..."
                                color: Theme.alpha(Theme.onSurfaceVariant, 0.55)
                                font.pixelSize: 12
                                visible: searchInput.text.length === 0
                            }
                        }

                        Text {
                            visible: searchInput.text.length > 0
                            text: "✕"
                            color: Theme.onSurfaceVariant
                            font.pixelSize: 11
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    searchInput.text = "";
                                    searchInput.focus = false;
                                }
                            }
                        }
                    }
                }

                // Toast banner
                Rectangle {
                    Layout.fillWidth: true
                    visible: ClipStore.statusToast.length > 0
                    implicitHeight: 26
                    radius: Theme.radiusPill
                    color: Theme.primaryContainer

                    Text {
                        anchors.centerIn: parent
                        text: ClipStore.statusToast
                        color: Theme.onPrimaryContainer
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                }

                // Items list
                ListView {
                    id: listView
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 8
                    model: ClipStore.filteredItems

                    delegate: ClipCard {
                        required property var modelData
                        itemData: modelData
                        width: listView.width
                        onDragOutStarted: win.draggingOut = true
                        onDragOutFinished: {
                            win.draggingOut = false;
                            if (win.shouldAutoHide && !drawerHover.hovered) {
                                leaveTimer.restart();
                            }
                        }
                    }

                    // Empty state
                    Item {
                        anchors.fill: parent
                        visible: listView.count === 0

                        Column {
                            anchors.centerIn: parent
                            spacing: 6
                            width: parent.width - 32

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "Drop text or files here"
                                color: Theme.onSurface
                                font.pixelSize: 13
                                font.weight: Font.Medium
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                text: "Drag selected text or files to the right screen edge, or copy anything with Ctrl+C."
                                color: Theme.onSurfaceVariant
                                font.pixelSize: 11
                            }
                        }
                    }
                }
            }

            // Drag-over highlight overlay
            Rectangle {
                anchors.fill: parent
                topLeftRadius: Theme.radiusPanel
                bottomLeftRadius: Theme.radiusPanel
                topRightRadius: 0
                bottomRightRadius: 0
                color: Theme.alpha(Theme.primaryContainer, 0.35)
                border.width: 2
                border.color: Theme.primary
                visible: drawerDrop.containsDrag

                Rectangle {
                    anchors.centerIn: parent
                    radius: 12
                    color: Theme.surfaceContainerHighest
                    border.width: 1
                    border.color: Theme.primary
                    implicitWidth: dropHintTxt.implicitWidth + 28
                    implicitHeight: 40

                    Text {
                        id: dropHintTxt
                        anchors.centerIn: parent
                        text: "Release to add to ClipDrop"
                        color: Theme.primary
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                }
            }
        }
    }
}
