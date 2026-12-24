// Bluetooth popup under the bar's Bluetooth icon (Quickshell.Bluetooth / BlueZ).
//   power switch       turn the adapter on/off
//   scan button        look for new devices (stops when the popup closes)
//   click a device     connect / disconnect; an unpaired device is paired, trusted and connected
// Pairing needs the `btagent` script (Dotfiles/scripts) running; shell.qml starts it.
//   󰅖 on a device      forget it (unpair)
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets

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
    WlrLayershell.namespace: "quickshell-bluetooth"

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool powered: adapter?.enabled ?? false

    // Paired/connected devices first, then the rest; nameless devices found by a scan are hidden
    readonly property var devices: {
        const all = adapter?.devices?.values ?? []
        return all.filter(d => d.paired || d.connected || (d.name && d.name !== d.address
                                                            && d.name.replace(/-/g, ":") !== d.address))
                  .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired)
                                  || a.name.localeCompare(b.name))
    }

    implicitWidth: 300
    implicitHeight: content.implicitHeight + 12

    onVisibleChanged: {
        if (visible) { keys.forceActiveFocus(); pairState = ({}) }
        else if (adapter?.discovering) adapter.discovering = false
    }

    HyprlandFocusGrab {
        active: popup.visible
        windows: [popup, popup.bar, popup.bar.keyboard]
        onCleared: popup.closeRequested()
    }

    // Pairing started from the menu, by address: "pending" until it ends, "failed" if it didn't pair
    property var pairState: ({})
    function setPairState(address, state) {
        const s = Object.assign({}, pairState)
        if (state) s[address] = state; else delete s[address]
        pairState = s
    }

    function activate(dev) {
        if (dev.connected) dev.disconnect()
        else if (dev.paired) dev.connect()
        else {
            setPairState(dev.address, "pending")
            if (adapter.discovering) adapter.discovering = false   // scanning makes pairing flaky
            dev.trusted = true   // lets the agent authorise its services
            dev.pair()
        }
    }

    // Follows every device (the list above is rebuilt on each change, so it can't hold state):
    // connects a device once the pairing we started succeeds, and notes failures.
    Instantiator {
        model: popup.adapter?.devices ?? null
        delegate: Connections {
            required property BluetoothDevice modelData
            target: modelData
            function onPairingChanged() {
                const d = modelData
                if (d.pairing || popup.pairState[d.address] !== "pending") return
                if (d.paired) {
                    popup.setPairState(d.address, null)
                    if (!d.connected) d.connect()
                } else {
                    popup.setPairState(d.address, "failed")
                }
            }
        }
    }

    function statusText(dev) {
        if (dev.pairing) return "Pairing…"
        if (!dev.paired && pairState[dev.address] === "failed")
            return "Pairing failed — put it in pairing mode and retry"
        switch (dev.state) {
        case BluetoothDeviceState.Connecting: return "Connecting…"
        case BluetoothDeviceState.Disconnecting: return "Disconnecting…"
        case BluetoothDeviceState.Connected:
            return dev.batteryAvailable ? "Connected · " + Math.round(dev.battery * 100) + "%" : "Connected"
        }
        return dev.paired ? "Paired" : "New device"
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: popup.closeRequested()
    }

    Rectangle {
        anchors.fill: parent
        radius: 0
        color: popup.theme.bg
        border { width: 2; color: popup.theme.surface }

        ColumnLayout {
            id: content
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
            spacing: 2

            // Header: title, scan, power switch
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.rightMargin: 6
                implicitHeight: 34
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: !popup.adapter ? "No Bluetooth adapter" : "Bluetooth"
                    color: popup.theme.fg
                    font { family: popup.theme.font; pixelSize: 13; bold: true }
                }

                // Scan
                Rectangle {
                    visible: popup.powered
                    implicitWidth: 26; implicitHeight: 26; radius: 0
                    color: popup.adapter?.discovering ? popup.theme.accent
                           : scanArea.containsMouse ? popup.theme.surface : "transparent"

                    Text {
                        id: scanIcon
                        anchors.centerIn: parent
                        text: "󰑐"
                        color: popup.adapter?.discovering ? popup.theme.bg : popup.theme.fg
                        font { family: popup.theme.font; pixelSize: 14 }
                        RotationAnimation on rotation {
                            running: popup.visible && (popup.adapter?.discovering ?? false)
                            from: 0; to: 360; duration: 1200; loops: Animation.Infinite
                            onRunningChanged: if (!running) scanIcon.rotation = 0
                        }
                    }

                    MouseArea {
                        id: scanArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: popup.adapter.discovering = !popup.adapter.discovering
                    }
                }

                // Power switch
                Rectangle {
                    visible: !!popup.adapter
                    implicitWidth: 38; implicitHeight: 20; radius: 0
                    color: popup.powered ? popup.theme.accent : popup.theme.surface2

                    Rectangle {
                        width: 14; height: 14; radius: 0
                        anchors.verticalCenter: parent.verticalCenter
                        x: popup.powered ? parent.width - width - 3 : 3
                        color: popup.powered ? popup.theme.bg : popup.theme.fg
                        Behavior on x { NumberAnimation { duration: 120 } }
                    }

                    MouseArea {
                        anchors { fill: parent; margins: -4 }
                        onClicked: popup.adapter.enabled = !popup.adapter.enabled
                    }
                }
            }

            Rectangle {
                visible: popup.powered
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                implicitHeight: 1
                color: popup.theme.surface
            }

            // Devices
            Repeater {
                model: popup.powered ? popup.devices : []

                Rectangle {
                    id: entry
                    required property BluetoothDevice modelData
                    readonly property bool busy: modelData.pairing
                        || modelData.state === BluetoothDeviceState.Connecting
                        || modelData.state === BluetoothDeviceState.Disconnecting
                    Layout.fillWidth: true
                    implicitHeight: 40
                    radius: 0
                    color: area.containsMouse ? popup.theme.surface : "transparent"

                    RowLayout {
                        anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                        spacing: 10

                        IconImage {
                            implicitSize: 18
                            source: Quickshell.iconPath(entry.modelData.icon || "bluetooth", "bluetooth")
                            opacity: entry.modelData.connected ? 1 : 0.6
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                Layout.fillWidth: true
                                text: entry.modelData.name || entry.modelData.address
                                color: entry.modelData.connected ? popup.theme.accent : popup.theme.fg
                                elide: Text.ElideRight
                                font { family: popup.theme.font; pixelSize: 12; bold: entry.modelData.connected }
                            }
                            Text {
                                text: popup.statusText(entry.modelData)
                                color: popup.theme.dim
                                font { family: popup.theme.font; pixelSize: 10 }
                            }
                        }

                        // Forget (paired devices only)
                        Text {
                            visible: entry.modelData.paired && !entry.busy
                            text: "󰅖"
                            color: forgetArea.containsMouse ? popup.theme.red : popup.theme.dim
                            font { family: popup.theme.font; pixelSize: 14 }

                            MouseArea {
                                id: forgetArea
                                anchors { fill: parent; margins: -6 }
                                hoverEnabled: true
                                onClicked: entry.modelData.forget()
                            }
                        }
                    }

                    MouseArea {
                        id: area
                        anchors.fill: parent
                        z: -1
                        hoverEnabled: true
                        enabled: !entry.busy
                        onClicked: popup.activate(entry.modelData)
                    }
                }
            }

            Text {
                visible: popup.powered && popup.devices.length === 0
                Layout.fillWidth: true
                Layout.margins: 10
                horizontalAlignment: Text.AlignHCenter
                text: popup.adapter?.discovering ? "Searching…" : "No devices — press 󰑐 to scan"
                color: popup.theme.dim
                font { family: popup.theme.font; pixelSize: 12 }
            }

            Item { implicitHeight: 2 }
        }
    }
}
