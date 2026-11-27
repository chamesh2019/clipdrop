import QtQuick
import Quickshell
import Quickshell.Io
import "components"
import "services"

ShellRoot {
    id: root

    ClipDropWindow {
        id: clipWindow
    }

    IpcHandler {
        target: "clipdrop"

        function toggle(): void {
            clipWindow.toggle();
        }
        function open(): void {
            clipWindow.openFromButton();
        }
        function close(): void {
            clipWindow.close();
        }
    }
}
