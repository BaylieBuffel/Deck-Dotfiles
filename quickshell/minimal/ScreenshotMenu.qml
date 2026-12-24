// Screenshot chooser, for when there is no Print key (the Deck itself).
// Opened with SUPER+SHIFT+S or `qs -c minimal ipc call screenshot toggle`.
// scripts/screenshot takes the picture, saves and copies it, and sends the notification.
//   R / W / S   region, window, whole screen        D   3 second delay
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

PanelWindow {
    id: popup

    required property var theme
    required property var bar
    property bool delayed: false
    signal closeRequested()

    anchors.top: true            // only top anchored: centred horizontally
    margins.top: 6
    exclusiveZone: 0
    color: "transparent"
    implicitWidth: row.implicitWidth + 24
    implicitHeight: row.implicitHeight + 24

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-screenshot"   // rules.lua: no fade-out, so it isn't in the picture

    onVisibleChanged: if (visible) { delayed = false; keys.forceActiveFocus() }

    HyprlandFocusGrab {
        active: popup.visible
        windows: [popup, popup.bar, popup.bar.keyboard]
        onCleared: popup.closeRequested()
    }

    function take(mode) {
        closeRequested()
        Quickshell.execDetached([theme.home + "/.local/bin/screenshot", mode, delayed ? "3" : "0.2"])
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: popup.closeRequested()
        Keys.onPressed: event => {
            if (event.key === Qt.Key_R) popup.take("region")
            else if (event.key === Qt.Key_W) popup.take("window")
            else if (event.key === Qt.Key_S) popup.take("screen")
            else if (event.key === Qt.Key_D) popup.delayed = !popup.delayed
        }
    }

    component Choice: Rectangle {
        id: choice
        property string icon
        property string label
        property bool on: false
        signal clicked()
        implicitWidth: 92; implicitHeight: 72
        radius: 0
        color: on ? popup.theme.accent : area.containsMouse ? popup.theme.surface2 : popup.theme.surface

        Column {
            anchors.centerIn: parent
            spacing: 6
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: choice.icon
                color: choice.on ? popup.theme.bg : popup.theme.accent
                font { family: popup.theme.font; pixelSize: 24 }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: choice.label
                color: choice.on ? popup.theme.bg : popup.theme.fg
                font { family: popup.theme.font; pixelSize: 11 }
            }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            onClicked: choice.clicked()
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 0
        color: popup.theme.bg
        border { width: 2; color: popup.theme.surface }

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 8

            Choice { icon: "󰩭"; label: "Region"; onClicked: popup.take("region") }
            Choice { icon: "󰖯"; label: "Window"; onClicked: popup.take("window") }
            Choice { icon: "󰍹"; label: "Screen"; onClicked: popup.take("screen") }
            Choice { icon: "󰔝"; label: "3 s delay"; on: popup.delayed; onClicked: popup.delayed = !popup.delayed }
        }
    }
}
