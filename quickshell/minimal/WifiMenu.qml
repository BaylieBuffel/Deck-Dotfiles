// Wi-Fi networks, opened from the Wi-Fi tile in the quick access menu or with
// `qs -c minimal ipc call wifi toggle`. Uses Quickshell.Networking (NetworkManager).
//   power switch        turn Wi-Fi on/off
//   click a network     connect; asks for the password if there is no saved one or it is refused
//   󰅖 on a network      forget it and its password (needs a second tap)
// Looks for networks as long as it is open.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Wayland

PanelWindow {
    id: popup

    required property var theme
    required property var bar
    required property Item button // the bar button it lines up with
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
    implicitWidth: 320
    implicitHeight: content.implicitHeight + 12

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-wifi"

    readonly property bool powered: Networking.wifiEnabled
    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null

    // In range only. Sorted by whole signal bars, so small changes don't move rows under your finger.
    readonly property var networks: (wifi?.networks.values ?? [])
        .filter(n => n.name && (n.connected || n.signalStrength > 0))
        .sort((a, b) => (b.connected - a.connected) || (b.known - a.known)
                        || bars(b) - bars(a) || a.name.localeCompare(b.name))
    function bars(n) { return Math.min(4, Math.ceil(n.signalStrength * 4)) }

    property string asking: ""        // network whose password field is open
    property string forgetting: ""    // network whose 󰅖 waits for its second tap
    property var errors: ({})         // network name -> why connecting failed
    property var added: ({})          // networks this menu is connecting to for the first time

    function put(map, name, value) {
        const m = Object.assign({}, map)
        if (value) m[name] = value; else delete m[name]
        return m
    }

    Timer { id: forgetTimeout; interval: 4000; onTriggered: popup.forgetting = "" }

    onVisibleChanged: {
        asking = ""; forgetting = ""; errors = ({})
        if (visible) keys.forceActiveFocus()
    }
    // Scanning only while open: it costs battery
    Binding {
        target: popup.wifi
        when: !!popup.wifi
        property: "scannerEnabled"
        value: popup.visible && popup.powered
    }

    HyprlandFocusGrab {
        // Off while typing a password: a tap on Steam's on-screen keyboard counts as an outside click
        active: popup.visible && popup.asking === ""
        windows: [popup, popup.bar, popup.bar.keyboard]
        onCleared: popup.closeRequested()
    }

    function usesPassword(n) {
        return [WifiSecurityType.WpaPsk, WifiSecurityType.Wpa2Psk, WifiSecurityType.Sae].includes(n.security)
    }
    function isOpen(n) { return n.security === WifiSecurityType.Open || n.security === WifiSecurityType.Owe }

    function stopAsking() { asking = ""; keys.forceActiveFocus() }

    function activate(n) {
        if (n.connected || n.stateChanging) return
        errors = put(errors, n.name, "")
        if (asking === n.name) { stopAsking(); return }
        if (asking) stopAsking()
        if (n.known) n.connect()
        else if (isOpen(n)) { added = put(added, n.name, true); n.connect() }
        else if (usesPassword(n)) asking = n.name
        else errors = put(errors, n.name, "This type of network isn't supported here")
    }

    function submit(n, password) {
        if (password.length < 8) { errors = put(errors, n.name, "Passwords have at least 8 characters"); return }
        errors = put(errors, n.name, "")
        if (!n.known) added = put(added, n.name, true)
        stopAsking()
        n.connectWithPsk(password)
    }

    function forget(n) {
        if (forgetting !== n.name) { forgetting = n.name; forgetTimeout.restart(); return }
        forgetting = ""
        n.forget()
    }

    function failed(n, reason) {
        if (reason === ConnectionFailReason.WifiNetworkLost) errors = put(errors, n.name, "Network not found")
        else if (usesPassword(n)) {
            errors = put(errors, n.name, "Couldn't connect, check the password")
            if (visible && !asking) asking = n.name
        } else errors = put(errors, n.name, "Couldn't connect")
        // NetworkManager already saved it: don't keep a network that never worked
        if (added[n.name]) { added = put(added, n.name, false); n.forget() }
    }

    // Follows every network, also while the menu is closed
    Instantiator {
        model: popup.wifi?.networks ?? null
        delegate: Connections {
            required property var modelData
            target: modelData
            function onConnectionFailed(reason) { popup.failed(modelData, reason) }
            function onConnectedChanged() {
                if (!modelData.connected) return
                popup.added = popup.put(popup.added, modelData.name, false)
                popup.errors = popup.put(popup.errors, modelData.name, "")
            }
        }
    }

    function statusText(n) {
        if (n.state === ConnectionState.Connecting) return "Connecting…"
        if (n.state === ConnectionState.Disconnecting) return "Disconnecting…"
        if (forgetting === n.name) return "Tap 󰅖 again to forget it"
        if (errors[n.name]) return errors[n.name]
        if (n.connected) return "Connected"
        return n.known ? "Saved" : isOpen(n) ? "Open, no password" : "Secured"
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

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.rightMargin: 6
                implicitHeight: 34
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: popup.wifi ? "Wi-Fi" : "No Wi-Fi adapter"
                    color: popup.theme.fg
                    font { family: popup.theme.font; pixelSize: 13; bold: true }
                }

                // Power switch
                Rectangle {
                    visible: !!popup.wifi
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
                        anchors { fill: parent; margins: -6 }
                        onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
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

            ListView {
                id: list
                visible: popup.powered && count > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(contentHeight, 440)
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                // ScriptModel keeps the rows (and a half-typed password) when the list changes
                model: ScriptModel { values: popup.powered ? popup.networks : [] }

                delegate: Rectangle {
                    id: entry
                    required property var modelData
                    readonly property string name: modelData?.name ?? ""
                    readonly property bool connected: modelData?.connected ?? false
                    readonly property bool asking: name !== "" && popup.asking === name
                    width: ListView.view.width
                    height: asking ? 88 : 44
                    radius: 0
                    color: area.containsMouse || asking ? popup.theme.surface : "transparent"
                    onAskingChanged: { password.text = ""; if (asking) password.forceActiveFocus() }

                    MouseArea {
                        id: area
                        anchors { left: parent.left; right: parent.right; top: parent.top }
                        height: 44
                        hoverEnabled: true
                        onClicked: popup.activate(entry.modelData)
                    }

                    RowLayout {
                        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 10; rightMargin: 10 }
                        height: 44
                        spacing: 10

                        Text {
                            text: ["󰤯", "󰤟", "󰤢", "󰤥", "󰤨"][entry.modelData ? popup.bars(entry.modelData) : 0]
                            color: entry.connected ? popup.theme.accent : popup.theme.fg
                            font { family: popup.theme.font; pixelSize: 16 }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                Layout.fillWidth: true
                                text: entry.name
                                textFormat: Text.PlainText
                                color: entry.connected ? popup.theme.accent : popup.theme.fg
                                elide: Text.ElideRight
                                font { family: popup.theme.font; pixelSize: 12; bold: entry.connected }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: entry.modelData ? popup.statusText(entry.modelData) : ""
                                color: popup.errors[entry.name] || popup.forgetting === entry.name ? popup.theme.red : popup.theme.dim
                                elide: Text.ElideRight
                                font { family: popup.theme.font; pixelSize: 10 }
                            }
                        }

                        // Disconnect
                        Rectangle {
                            visible: entry.connected
                            implicitWidth: disconnectLabel.implicitWidth + 16; implicitHeight: 26; radius: 0
                            color: disconnectArea.containsMouse ? popup.theme.accent : popup.theme.surface2
                            Text {
                                id: disconnectLabel
                                anchors.centerIn: parent
                                text: "Disconnect"
                                color: disconnectArea.containsMouse ? popup.theme.bg : popup.theme.fg
                                font { family: popup.theme.font; pixelSize: 10 }
                            }
                            MouseArea {
                                id: disconnectArea
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: entry.modelData.disconnect()
                            }
                        }

                        // Forget (saved networks only)
                        Text {
                            visible: (entry.modelData?.known ?? false) && !entry.modelData.stateChanging
                            text: "󰅖"
                            color: forgetArea.containsMouse || popup.forgetting === entry.name ? popup.theme.red : popup.theme.dim
                            font { family: popup.theme.font; pixelSize: 14 }
                            MouseArea {
                                id: forgetArea
                                anchors { fill: parent; margins: -8 }
                                hoverEnabled: true
                                onClicked: popup.forget(entry.modelData)
                            }
                        }
                    }

                    // Password: Enter or the arrow connects, Esc cancels
                    Rectangle {
                        visible: entry.asking
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8 }
                        height: 34
                        radius: 0
                        color: popup.theme.bg
                        border { width: 1; color: password.activeFocus ? popup.theme.accent : "transparent" }

                        TextInput {
                            id: password
                            anchors { left: parent.left; right: showIcon.left; margins: 10; verticalCenter: parent.verticalCenter }
                            property bool shown: false
                            echoMode: shown ? TextInput.Normal : TextInput.Password
                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                            color: popup.theme.fg
                            selectionColor: popup.theme.accent
                            font { family: popup.theme.font; pixelSize: 13 }
                            clip: true
                            Keys.onEscapePressed: popup.stopAsking()
                            onAccepted: popup.submit(entry.modelData, text)

                            Text {
                                visible: !password.text
                                text: "Password"
                                color: popup.theme.dim
                                font: password.font
                            }
                        }
                        Text {
                            id: showIcon
                            anchors { right: goIcon.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                            text: password.shown ? "󰈉" : "󰈈"
                            color: popup.theme.dim
                            font { family: popup.theme.font; pixelSize: 16 }
                            MouseArea { anchors { fill: parent; margins: -7 } onClicked: password.shown = !password.shown }
                        }
                        Text {
                            id: goIcon
                            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            text: "󰁔"
                            color: password.text.length >= 8 ? popup.theme.accent : popup.theme.dim
                            font { family: popup.theme.font; pixelSize: 18 }
                            MouseArea { anchors { fill: parent; margins: -7 } onClicked: popup.submit(entry.modelData, password.text) }
                        }
                    }
                }
            }

            Text {
                visible: !!popup.wifi && list.count === 0
                Layout.fillWidth: true
                Layout.margins: 10
                horizontalAlignment: Text.AlignHCenter
                text: popup.powered ? "Searching…" : "Wi-Fi is off"
                color: popup.theme.dim
                font { family: popup.theme.font; pixelSize: 12 }
            }

            Item { implicitHeight: 2 }
        }
    }
}
