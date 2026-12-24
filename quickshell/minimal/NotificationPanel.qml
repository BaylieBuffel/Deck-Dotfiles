// Notification history, under the bar's bell. Opened with SUPER+N, a click on the bell or
// `qs -c minimal ipc call notifications toggle`.
//   bell switch   do not disturb: no popups except urgent ones, everything still lands here
//   broom         dismiss everything
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

PanelWindow {
    id: popup

    required property var theme
    required property var bar
    required property Item button
    property var notifications: []    // newest first
    signal closeRequested()

    anchors { top: true; right: true }
    margins {
        top: 6
        // mapToItem isn't reactive: name the geometry it depends on so this updates
        right: {
            button.x; button.width; button.parent.x; button.parent.width; bar.width
            return Math.max(6, bar.width - button.mapToItem(null, button.width, 0).x)
        }
    }
    exclusiveZone: 0
    color: "transparent"
    implicitWidth: 380
    implicitHeight: Math.min(header.implicitHeight + 34 + (list.count ? list.contentHeight : 90),
                             (screen?.height ?? 800) - 60)

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-notification-panel"

    onVisibleChanged: if (visible) { keys.forceActiveFocus(); list.positionViewAtBeginning() }

    HyprlandFocusGrab {
        active: popup.visible
        windows: [popup, popup.bar, popup.bar.keyboard]
        onCleared: popup.closeRequested()
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: popup.closeRequested()
    }

    component HeaderButton: Rectangle {
        id: hb
        property string icon
        property bool on: false
        property color iconColor: popup.theme.fg
        signal clicked()
        implicitWidth: 34; implicitHeight: 34
        radius: 0
        color: on ? popup.theme.accent : hbArea.containsMouse ? popup.theme.surface2 : popup.theme.surface
        Text {
            anchors.centerIn: parent
            text: hb.icon
            color: hb.on ? popup.theme.bg : hb.iconColor
            font { family: popup.theme.font; pixelSize: 16 }
        }
        MouseArea {
            id: hbArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: hb.clicked()
        }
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
                id: header
                Layout.fillWidth: true
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        Layout.fillWidth: true
                        text: "Notifications"
                        color: popup.theme.fg
                        font { family: popup.theme.font; pixelSize: 14; bold: true }
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: popup.theme.dnd
                        text: "Do not disturb is on"
                        color: popup.theme.accent
                        font { family: popup.theme.font; pixelSize: 10 }
                    }
                }
                HeaderButton {
                    icon: popup.theme.dnd ? "󰂛" : "󰂚"
                    on: popup.theme.dnd
                    onClicked: popup.theme.setDnd(!popup.theme.dnd)
                }
                HeaderButton {
                    visible: list.count > 0
                    icon: "󰃢"
                    iconColor: popup.theme.red
                    onClicked: popup.theme.clearNotifications()
                }
            }

            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                boundsBehavior: Flickable.StopAtBounds
                model: ScriptModel { values: popup.notifications }

                delegate: NotificationCard {
                    required property var modelData
                    width: ListView.view.width
                    height: implicitHeight
                    theme: popup.theme
                    notif: modelData
                    bodyLines: 8
                    onClicked: if (defaultAction) popup.closeRequested()
                }

                Text {
                    anchors.centerIn: parent
                    visible: list.count === 0
                    text: "No notifications"
                    color: popup.theme.dim
                    font { family: popup.theme.font; pixelSize: 13 }
                }
            }
        }
    }
}
