// Media panel under the bar's music controls (MPRIS: Spotify, browsers, mpv, …).
//   album art, title / artist / album
//   seek bar           drag or click to jump (players that support seeking)
//   controls           shuffle, previous, play/pause, next, loop
//   player chips       switch which player the bar controls (when more than one is running)
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Wayland

PanelWindow {
    id: popup

    required property var theme   // the ShellRoot: colours/font, and activePlayer
    required property var bar
    required property Item button // the bar's music controls (left edge lines up with them)
    signal closeRequested()

    readonly property var player: theme.activePlayer

    // Layer-shell panel pinned top-left under the button (PopupWindows don't get clicks here)
    anchors { top: true; left: true }
    margins {
        top: 6
        left: {
            button.x; button.width; button.parent.x; bar.width
            return Math.max(6, button.mapToItem(null, 0, 0).x)
        }
    }
    exclusiveZone: 0
    implicitWidth: 340
    implicitHeight: content.implicitHeight + 24
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-media"

    HyprlandFocusGrab {
        active: popup.visible
        windows: [popup, popup.bar, popup.bar.keyboard]
        onCleared: popup.closeRequested()
    }

    onVisibleChanged: if (visible) keys.forceActiveFocus()

    // MPRIS doesn't push position updates: poll while visible and playing
    Timer {
        running: popup.visible && (popup.player?.isPlaying ?? false)
        interval: 500
        repeat: true
        onTriggered: popup.player.positionChanged()
    }

    function time(s) {
        s = Math.max(0, Math.floor(s))
        const m = Math.floor(s / 60), sec = s % 60
        return m + ":" + (sec < 10 ? "0" : "") + sec
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: popup.closeRequested()
        Keys.onSpacePressed: popup.player?.togglePlaying()
        Keys.onLeftPressed: popup.player?.previous()
        Keys.onRightPressed: popup.player?.next()
    }

    component IconButton: Text {
        id: btn
        property bool active: false
        property bool enabledState: true
        signal clicked()
        color: !enabledState ? popup.theme.surface2
               : active || btnArea.containsMouse ? popup.theme.accent : popup.theme.fg
        font { family: popup.theme.font; pixelSize: 18 }
        MouseArea {
            id: btnArea
            anchors { fill: parent; margins: -6 }
            hoverEnabled: true
            enabled: btn.enabledState
            onClicked: btn.clicked()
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
            spacing: 10

            Text {
                visible: !popup.player
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: "Nothing playing"
                color: popup.theme.dim
                font { family: popup.theme.font; pixelSize: 12 }
            }

            // Art + track info
            RowLayout {
                visible: !!popup.player
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    implicitWidth: 72; implicitHeight: 72; radius: 0
                    color: popup.theme.surface
                    clip: true

                    Text {
                        anchors.centerIn: parent
                        visible: art.status !== Image.Ready
                        text: "󰎆"
                        color: popup.theme.dim
                        font { family: popup.theme.font; pixelSize: 28 }
                    }
                    Image {
                        id: art
                        anchors.fill: parent
                        source: popup.player?.trackArtUrl ?? ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize { width: 144; height: 144 }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: popup.player?.trackTitle || "Unknown title"
                        color: popup.theme.fg
                        elide: Text.ElideRight
                        font { family: popup.theme.font; pixelSize: 13; bold: true }
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: popup.player?.trackArtist ?? ""
                        color: popup.theme.accent
                        elide: Text.ElideRight
                        font { family: popup.theme.font; pixelSize: 12 }
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: popup.player?.trackAlbum ?? ""
                        color: popup.theme.dim
                        elide: Text.ElideRight
                        font { family: popup.theme.font; pixelSize: 11 }
                    }
                    Text {
                        text: popup.player?.identity ?? ""
                        color: popup.theme.dim
                        font { family: popup.theme.font; pixelSize: 10 }
                    }
                }
            }

            // Seek bar
            ColumnLayout {
                visible: !!popup.player && popup.player.lengthSupported && popup.player.length > 0
                Layout.fillWidth: true
                spacing: 4

                Item {
                    id: seek
                    Layout.fillWidth: true
                    implicitHeight: 14
                    readonly property real frac: popup.player && popup.player.length > 0
                        ? Math.max(0, Math.min(1, popup.player.position / popup.player.length)) : 0

                    Rectangle {
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                        height: 4; radius: 0
                        color: popup.theme.surface
                        Rectangle {
                            width: parent.width * seek.frac
                            height: parent.height; radius: 0
                            color: popup.theme.accent
                        }
                    }
                    Rectangle {
                        visible: popup.player?.canSeek ?? false
                        width: 12; height: 12; radius: 0
                        anchors.verticalCenter: parent.verticalCenter
                        x: (seek.width - width) * seek.frac
                        color: popup.theme.fg
                    }
                    MouseArea {
                        anchors { fill: parent; topMargin: -6; bottomMargin: -6 }
                        enabled: popup.player?.canSeek ?? false
                        function set(x) {
                            popup.player.position = popup.player.length * Math.max(0, Math.min(1, x / seek.width))
                        }
                        onPressed: mouse => set(mouse.x)
                        onPositionChanged: mouse => { if (pressed) set(mouse.x) }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: popup.time(popup.player?.position ?? 0)
                        color: popup.theme.dim
                        font { family: popup.theme.font; pixelSize: 10 }
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: popup.time(popup.player?.length ?? 0)
                        color: popup.theme.dim
                        font { family: popup.theme.font; pixelSize: 10 }
                    }
                }
            }

            // Controls
            RowLayout {
                visible: !!popup.player
                Layout.alignment: Qt.AlignHCenter
                spacing: 22

                IconButton {
                    visible: popup.player?.shuffleSupported ?? false
                    text: "󰒝"
                    font.pixelSize: 15
                    active: popup.player?.shuffle ?? false
                    onClicked: popup.player.shuffle = !popup.player.shuffle
                }
                IconButton {
                    text: "󰒮"
                    enabledState: popup.player?.canGoPrevious ?? false
                    onClicked: popup.player.previous()
                }
                IconButton {
                    text: popup.player?.isPlaying ? "󰏤" : "󰐊"
                    font.pixelSize: 26
                    enabledState: popup.player?.canTogglePlaying ?? false
                    onClicked: popup.player.togglePlaying()
                }
                IconButton {
                    text: "󰒭"
                    enabledState: popup.player?.canGoNext ?? false
                    onClicked: popup.player.next()
                }
                IconButton {
                    visible: popup.player?.loopSupported ?? false
                    text: popup.player?.loopState === MprisLoopState.Track ? "󰑘" : "󰑖"
                    font.pixelSize: 15
                    active: (popup.player?.loopState ?? MprisLoopState.None) !== MprisLoopState.None
                    onClicked: {
                        const p = popup.player
                        p.loopState = p.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                                    : p.loopState === MprisLoopState.Playlist ? MprisLoopState.Track
                                    : MprisLoopState.None
                    }
                }
            }

            // Player switcher (only with more than one player)
            Flow {
                visible: Mpris.players.values.length > 1
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: Mpris.players

                    Rectangle {
                        id: chip
                        required property MprisPlayer modelData
                        readonly property bool current: modelData === popup.player
                        implicitWidth: chipText.implicitWidth + 16
                        implicitHeight: 22
                        radius: 0
                        color: current ? popup.theme.accent : chipArea.containsMouse ? popup.theme.surface2 : popup.theme.surface

                        Text {
                            id: chipText
                            anchors.centerIn: parent
                            text: (chip.modelData.isPlaying ? "󰐊 " : "") + chip.modelData.identity
                            color: chip.current ? popup.theme.bg : popup.theme.fg
                            font { family: popup.theme.font; pixelSize: 10 }
                        }
                        MouseArea {
                            id: chipArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: popup.theme.pinnedPlayer = chip.modelData
                        }
                    }
                }
            }
        }
    }
}
