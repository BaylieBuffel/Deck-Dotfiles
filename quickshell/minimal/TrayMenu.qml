// Themed menu for a system tray icon (replaces the unthemed Qt platform menu).
// Submenus open in place with a "back" row at the top.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets

// A layer-shell panel rather than a PopupWindow: Hyprland doesn't deliver clicks to popups of
// the bar, so a PopupWindow menu shows up but can't be clicked.
PanelWindow {
    id: popup

    required property var theme   // the ShellRoot, for colours/font
    required property var bar     // the bar window this menu hangs from
    property var trayItem: null   // SystemTrayItem whose menu is shown
    property real anchorX: 0      // x of the tray icon inside the bar
    property real anchorWidth: 0
    signal closeRequested()

    // Opened submenus; the last one is shown. Empty = the item's root menu.
    property var stack: []
    readonly property var currentMenu: stack.length ? stack[stack.length - 1] : trayItem?.menu ?? null

    // Pinned under the bar, lined up with the tray icon but kept on screen
    anchors { top: true; left: true }
    margins {
        top: 6
        left: Math.max(6, Math.min(popup.anchorX, popup.bar.width - popup.implicitWidth - 6))
    }
    exclusiveZone: 0
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-tray"

    implicitWidth: Math.max(200, Math.min(340, list.implicitWidth + 12))
    implicitHeight: list.implicitHeight + 12

    onVisibleChanged: { stack = []; if (visible) keys.forceActiveFocus() }
    onTrayItemChanged: stack = []

    HyprlandFocusGrab {
        active: popup.visible
        windows: [popup, popup.bar, popup.bar.keyboard]
        onCleared: popup.closeRequested()
    }

    QsMenuOpener {
        id: opener
        menu: popup.currentMenu
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: {
            if (popup.stack.length) popup.stack = popup.stack.slice(0, -1)
            else popup.closeRequested()
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 0
        color: popup.theme.bg
        border { width: 2; color: popup.theme.surface }

        ColumnLayout {
            id: list
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
            spacing: 2

            // Back row inside a submenu
            Rectangle {
                visible: popup.stack.length > 0
                Layout.fillWidth: true
                implicitHeight: 30
                implicitWidth: backRow.implicitWidth + 20
                radius: 0
                color: backArea.containsMouse ? popup.theme.surface : "transparent"

                RowLayout {
                    id: backRow
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    spacing: 8
                    Text {
                        text: "󰁍"
                        color: popup.theme.accent
                        font { family: popup.theme.font; pixelSize: 13 }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: popup.currentMenu?.text || "Back"
                        color: popup.theme.dim
                        elide: Text.ElideRight
                        font { family: popup.theme.font; pixelSize: 12; bold: true }
                    }
                }

                MouseArea {
                    id: backArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: popup.stack = popup.stack.slice(0, -1)
                }
            }

            Repeater {
                model: opener.children

                Item {
                    id: entry
                    required property QsMenuEntry modelData
                    Layout.fillWidth: true
                    implicitHeight: modelData.isSeparator ? 9 : 30
                    implicitWidth: modelData.isSeparator ? 0 : row.implicitWidth + 20

                    // Separator
                    Rectangle {
                        visible: entry.modelData.isSeparator
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
                                  leftMargin: 8; rightMargin: 8 }
                        height: 1
                        color: popup.theme.surface
                    }

                    Rectangle {
                        visible: !entry.modelData.isSeparator
                        anchors.fill: parent
                        radius: 0
                        color: area.containsMouse && entry.modelData.enabled ? popup.theme.surface : "transparent"

                        RowLayout {
                            id: row
                            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                            spacing: 8

                            // checkbox / radio state
                            Text {
                                visible: entry.modelData.buttonType !== QsMenuButtonType.None
                                readonly property bool on: entry.modelData.checkState === Qt.Checked
                                text: entry.modelData.buttonType === QsMenuButtonType.RadioButton
                                      ? (on ? "󰐾" : "󰄯") : (on ? "󰄵" : "󰄱")
                                color: on ? popup.theme.accent : popup.theme.dim
                                font { family: popup.theme.font; pixelSize: 14 }
                            }

                            IconImage {
                                visible: entry.modelData.icon !== ""
                                implicitSize: 16
                                source: entry.modelData.icon
                            }

                            Text {
                                Layout.fillWidth: true
                                text: entry.modelData.text.replace(/_(?!_)/g, "")   // strip mnemonic underscores
                                color: entry.modelData.enabled ? popup.theme.fg : popup.theme.dim
                                elide: Text.ElideRight
                                font { family: popup.theme.font; pixelSize: 12 }
                            }

                            Text {
                                visible: entry.modelData.hasChildren
                                text: "󰅂"
                                color: popup.theme.dim
                                font { family: popup.theme.font; pixelSize: 13 }
                            }
                        }

                        MouseArea {
                            id: area
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: entry.modelData.enabled
                            onClicked: {
                                if (entry.modelData.hasChildren) {
                                    popup.stack = [...popup.stack, entry.modelData]
                                } else {
                                    entry.modelData.triggered()
                                    popup.closeRequested()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
