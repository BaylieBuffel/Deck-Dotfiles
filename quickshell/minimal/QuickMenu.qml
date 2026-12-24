// Quick access menu, at the right end of the bar. Opened with SUPER+A, its bar button or
// `qs -c minimal ipc call quick toggle`.
// Tiles switch things on and off, a tile's arrow opens the full menu. Restart, shut down and
// log out need a second tap.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Wayland

PanelWindow {
    id: popup

    required property var theme
    required property var bar
    signal closeRequested()

    anchors { top: true; right: true }
    margins { top: 6; right: 6 }
    exclusiveZone: 0
    color: "transparent"
    implicitWidth: 340
    implicitHeight: content.implicitHeight + 24

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-quick"

    property string confirming: ""    // power button waiting for its second tap
    Timer { id: confirmTimeout; interval: 4000; onTriggered: popup.confirming = "" }
    onVisibleChanged: { confirming = ""; if (visible) keys.forceActiveFocus() }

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

    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wifiNetwork: wifi?.networks.values.find(n => n.connected) ?? null
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var btConnected: adapter?.devices?.values.filter(d => d.connected) ?? []
    readonly property var audio: Pipewire.defaultAudioSink?.audio ?? null

    readonly property var profiles: [PowerProfile.PowerSaver, PowerProfile.Balanced]
        .concat(PowerProfiles.hasPerformanceProfile ? [PowerProfile.Performance] : [])
    function nextProfile() {
        PowerProfiles.profile = profiles[(profiles.indexOf(PowerProfiles.profile) + 1) % profiles.length]
    }

    function power(name, command) {
        if (name !== "Sleep" && confirming !== name) { confirming = name; confirmTimeout.restart(); return }
        closeRequested()
        Quickshell.execDetached(command)
    }

    component Tile: Rectangle {
        id: tile
        property string icon
        property string title
        property string detail
        property bool on: false
        property bool more: false       // has an arrow that opens a full menu
        signal clicked()
        signal moreClicked()
        Layout.fillWidth: true
        Layout.preferredWidth: 1        // equal columns
        implicitHeight: 52
        radius: 0
        color: on ? popup.theme.accent : tileArea.containsMouse ? popup.theme.surface2 : popup.theme.surface
        readonly property color textColor: on ? popup.theme.bg : popup.theme.fg

        MouseArea {
            id: tileArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: tile.clicked()
        }

        RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 6 }
            spacing: 10
            Text {
                text: tile.icon
                color: tile.on ? popup.theme.bg : popup.theme.accent
                font { family: popup.theme.font; pixelSize: 18 }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    text: tile.title
                    color: tile.textColor
                    elide: Text.ElideRight
                    font { family: popup.theme.font; pixelSize: 12; bold: true }
                }
                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: tile.detail
                    textFormat: Text.PlainText
                    color: tile.textColor
                    opacity: 0.75
                    elide: Text.ElideRight
                    font { family: popup.theme.font; pixelSize: 10 }
                }
            }
            Text {
                visible: tile.more
                text: "󰅂"
                color: tile.textColor
                font { family: popup.theme.font; pixelSize: 18 }
                MouseArea {
                    anchors { fill: parent; margins: -10; leftMargin: -6 }
                    onClicked: tile.moreClicked()
                }
            }
        }
    }

    component SliderRow: RowLayout {
        id: sliderRow
        property string icon
        property alias value: level.value
        property alias muted: level.muted
        signal moved(real value)
        property bool more: false       // has an arrow that opens a full menu
        signal iconClicked()
        signal moreClicked()
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        spacing: 12
        Text {
            text: sliderRow.icon
            color: sliderRow.muted ? popup.theme.red : popup.theme.fg
            font { family: popup.theme.font; pixelSize: 17 }
            MouseArea { anchors { fill: parent; margins: -6 } onClicked: sliderRow.iconClicked() }
        }
        LevelSlider {
            id: level
            Layout.fillWidth: true
            theme: popup.theme
            onMoved: v => sliderRow.moved(v)
        }
        Text {
            Layout.preferredWidth: 34
            horizontalAlignment: Text.AlignRight
            text: Math.round(level.value * 100) + "%"
            color: popup.theme.fg
            font { family: popup.theme.font; pixelSize: 11 }
        }
        Text {
            opacity: sliderRow.more ? 1 : 0     // keeps the sliders the same length
            text: "󰅂"
            color: popup.theme.fg
            font { family: popup.theme.font; pixelSize: 18 }
            MouseArea {
                anchors { fill: parent; margins: -8 }
                enabled: sliderRow.more
                onClicked: sliderRow.moreClicked()
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 0
        color: popup.theme.bg
        border { width: 2; color: popup.theme.surface }

        ColumnLayout {
            id: content
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 12

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 8
                rowSpacing: 8

                Tile {
                    visible: !!popup.wifi
                    icon: Networking.wifiEnabled ? "󰤨" : "󰤭"
                    title: "Wi-Fi"
                    detail: !Networking.wifiEnabled ? "Off" : popup.wifiNetwork?.name ?? "Not connected"
                    on: Networking.wifiEnabled
                    more: true
                    // the on/off switch is in that menu too
                    onClicked: popup.theme.openPopup("wifi", popup.screen.name)
                    onMoreClicked: clicked()
                }
                Tile {
                    visible: !!popup.adapter
                    icon: popup.adapter?.enabled ? "󰂯" : "󰂲"
                    title: "Bluetooth"
                    detail: !popup.adapter?.enabled ? "Off" : popup.btConnected.length > 1 ? popup.btConnected.length + " devices"
                            : popup.btConnected[0]?.name ?? "On"
                    on: popup.adapter?.enabled ?? false
                    more: true
                    onClicked: popup.adapter.enabled = !popup.adapter.enabled
                    onMoreClicked: popup.theme.openPopup("bluetooth", popup.screen.name)
                }
                Tile {
                    readonly property int profile: PowerProfiles.profile
                    icon: profile === PowerProfile.PowerSaver ? "󰌪" : profile === PowerProfile.Performance ? "󰓅" : "󰾅"
                    title: "Power mode"
                    detail: profile === PowerProfile.PowerSaver ? "Power saver"
                            : profile === PowerProfile.Performance ? "Performance" : "Balanced"
                    onClicked: popup.nextProfile()
                }
                Tile {
                    icon: popup.theme.dnd ? "󰂛" : "󰂚"
                    title: "Do not disturb"
                    detail: popup.theme.dnd ? "On" : "Off"
                    on: popup.theme.dnd
                    onClicked: popup.theme.setDnd(!popup.theme.dnd)
                }
                Tile {
                    visible: popup.theme.nightLightAvailable
                    icon: "󰖔"
                    title: "Night light"
                    detail: popup.theme.nightLight ? "On" : "Off"
                    on: popup.theme.nightLight
                    onClicked: popup.theme.setNightLight(!popup.theme.nightLight)
                }
                Tile {
                    icon: "󰩭"
                    title: "Screenshot"
                    onClicked: popup.theme.openPopup("screenshot", popup.screen.name)
                }
                Tile {
                    icon: "󰸉"
                    title: "Wallpaper"
                    onClicked: popup.theme.openPopup("wallpaper", popup.screen.name)
                }
                Tile {
                    icon: "󰌌"
                    title: "Keyboard"
                    detail: popup.theme.keyboardScreen ? "On" : "Off"
                    on: popup.theme.keyboardScreen !== ""
                    onClicked: { popup.theme.toggleKeyboard(popup.screen.name); popup.closeRequested() }
                }
            }

            SliderRow {
                visible: popup.theme.brightnessMax > 0
                icon: popup.theme.brightnessIcon
                value: popup.theme.brightness / 100
                onMoved: v => popup.theme.setBrightness(v * 100)
            }
            SliderRow {
                visible: !!popup.audio
                icon: popup.audio?.muted ? "󰝟" : "󰕾"
                value: popup.audio?.volume ?? 0
                muted: popup.audio?.muted ?? false
                onMoved: v => popup.audio.volume = v
                more: true
                onMoreClicked: popup.theme.openPopup("audio", popup.screen.name)
                onIconClicked: popup.audio.muted = !popup.audio.muted
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: [
                        { name: "Sleep", icon: "󰒲", command: ["systemctl", "suspend"] },
                        { name: "Log out", icon: "󰍃", command: ["hyprctl", "dispatch", "hl.dsp.exit()"] },
                        { name: "Restart", icon: "󰜉", command: ["systemctl", "reboot"] },
                        { name: "Shut down", icon: "󰐥", command: ["systemctl", "poweroff"] },
                    ]

                    Rectangle {
                        id: powerButton
                        required property var modelData
                        readonly property bool asking: popup.confirming === modelData.name
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        implicitHeight: 48
                        radius: 0
                        color: asking ? popup.theme.red : powerArea.containsMouse ? popup.theme.surface2 : popup.theme.surface

                        Column {
                            anchors.centerIn: parent
                            spacing: 2
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: powerButton.modelData.icon
                                color: powerButton.asking ? popup.theme.bg : popup.theme.fg
                                font { family: popup.theme.font; pixelSize: 16 }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: powerButton.asking ? "Tap again" : powerButton.modelData.name
                                color: powerButton.asking ? popup.theme.bg : popup.theme.fg
                                font { family: popup.theme.font; pixelSize: 10 }
                            }
                        }
                        MouseArea {
                            id: powerArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: popup.power(powerButton.modelData.name, powerButton.modelData.command)
                        }
                    }
                }
            }
        }
    }
}
