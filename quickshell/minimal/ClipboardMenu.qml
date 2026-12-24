// Clipboard history picker (cliphist). Replaces `cliphist list | fuzzel --dmenu`.
// Opened with SUPER+SHIFT+V or `qs -c minimal ipc call clipboard toggle`.
//   Enter / click   copy the entry
//   Shift+Delete    remove the entry from history
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: popup

    required property var theme
    required property var bar
    signal closeRequested()

    anchors.top: true            // only top anchored: centred horizontally
    margins.top: 6
    implicitWidth: 480
    implicitHeight: Math.min(500, theme.popupRoom(screen))
    exclusiveZone: 0
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-clipboard"

    HyprlandFocusGrab {
        active: popup.visible
        windows: [popup, popup.bar, popup.bar.keyboard]
        onCleared: popup.closeRequested()
    }

    // Raw `cliphist list` lines: "<id>\t<preview>"
    property var entries: []

    onVisibleChanged: if (visible) {
        search.text = ""
        list.currentIndex = 0
        search.forceActiveFocus()
        reload()
    }

    function reload() { lister.running = true }

    Process {
        id: lister
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: popup.entries = text.split("\n").filter(l => l.includes("\t"))
        }
    }

    readonly property var shown: {
        const q = search.text.trim().toLowerCase()
        return q ? entries.filter(l => preview(l).toLowerCase().includes(q)) : entries
    }

    function preview(line) { return line.slice(line.indexOf("\t") + 1) }

    // The line is passed as an argument ($1), never pasted into the shell script
    function copy(line) {
        if (!line) return
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" | cliphist decode | wl-copy', "sh", line])
        closeRequested()
    }

    function remove(line) {
        if (!line) return
        entries = entries.filter(l => l !== line)   // drop it right away in the UI
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" | cliphist delete', "sh", line])
    }

    function wipe() {
        entries = []
        Quickshell.execDetached(["cliphist", "wipe"])
    }

    Rectangle {
        anchors.fill: parent
        radius: 0
        color: popup.theme.bg
        border { width: 2; color: popup.theme.surface }

        ColumnLayout {
            anchors { fill: parent; margins: 12 }
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                // Search box
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: 0
                    color: popup.theme.surface
                    border { width: 1; color: search.activeFocus ? popup.theme.accent : "transparent" }

                    Text {
                        id: searchIcon
                        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                        text: "󰅌"
                        color: popup.theme.dim
                        font { family: popup.theme.font; pixelSize: 16 }
                    }

                    TextInput {
                        id: search
                        anchors { left: searchIcon.right; right: parent.right; leftMargin: 10; rightMargin: 12
                                  verticalCenter: parent.verticalCenter }
                        color: popup.theme.fg
                        selectionColor: popup.theme.accent
                        font { family: popup.theme.font; pixelSize: 14 }
                        clip: true
                        onTextChanged: list.currentIndex = 0

                        Text {
                            visible: !search.text
                            text: "Search clipboard…"
                            color: popup.theme.dim
                            font: search.font
                        }

                        Keys.onEscapePressed: popup.closeRequested()
                        Keys.onReturnPressed: popup.copy(popup.shown[list.currentIndex])
                        Keys.onEnterPressed: popup.copy(popup.shown[list.currentIndex])
                        Keys.onDownPressed: list.incrementCurrentIndex()
                        Keys.onUpPressed: list.decrementCurrentIndex()
                        Keys.onDeletePressed: event => {
                            if (event.modifiers & Qt.ShiftModifier) popup.remove(popup.shown[list.currentIndex])
                            else event.accepted = false   // normal Delete still edits the search text
                        }
                    }
                }

                // Clear all
                Rectangle {
                    implicitWidth: 38
                    implicitHeight: 38
                    radius: 0
                    color: wipeArea.containsMouse ? popup.theme.surface2 : popup.theme.surface

                    Text {
                        anchors.centerIn: parent
                        text: "󰃢"
                        color: popup.theme.red
                        font { family: popup.theme.font; pixelSize: 16 }
                    }

                    MouseArea {
                        id: wipeArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: popup.wipe()
                    }
                }
            }

            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: popup.shown
                highlightMoveDuration: 0
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: row
                    required property string modelData
                    required property int index
                    readonly property string text: popup.preview(modelData)
                    readonly property bool binary: text.startsWith("[[ binary data")

                    width: ListView.view.width
                    height: 40
                    radius: 0
                    color: ListView.isCurrentItem ? popup.theme.surface : "transparent"

                    RowLayout {
                        anchors { fill: parent; leftMargin: 10; rightMargin: 6 }
                        spacing: 10

                        Text {
                            text: row.binary ? "󰋩" : "󰦨"
                            color: popup.theme.dim
                            font { family: popup.theme.font; pixelSize: 15 }
                        }

                        Text {
                            Layout.fillWidth: true
                            // "[[ binary data 12 KiB png 100x100 ]]" -> "Image · 12 KiB png 100x100"
                            text: row.binary ? "Image · " + row.text.replace(/^\[\[ binary data |\s*\]\]$/g, "")
                                             : row.text.replace(/\s+/g, " ")
                            color: popup.theme.fg
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            font { family: popup.theme.font; pixelSize: 13 }
                        }

                        // Delete button (shown on the hovered/selected row; easy to tap on the Deck)
                        Text {
                            visible: row.ListView.isCurrentItem
                            text: "󰅖"
                            color: delArea.containsMouse ? popup.theme.red : popup.theme.dim
                            font { family: popup.theme.font; pixelSize: 15 }

                            MouseArea {
                                id: delArea
                                anchors { fill: parent; margins: -8 }
                                hoverEnabled: true
                                onClicked: popup.remove(row.modelData)
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        z: -1
                        hoverEnabled: true
                        onEntered: list.currentIndex = row.index
                        onClicked: popup.copy(row.modelData)
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: list.count === 0
                    text: lister.running ? "Loading…" : "Clipboard history is empty"
                    color: popup.theme.dim
                    font { family: popup.theme.font; pixelSize: 13 }
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "Enter copy  ·  Shift+Del remove  ·  Esc close"
                color: popup.theme.dim
                font { family: popup.theme.font; pixelSize: 10 }
            }
        }
    }
}
