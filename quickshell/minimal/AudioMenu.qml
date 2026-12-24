// Audio popup under the bar's volume: pick the output and input device, set their volume.
//   click a device     make it the default output / input
//   slider             volume of the current default (drag or scroll)
//   icon by a slider   mute / unmute
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Wayland

PanelWindow {
    id: popup

    required property var theme   // the ShellRoot, for colours/font
    required property var bar     // the bar window this menu hangs from
    required property Item button // the bar button it opens from (its right edge lines up with it)
    signal closeRequested()

    // A layer-shell panel (like the start/clipboard menus) rather than a PopupWindow: Hyprland
    // doesn't deliver clicks to popups of the bar. Pinned top-right, under the button.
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

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-audio"

    readonly property var devices: Pipewire.nodes.values.filter(n => n.audio && !n.isStream)
    readonly property var sinks: devices.filter(n => n.isSink)
    readonly property var sources: devices.filter(n => !n.isSink)

    // keep every listed device's volume/mute live while the menu is open
    PwObjectTracker { objects: popup.visible ? popup.devices : [] }

    implicitWidth: 320
    implicitHeight: content.implicitHeight + 12

    onVisibleChanged: if (visible) keys.forceActiveFocus()

    HyprlandFocusGrab {
        active: popup.visible
        windows: [popup, popup.bar, popup.bar.keyboard]
        onCleared: popup.closeRequested()
    }

    function label(node) { return node.description || node.nickname || node.name }

    function icon(node) {
        const name = (node.name + " " + label(node)).toLowerCase()
        if (!node.isSink) return name.includes("bluez") || name.includes("headset") ? "󰋎" : "󰍬"
        if (name.includes("bluez") || name.includes("headset")) return "󰋋"
        if (name.includes("headphone")) return "󰋋"
        if (name.includes("hdmi") || name.includes("displayport")) return "󰡁"
        return "󰓃"
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: popup.closeRequested()
    }

    // One "Output"/"Input" block: heading, volume slider for the default, device list
    component Section: ColumnLayout {
        id: section
        required property string title
        required property var nodes
        required property var current          // the default node
        required property bool output
        Layout.fillWidth: true
        spacing: 2

        Text {
            Layout.leftMargin: 10
            Layout.topMargin: 4
            text: section.title
            color: popup.theme.dim
            font { family: popup.theme.font; pixelSize: 11; bold: true }
        }

        // Volume of the current default
        RowLayout {
            visible: !!section.current?.audio
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            implicitHeight: 30
            spacing: 10

            readonly property var audio: section.current?.audio ?? null

            Text {
                id: muteIcon
                readonly property bool muted: parent.audio?.muted ?? false
                text: section.output ? (muted ? "󰝟" : "󰕾") : (muted ? "󰍭" : "󰍬")
                color: muted ? popup.theme.red : muteArea.containsMouse ? popup.theme.accent : popup.theme.fg
                font { family: popup.theme.font; pixelSize: 15 }
                MouseArea {
                    id: muteArea
                    anchors { fill: parent; margins: -6 }
                    hoverEnabled: true
                    onClicked: parent.parent.audio.muted = !parent.parent.audio.muted
                }
            }

            // Slider (0–100%)
            Item {
                id: slider
                Layout.fillWidth: true
                implicitHeight: 20
                readonly property var audio: parent.audio
                readonly property real value: Math.max(0, Math.min(1, audio?.volume ?? 0))

                Rectangle {
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                    height: 6; radius: 0
                    color: popup.theme.surface
                    Rectangle {
                        width: parent.width * slider.value
                        height: parent.height; radius: 0
                        color: slider.audio?.muted ? popup.theme.dim : popup.theme.accent
                    }
                }
                Rectangle {
                    width: 14; height: 14; radius: 0
                    anchors.verticalCenter: parent.verticalCenter
                    x: (slider.width - width) * slider.value
                    color: popup.theme.fg
                }

                MouseArea {
                    anchors { fill: parent; topMargin: -6; bottomMargin: -6 }
                    function set(x) { slider.audio.volume = Math.max(0, Math.min(1, x / slider.width)) }
                    onPressed: mouse => set(mouse.x)
                    onPositionChanged: mouse => { if (pressed) set(mouse.x) }
                    onWheel: wheel => slider.audio.volume = Math.max(0, Math.min(1,
                                 slider.audio.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05)))
                }
            }

            Text {
                Layout.preferredWidth: 34
                horizontalAlignment: Text.AlignRight
                text: Math.round(slider.value * 100) + "%"
                color: popup.theme.fg
                font { family: popup.theme.font; pixelSize: 11 }
            }
        }

        // Devices
        Repeater {
            model: section.nodes

            Rectangle {
                id: entry
                required property PwNode modelData
                readonly property bool isDefault: modelData === section.current
                Layout.fillWidth: true
                implicitHeight: 32
                radius: 0
                color: area.containsMouse ? popup.theme.surface : "transparent"

                RowLayout {
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    spacing: 10

                    Text {
                        text: popup.icon(entry.modelData)
                        color: entry.isDefault ? popup.theme.accent : popup.theme.dim
                        font { family: popup.theme.font; pixelSize: 15 }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: popup.label(entry.modelData)
                        color: entry.isDefault ? popup.theme.accent : popup.theme.fg
                        elide: Text.ElideRight
                        font { family: popup.theme.font; pixelSize: 12; bold: entry.isDefault }
                    }
                    Text {
                        visible: entry.isDefault
                        text: "󰄬"
                        color: popup.theme.accent
                        font { family: popup.theme.font; pixelSize: 14 }
                    }
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        if (section.output) Pipewire.preferredDefaultAudioSink = entry.modelData
                        else Pipewire.preferredDefaultAudioSource = entry.modelData
                    }
                }
            }
        }

        Text {
            visible: section.nodes.length === 0
            Layout.leftMargin: 10
            text: "None found"
            color: popup.theme.dim
            font { family: popup.theme.font; pixelSize: 12 }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 0
        color: popup.theme.bg
        border { width: 2; color: popup.theme.surface }

        ColumnLayout {
            id: content
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
            spacing: 6

            Section {
                title: "OUTPUT"
                nodes: popup.sinks
                current: Pipewire.defaultAudioSink
                output: true
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                implicitHeight: 1
                color: popup.theme.surface
            }

            Section {
                title: "INPUT"
                nodes: popup.sources
                current: Pipewire.defaultAudioSource
                output: false
            }

            Item { implicitHeight: 2 }
        }
    }
}
