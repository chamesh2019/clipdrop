import QtQuick
import QtQuick.Layouts
import "../services"

Rectangle {
    id: card

    required property var itemData
    signal dragOutStarted()
    signal dragOutFinished()

    readonly property bool isFile: itemData.kind === "file"
    readonly property bool isPinned: !!itemData.pinned
    readonly property bool isHovered: cardMouse.containsMouse

    width: ListView.view ? ListView.view.width : 340
    implicitHeight: contentCol.implicitHeight + 20
    radius: Theme.radiusCard
    color: isHovered ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
    border.width: 1
    border.color: isPinned ? Theme.alpha(Theme.primary, 0.7) : (isHovered ? Theme.outlineVariant : Theme.alpha(Theme.outlineVariant, 0.45))

    Behavior on color { ColorAnimation { duration: 120 } }
    Behavior on border.color { ColorAnimation { duration: 120 } }

    // Invisible drag proxy for native Wayland Drag.Automatic
    Item {
        id: dragProxy
        width: 1
        height: 1
        Drag.active: cardMouse.drag.active
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction
        Drag.mimeData: card.isFile
            ? ({ "text/uri-list": (card.itemData.uri || "") + "\r\n", "text/plain": card.itemData.path || "" })
            : ({ "text/plain": card.itemData.text || "" })

        Drag.onDragStarted: card.dragOutStarted()
        Drag.onDragFinished: {
            dragProxy.x = 0;
            dragProxy.y = 0;
            card.dragOutFinished();
        }
    }

    MouseArea {
        id: cardMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton
        drag.target: dragProxy
        drag.threshold: 6

        onPressed: {
            card.grabToImage(function(result) {
                if (result && result.url) {
                    dragProxy.Drag.imageSource = result.url;
                }
            });
        }
        onReleased: {
            dragProxy.x = 0;
            dragProxy.y = 0;
        }
        onClicked: {
            if (card.isFile) {
                if (card.itemData.isTextFile) {
                    ClipStore.copyFileContents(card.itemData.path, card.itemData.name);
                } else {
                    ClipStore.copyFileUri(card.itemData.uri, card.itemData.name);
                }
            } else {
                ClipStore.copyText(card.itemData.text, "Copied snippet");
            }
        }
    }

    ColumnLayout {
        id: contentCol
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 10
        }
        spacing: 6

        // Top row: badge + title + pin/delete
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                radius: 6
                color: card.isFile ? Theme.primaryContainer : Theme.secondaryContainer
                implicitWidth: badgeTxt.implicitWidth + 10
                implicitHeight: 18

                Text {
                    id: badgeTxt
                    anchors.centerIn: parent
                    text: card.isFile
                        ? ((card.itemData.ext || "FILE").toUpperCase().slice(0, 6))
                        : (card.itemData.source === "clipboard" ? "CLIP" : "TEXT")
                    color: card.isFile ? Theme.onPrimaryContainer : Theme.onSecondaryContainer
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                }
            }

            Text {
                Layout.fillWidth: true
                text: card.itemData.title || (card.isFile ? "File" : "Snippet")
                color: Theme.onSurface
                font.pixelSize: 12
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            // Pin button
            Rectangle {
                implicitWidth: 22
                implicitHeight: 22
                radius: 6
                color: card.isPinned
                    ? Theme.alpha(Theme.primary, 0.22)
                    : (pinMouse.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : "transparent")

                Text {
                    anchors.centerIn: parent
                    text: card.isPinned ? "★" : "☆"
                    color: card.isPinned ? Theme.primary : Theme.onSurfaceVariant
                    font.pixelSize: 12
                }

                MouseArea {
                    id: pinMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        mouse.accepted = true;
                        ClipStore.togglePin(card.itemData.id);
                    }
                }
            }

            // Delete button
            Rectangle {
                implicitWidth: 22
                implicitHeight: 22
                radius: 6
                color: delMouse.containsMouse ? Theme.errorContainer : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: "✕"
                    color: delMouse.containsMouse ? Theme.onErrorContainer : Theme.onSurfaceVariant
                    font.pixelSize: 11
                }

                MouseArea {
                    id: delMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        mouse.accepted = true;
                        ClipStore.removeItem(card.itemData.id);
                    }
                }
            }
        }

        // Preview body
        Text {
            Layout.fillWidth: true
            visible: (card.itemData.preview || "").length > 0 || card.isFile
            text: (card.itemData.preview || "").length > 0
                ? card.itemData.preview
                : (card.itemData.path || "")
            color: Theme.onSurfaceVariant
            font.pixelSize: 11
            font.family: "monospace"
            wrapMode: Text.WrapAnywhere
            maximumLineCount: 4
            elide: Text.ElideRight
            lineHeight: 1.25
        }

        // Bottom metadata & quick-action row
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                Layout.fillWidth: true
                text: card.isFile
                    ? (card.itemData.path || "")
                    : ((card.itemData.lineCount || 1) + " lines · " + (card.itemData.charCount || 0) + " chars")
                color: Theme.alpha(Theme.onSurfaceVariant, 0.72)
                font.pixelSize: 10
                elide: Text.ElideMiddle
            }

            // Extra "Copy File" pill for text files (since card click copies contents)
            Rectangle {
                visible: card.isFile && !!card.itemData.isTextFile
                radius: 6
                color: copyUriMouse.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.16)
                implicitWidth: copyUriTxt.implicitWidth + 10
                implicitHeight: 20

                Text {
                    id: copyUriTxt
                    anchors.centerIn: parent
                    text: "Copy File"
                    color: copyUriMouse.containsMouse ? Theme.onPrimary : Theme.primary
                    font.pixelSize: 10
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: copyUriMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        mouse.accepted = true;
                        ClipStore.copyFileUri(card.itemData.uri, card.itemData.name);
                    }
                }
            }

            Text {
                text: "⠿ drag"
                color: Theme.alpha(Theme.onSurfaceVariant, 0.55)
                font.pixelSize: 10
            }
        }
    }
}
