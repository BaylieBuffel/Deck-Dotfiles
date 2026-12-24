// Spotify picker under the bar's Spotify button: what is playing on any of your devices, recently
// played, your playlists, and search.
// Opened with a click or `qs -c minimal ipc call spotify toggle`.
//   Enter / click   play it on the highlighted device: the one playing now, else this one (spotifyd)
//   device chips    pick another device; music that is playing moves there
// All Spotify calls go through scripts/spotifyctl. Until you have logged in, it shows the setup.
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
    required property Item button // the bar's Spotify button (left edge lines up with it)
    signal closeRequested()

    anchors { top: true; left: true }
    margins {
        top: 6
        left: {
            button.x; bar.width
            return Math.max(6, button.mapToItem(null, 0, 0).x)
        }
    }
    exclusiveZone: 0
    implicitWidth: 340
    implicitHeight: needLogin ? setup.implicitHeight + 24 : Math.min(560, theme.popupRoom(screen))
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-spotify"

    HyprlandFocusGrab {
        active: popup.visible
        windows: [popup, popup.bar, popup.bar.keyboard]
        onCleared: popup.closeRequested()
    }

    readonly property var spotify: theme.spotify   // SpotifyRemote: playback on any device
    property bool needLogin: false
    property string error: ""
    property var library: []      // recently played + playlists
    property var results: []      // search results for resultsQuery
    property string resultsQuery: ""
    readonly property string query: search.text.trim()

    readonly property var shown: {
        if (!query) return library
        const q = query.toLowerCase()
        const own = library.filter(i => i.kind === "playlist" && i.title.toLowerCase().includes(q))
        const uris = own.map(i => i.uri)
        return own.concat(results.filter(i => !uris.includes(i.uri)))
    }

    onVisibleChanged: if (visible) {
        search.text = ""
        list.currentIndex = 0
        focusInput()
        fetch()
    }
    onNeedLoginChanged: focusInput()

    function focusInput() { (needLogin ? clientId : search).forceActiveFocus() }

    // One spotifyctl at a time; if the text changed meanwhile, run again with the latest
    function fetch() {
        if (fetcher.running) return
        fetcher.query = query
        fetcher.command = query ? [theme.spotifyctl, "search", query] : [theme.spotifyctl, "list"]
        fetcher.running = true
    }

    Process {
        id: fetcher
        property string query: ""
        stdout: StdioCollector {
            onStreamFinished: {
                let r
                try { r = JSON.parse(text) } catch (e) { r = { error: "spotifyctl failed" } }
                popup.error = r.error ?? ""
                popup.needLogin = r.login ?? false
                if (r.items && fetcher.query) { popup.results = r.items; popup.resultsQuery = fetcher.query }
                else if (r.items) popup.library = r.items
            }
        }
        onExited: if (popup.visible && query !== popup.query && popup.query) debounce.restart()
    }

    Timer {
        id: debounce
        interval: 350
        onTriggered: if (popup.query && popup.query !== popup.resultsQuery) popup.fetch()
    }

    function play(item) {
        if (!item) return
        spotify.play(item.uri, item.context ?? "")
        closeRequested()
    }

    component IconButton: Text {
        id: btn
        property bool can: true
        signal clicked()
        color: !can ? popup.theme.dim : btnArea.containsMouse ? popup.theme.accent : popup.theme.fg
        font { family: popup.theme.font; pixelSize: 18 }
        MouseArea {
            id: btnArea
            anchors { fill: parent; margins: -5 }
            hoverEnabled: true
            enabled: btn.can
            onClicked: btn.clicked()
        }
    }

    component Field: Rectangle {
        id: field
        property alias input: input
        property alias text: input.text
        property string icon
        property string hint
        signal accepted()
        function forceActiveFocus() { input.forceActiveFocus() }

        Layout.fillWidth: true
        implicitHeight: 34
        radius: 0
        color: popup.theme.surface
        border { width: 1; color: input.activeFocus ? popup.theme.accent : "transparent" }

        Text {
            id: fieldIcon
            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
            text: field.icon
            color: popup.theme.dim
            font { family: popup.theme.font; pixelSize: 15 }
        }
        TextInput {
            id: input
            anchors { left: fieldIcon.right; right: parent.right; leftMargin: 8; rightMargin: 10
                      verticalCenter: parent.verticalCenter }
            color: popup.theme.fg
            selectionColor: popup.theme.accent
            font { family: popup.theme.font; pixelSize: 13 }
            clip: true
            Keys.onEscapePressed: popup.closeRequested()
            Keys.onReturnPressed: field.accepted()
            Keys.onEnterPressed: field.accepted()

            Text {
                visible: !input.text
                text: field.hint
                color: popup.theme.dim
                font: input.font
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 0
        color: popup.theme.bg
        border { width: 2; color: popup.theme.surface }

        // Setup, until logged in
        ColumnLayout {
            id: setup
            visible: popup.needLogin
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 10

            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "Create an app in the Spotify dashboard with “Web API” ticked and this redirect URI:"
                color: popup.theme.fg
                font { family: popup.theme.font; pixelSize: 12 }
            }
            TextEdit {
                Layout.fillWidth: true
                readOnly: true
                selectByMouse: true
                text: "http://127.0.0.1:8898/callback"
                color: popup.theme.accent
                selectionColor: popup.theme.surface2
                font { family: popup.theme.font; pixelSize: 12 }
            }
            Text {
                text: "󰏌 Open the dashboard"
                color: dashArea.containsMouse ? popup.theme.accent : popup.theme.fg
                font { family: popup.theme.font; pixelSize: 12 }
                MouseArea {
                    id: dashArea
                    anchors { fill: parent; margins: -4 }
                    hoverEnabled: true
                    onClicked: {
                        Quickshell.execDetached(["xdg-open", "https://developer.spotify.com/dashboard"])
                        popup.closeRequested()
                    }
                }
            }
            Field {
                id: clientId
                icon: "󰌆"
                hint: "Paste its client ID, then Enter"
                onAccepted: {
                    if (!text.trim()) return
                    Quickshell.execDetached([popup.theme.spotifyctl, "login", text.trim()])
                    popup.closeRequested()
                }
            }
        }

        // Picker
        ColumnLayout {
            visible: !popup.needLogin
            anchors { fill: parent; margins: 12 }
            spacing: 8

            // Now playing, on whichever device
            RowLayout {
                visible: !!popup.spotify.player?.title
                Layout.fillWidth: true
                spacing: 10

                Image {
                    visible: status === Image.Ready
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    source: popup.spotify.player?.art ?? ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize { width: 80; height: 80 }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        Layout.fillWidth: true
                        text: popup.spotify.player?.title ?? ""
                        textFormat: Text.PlainText
                        color: popup.theme.fg
                        elide: Text.ElideRight
                        font { family: popup.theme.font; pixelSize: 12; bold: true }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: popup.spotify.player?.sub ?? ""
                        textFormat: Text.PlainText
                        color: popup.theme.dim
                        elide: Text.ElideRight
                        font { family: popup.theme.font; pixelSize: 10 }
                    }
                }
                IconButton {
                    text: "󰒮"
                    can: popup.spotify.player?.canPrevious ?? false
                    onClicked: popup.spotify.control("previous")
                }
                IconButton {
                    text: popup.spotify.player?.playing ? "󰏤" : "󰐊"
                    onClicked: popup.spotify.togglePlaying()
                }
                IconButton {
                    text: "󰒭"
                    can: popup.spotify.player?.canNext ?? false
                    onClicked: popup.spotify.control("next")
                }
            }

            // Volume of the highlighted device (phones don't allow it)
            RowLayout {
                visible: popup.spotify.hasVolume
                Layout.fillWidth: true
                spacing: 10
                Text {
                    text: "󰕾"
                    color: popup.theme.dim
                    font { family: popup.theme.font; pixelSize: 15 }
                }
                LevelSlider {
                    Layout.fillWidth: true
                    theme: popup.theme
                    value: popup.spotify.volume
                    onMoved: v => popup.spotify.setVolume(v)
                }
            }

            // Devices
            Flow {
                visible: popup.spotify.devices.length > 0
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: ScriptModel { values: popup.spotify.devices.map(d => d.id) }
                    Rectangle {
                        id: chip
                        required property var modelData
                        readonly property bool current: modelData === popup.spotify.target
                        width: chipText.width + 16
                        height: 26
                        radius: 0
                        color: current ? popup.theme.accent : chipArea.containsMouse ? popup.theme.surface2 : popup.theme.surface
                        Text {
                            id: chipText
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, 200)
                            text: popup.spotify.icon(chip.modelData) + " " + (popup.spotify.device(chip.modelData)?.name ?? "")
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: chip.current ? popup.theme.bg : popup.theme.fg
                            font { family: popup.theme.font; pixelSize: 11 }
                        }
                        MouseArea {
                            id: chipArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: popup.spotify.pickDevice(chip.modelData)
                        }
                    }
                }
            }

            Field {
                id: search
                icon: "󰍉"
                hint: "Search Spotify…"
                onTextChanged: { list.currentIndex = 0; debounce.restart() }
                onAccepted: popup.play(popup.shown[list.currentIndex])
                input.Keys.onDownPressed: list.incrementCurrentIndex()
                input.Keys.onUpPressed: list.decrementCurrentIndex()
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
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    height: 40
                    radius: 0
                    color: ListView.isCurrentItem ? popup.theme.surface : "transparent"

                    RowLayout {
                        anchors { fill: parent; leftMargin: 4; rightMargin: 10 }
                        spacing: 10

                        // Cover, or an icon while it loads or when there is none
                        Item {
                            implicitWidth: 32; implicitHeight: 32
                            Text {
                                anchors.centerIn: parent
                                visible: art.status !== Image.Ready
                                text: ({ song: "󰎈", artist: "󰠃", album: "󰀥", playlist: "󰲸" })[row.modelData.kind] ?? ""
                                color: row.ListView.isCurrentItem ? popup.theme.accent : popup.theme.dim
                                font { family: popup.theme.font; pixelSize: 15 }
                            }
                            Image {
                                id: art
                                anchors.fill: parent
                                source: row.modelData.art ?? ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                sourceSize { width: 64; height: 64 }
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                Layout.fillWidth: true
                                text: row.modelData.title
                                textFormat: Text.PlainText
                                color: popup.theme.fg
                                elide: Text.ElideRight
                                font { family: popup.theme.font; pixelSize: 12 }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: row.modelData.sub
                                textFormat: Text.PlainText
                                color: popup.theme.dim
                                elide: Text.ElideRight
                                font { family: popup.theme.font; pixelSize: 10 }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: list.currentIndex = row.index
                        onClicked: popup.play(row.modelData)
                    }
                }

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 20
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    visible: list.count === 0
                    text: fetcher.running || debounce.running ? "Loading…" : popup.error || "Nothing found"
                    color: popup.theme.dim
                    font { family: popup.theme.font; pixelSize: 12 }
                }
            }
        }
    }
}
