//@ pragma UseQApplication
// Minimal Quickshell bar: start menu + workspaces + music (visualizer, controls) | clock | tray + wallpaper + bluetooth + memory + volume/audio menu + battery
// Also draws the desktop wallpaper (Wallpaper.qml) and its picker (WallpaperPicker.qml).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Services.SystemTray
import Quickshell.Widgets

ShellRoot {
    id: root

    // Colours come from the wallpaper: `wallcolors` (Dotfiles/scripts) writes them to
    // ~/.local/state/wallcolors/colors.json, which is watched below. Catppuccin is the fallback.
    property var palette: ({})
    readonly property color bg: palette.bg || "#1e1e2e"
    readonly property color fg: palette.fg || "#cdd6f4"
    readonly property color dim: palette.dim || "#6c7086"
    readonly property color accent: palette.accent || "#89b4fa"
    readonly property color surface: palette.surface || "#313244"
    readonly property color surface2: palette.surface2 || "#45475a"
    readonly property color red: palette.red || "#f38ba8"
    readonly property string font: "JetBrainsMono Nerd Font"

    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"

    FileView {
        path: root.stateHome + "/wallcolors/colors.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { root.palette = JSON.parse(text()) } catch (e) { console.warn("wallcolors:", e) }
        }
    }

    // Regenerate shell / terminal / Hyprland / RGB colours for a wallpaper (runs detached)
    function applyColors(path) {
        Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/wallcolors", path])
    }

    // keep the default sink's volume/mute properties live
    PwObjectTracker { objects: [Pipewire.defaultAudioSink] }

    SystemClock { id: clock; precision: SystemClock.Minutes }

    // ---- Memory usage (bar widget) ----
    // MemAvailable is what is actually free for apps (counts reclaimable cache), like `free`'s "available".
    property real memTotal: 0   // KiB
    property real memUsed: 0    // KiB
    FileView {
        id: meminfo
        path: "/proc/meminfo"
        onLoaded: {
            const t = text()
            const total = Number(t.match(/MemTotal:\s*(\d+)/)?.[1] ?? 0)
            const avail = Number(t.match(/MemAvailable:\s*(\d+)/)?.[1] ?? 0)
            if (total > 0) { root.memTotal = total; root.memUsed = total - avail }
        }
    }
    Timer { interval: 3000; running: true; repeat: true; triggeredOnStart: true; onTriggered: meminfo.reload() }

    // ---- Wallpaper ----
    // Images are looked for in $QS_WALLPAPER_DIR, default ~/Pictures/Wallpapers (subfolders too).
    // The chosen one is remembered in ~/.local/state/quickshell-minimal/wallpaper.
    readonly property string home: Quickshell.env("HOME")
    readonly property string wallpaperDir: Quickshell.env("QS_WALLPAPER_DIR") || home + "/Pictures/Wallpapers"
    readonly property string wallpaperState: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state")
                                             + "/quickshell-minimal/wallpaper"
    property string wallpaper: ""
    property var wallpapers: []
    readonly property bool wallpapersLoading: wallpaperLister.running

    // file:// URL with each path segment escaped (spaces, #, ? in file names)
    function fileUrl(path) { return path ? "file://" + path.split("/").map(encodeURIComponent).join("/") : "" }

    function reloadWallpapers() { wallpaperLister.running = true }

    function setWallpaper(path) {
        if (!path) return
        wallpaper = path
        applyColors(path)
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf "%s\\n" "$2" > "$1"',
                                 "sh", wallpaperState, path])
    }

    function randomWallpaper() {
        const others = wallpapers.filter(p => p !== wallpaper)
        if (others.length) setWallpaper(others[Math.floor(Math.random() * others.length)])
    }

    Process {
        id: wallpaperLister
        running: true
        command: ["find", "-L", root.wallpaperDir, "-type", "f", "(",
                  "-iname", "*.jpg", "-o", "-iname", "*.jpeg", "-o", "-iname", "*.png",
                  "-o", "-iname", "*.webp", "-o", "-iname", "*.bmp", ")"]
        stdout: StdioCollector {
            onStreamFinished: root.wallpapers = text.split("\n").filter(l => l).sort((a, b) => a.localeCompare(b))
        }
    }

    // restore the last wallpaper on startup
    Process {
        running: true
        command: ["cat", root.wallpaperState]
        stdout: StdioCollector {
            onStreamFinished: if (text.trim()) {
                root.wallpaper = text.trim()
                root.applyColors(root.wallpaper)   // also re-sends the colour to the RGB devices
            }
        }
    }

    // Which popup is open ("menu", "clipboard", "wallpaper", "tray", "bluetooth", "audio", "media", "keybinds" or "") and on which screen.
    // Only one popup is open at a time.
    property string popup: ""
    property string popupScreen: ""

    // Tray icon whose menu is open (popup === "tray"), and where it sits in the bar
    property var trayItem: null
    property real trayX: 0
    property real trayWidth: 0

    function toggleTrayMenu(item, screenName, x, width) {
        if (popup === "tray" && popupScreen === screenName && trayItem === item) { closePopup(); return }
        trayItem = item; trayX = x; trayWidth = width
        openPopup("tray", screenName)
    }

    function focusedScreen() { return Hyprland.focusedMonitor?.name ?? "" }

    function openPopup(name, screenName) { popup = name; popupScreen = screenName }
    function closePopup() { popup = ""; popupScreen = "" }
    function togglePopup(name, screenName) {
        if (popup === name && popupScreen === screenName) closePopup()
        else openPopup(name, screenName)
    }

    // `qs -c minimal ipc call menu toggle` (SUPER+Space, SUPER+R)
    IpcHandler {
        target: "menu"
        function toggle(): void { root.togglePopup("menu", root.focusedScreen()) }
        function open(): void { root.openPopup("menu", root.focusedScreen()) }
        function close(): void { root.closePopup() }
    }

    // `qs -c minimal ipc call clipboard toggle` (SUPER+SHIFT+V)
    IpcHandler {
        target: "clipboard"
        function toggle(): void { root.togglePopup("clipboard", root.focusedScreen()) }
        function open(): void { root.openPopup("clipboard", root.focusedScreen()) }
        function close(): void { root.closePopup() }
    }

    // `qs -c minimal ipc call wallpaper toggle` (SUPER+SHIFT+W)
    // `qs -c minimal ipc call wallpaper set /path/to/image.jpg`, `... wallpaper random`
    IpcHandler {
        target: "wallpaper"
        function toggle(): void { root.togglePopup("wallpaper", root.focusedScreen()) }
        function open(): void { root.openPopup("wallpaper", root.focusedScreen()) }
        function close(): void { root.closePopup() }
        function set(path: string): void { root.setWallpaper(path) }
        function random(): void { root.randomWallpaper() }
        function get(): string { return root.wallpaper }
    }

    // BlueZ pairing agent (Dotfiles/scripts/btagent): Quickshell can start a pairing but can't
    // answer BlueZ's pairing requests, so this does. Restarted if it exits (e.g. bluetoothd restart).
    Process {
        id: btAgent
        running: true
        command: [root.home + "/.local/bin/btagent"]
        stdout: SplitParser { onRead: line => console.log(line) }
        stderr: SplitParser { onRead: line => console.warn("btagent:", line) }
        onExited: btAgentRestart.start()
    }
    Timer { id: btAgentRestart; interval: 5000; onTriggered: btAgent.running = true }

    // ---- Steam radial menu ----
    // Steam doesn't draw its desktop layout's radial menu, so steamradial (Dotfiles/scripts)
    // reports it and RadialMenu.qml draws it. Null while closed.
    property var radialMenu: null
    property string radialScreen: ""
    property int radialItem: -1
    property real radialX: 0
    property real radialY: 0
    Process {
        id: steamRadial
        running: true
        command: [root.home + "/.local/bin/steamradial"]
        stdout: SplitParser {
            onRead: line => {
                let m
                try { m = JSON.parse(line) } catch (e) { return }
                if (!m.active) { root.radialMenu = null; return }
                root.radialItem = m.item; root.radialX = m.x; root.radialY = m.y
                if (m.menu) { root.radialScreen = root.focusedScreen(); root.radialMenu = m.menu }
            }
        }
        stderr: SplitParser { onRead: line => console.log(line) }
        onExited: { root.radialMenu = null; steamRadialRestart.start() }
    }
    Timer { id: steamRadialRestart; interval: 5000; onTriggered: steamRadial.running = true }

    // `qs -c minimal ipc call bluetooth toggle`  (opens under the icon on the focused screen), `... power`
    IpcHandler {
        target: "bluetooth"
        function toggle(): void { root.togglePopup("bluetooth", root.focusedScreen()) }
        function close(): void { root.closePopup() }
        function power(): void { const a = Bluetooth.defaultAdapter; if (a) a.enabled = !a.enabled }
        // `... bluetooth connect "PRO X 2"`: connect/disconnect a paired device by (part of) its name or address
        function connect(name: string): string {
            const q = name.toLowerCase()
            const d = (Bluetooth.defaultAdapter?.devices?.values ?? [])
                .find(d => d.paired && (d.name.toLowerCase().includes(q) || d.address.toLowerCase() === q))
            if (!d) return "no paired device matching " + name
            if (d.connected) { d.disconnect(); return "disconnecting " + d.name }
            d.connect(); return "connecting " + d.name
        }
    }

    // ---- Music ----
    // The player the bar controls: one picked in the media panel, else the one playing, else the first.
    property var pinnedPlayer: null
    readonly property var activePlayer: {
        const players = Mpris.players.values
        if (pinnedPlayer && players.includes(pinnedPlayer)) return pinnedPlayer
        return players.find(p => p.isPlaying) ?? players[0] ?? null
    }
    readonly property bool musicPlaying: activePlayer?.isPlaying ?? false

    // Visualizer levels from cava (cava.conf), only while music plays
    property var vizValues: []
    Process {
        running: root.musicPlaying
        command: ["cava", "-p", Quickshell.shellDir + "/cava.conf"]
        stdout: SplitParser {
            onRead: line => root.vizValues = line.split(";").filter(v => v !== "").map(Number)
        }
        onRunningChanged: if (!running) root.vizValues = []
    }

    // `qs -c minimal ipc call media toggle | playPause | nextTrack | previousTrack`  (media keys, panel)
    IpcHandler {
        target: "media"
        function toggle(): void { root.togglePopup("media", root.focusedScreen()) }
        function close(): void { root.closePopup() }
        function playPause(): void { root.activePlayer?.togglePlaying() }
        // (not "next"/"previous": those names stop Quickshell's IPC from working at all)
        function nextTrack(): void { root.activePlayer?.next() }
        function previousTrack(): void { root.activePlayer?.previous() }
    }

    // `qs -c minimal ipc call audio toggle`
    IpcHandler {
        target: "audio"
        function toggle(): void { root.togglePopup("audio", root.focusedScreen()) }
        function close(): void { root.closePopup() }
    }

    // `qs -c minimal ipc call keybinds toggle` (SUPER+/)
    IpcHandler {
        target: "keybinds"
        function toggle(): void { root.togglePopup("keybinds", root.focusedScreen()) }
        function close(): void { root.closePopup() }
    }

    Variants {
        model: Quickshell.screens

        Scope {
          id: perScreen
          required property var modelData

          StartMenu {
            screen: perScreen.modelData
            theme: root
            bar: barWindow
            visible: root.popup === "menu" && root.popupScreen === perScreen.modelData.name
            onCloseRequested: root.closePopup()
          }

          Wallpaper {
            screen: perScreen.modelData
            theme: root
            path: root.wallpaper
          }

          WallpaperPicker {
            screen: perScreen.modelData
            theme: root
            bar: barWindow
            visible: root.popup === "wallpaper" && root.popupScreen === perScreen.modelData.name
            onCloseRequested: root.closePopup()
          }

          ClipboardMenu {
            screen: perScreen.modelData
            theme: root
            bar: barWindow
            visible: root.popup === "clipboard" && root.popupScreen === perScreen.modelData.name
            onCloseRequested: root.closePopup()
          }

          KeybindsMenu {
            screen: perScreen.modelData
            theme: root
            bar: barWindow
            visible: root.popup === "keybinds" && root.popupScreen === perScreen.modelData.name
            onCloseRequested: root.closePopup()
          }

          TrayMenu {
            screen: perScreen.modelData
            theme: root
            bar: barWindow
            trayItem: root.trayItem
            anchorX: root.trayX
            anchorWidth: root.trayWidth
            visible: root.popup === "tray" && root.popupScreen === perScreen.modelData.name && !!root.trayItem
            onCloseRequested: root.closePopup()
          }

          BluetoothMenu {
            theme: root
            bar: barWindow
            button: btButton
            visible: root.popup === "bluetooth" && root.popupScreen === perScreen.modelData.name
            onCloseRequested: root.closePopup()
          }

          RadialMenu {
            screen: perScreen.modelData
            theme: root
            menu: root.radialMenu
            item: root.radialItem
            stickX: root.radialX
            stickY: root.radialY
            visible: !!root.radialMenu && root.radialScreen === perScreen.modelData.name
          }

          MediaPanel {
            theme: root
            bar: barWindow
            button: mediaRow
            visible: root.popup === "media" && root.popupScreen === perScreen.modelData.name
            onCloseRequested: root.closePopup()
          }

          AudioMenu {
            theme: root
            bar: barWindow
            button: volButton
            visible: root.popup === "audio" && root.popupScreen === perScreen.modelData.name
            onCloseRequested: root.closePopup()
          }

          PanelWindow {
            id: barWindow
            readonly property var modelData: perScreen.modelData
            screen: modelData

            anchors { top: true; left: true; right: true }
            implicitHeight: 28
            color: root.bg

            // Start button
            Rectangle {
                id: startButton
                readonly property bool open: root.popup === "menu" && root.popupScreen === barWindow.modelData.name
                anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
                width: 26; height: 22; radius: 6
                color: open ? root.accent : startArea.containsMouse ? root.surface : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: "󰣇"
                    color: startButton.open ? root.bg : root.accent
                    font { family: root.font; pixelSize: 15 }
                }

                MouseArea {
                    id: startArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.togglePopup("menu", barWindow.modelData.name)
                }
            }

            // Workspaces
            Row {
                id: workspaceRow
                anchors { left: startButton.right; leftMargin: 8; verticalCenter: parent.verticalCenter }
                spacing: 4

                Repeater {
                    model: Hyprland.workspaces

                    Rectangle {
                        required property HyprlandWorkspace modelData
                        visible: modelData.id > 0   // hide special workspaces
                        width: modelData.focused ? 28 : 18
                        height: 18
                        radius: 9
                        color: modelData.focused ? root.accent : root.surface
                        Behavior on width { NumberAnimation { duration: 150 } }

                        Text {
                            anchors.centerIn: parent
                            text: modelData.id
                            color: modelData.focused ? root.bg : root.fg
                            font { family: root.font; pixelSize: 11; bold: true }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: modelData.activate()
                        }
                    }
                }
            }

            // Music: visualizer + title (click: media panel) + previous / play-pause / next
            Row {
                id: mediaRow
                readonly property var player: root.activePlayer
                readonly property bool open: root.popup === "media" && root.popupScreen === barWindow.modelData.name
                visible: !!player
                anchors { left: workspaceRow.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
                spacing: 8

                // room up to the clock, so a long title never runs into it
                readonly property real titleRoom: clockText.x - x - viz.width - controls.width - spacing * 2 - 16

                Visualizer {
                    id: viz
                    anchors.verticalCenter: parent.verticalCenter
                    values: root.vizValues
                    color: root.accent
                    opacity: root.musicPlaying ? 1 : 0.4
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, Math.min(implicitWidth, 240, mediaRow.titleRoom))
                    visible: width > 30
                    text: {
                        const p = mediaRow.player
                        if (!p) return ""
                        const t = p.trackTitle || p.identity
                        return p.trackArtist ? t + " · " + p.trackArtist : t
                    }
                    elide: Text.ElideRight
                    color: mediaRow.open || titleArea.containsMouse ? root.accent : root.fg
                    font { family: root.font; pixelSize: 12 }

                    MouseArea {
                        id: titleArea
                        anchors { fill: parent; margins: -4 }
                        hoverEnabled: true
                        onClicked: root.togglePopup("media", barWindow.modelData.name)
                    }
                }

                Row {
                    id: controls
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Repeater {
                        model: [
                            { icon: "󰒮", act: "previous", can: "canGoPrevious" },
                            { icon: "play", act: "togglePlaying", can: "canTogglePlaying" },
                            { icon: "󰒭", act: "next", can: "canGoNext" },
                        ]

                        Text {
                            required property var modelData
                            readonly property bool can: mediaRow.player?.[modelData.can] ?? false
                            text: modelData.icon !== "play" ? modelData.icon
                                  : root.musicPlaying ? "󰏤" : "󰐊"
                            color: !can ? root.dim : ctlArea.containsMouse ? root.accent : root.fg
                            font { family: root.font; pixelSize: 15 }

                            MouseArea {
                                id: ctlArea
                                anchors { fill: parent; margins: -4 }
                                hoverEnabled: true
                                enabled: parent.can
                                onClicked: mediaRow.player[parent.modelData.act]()
                            }
                        }
                    }
                }
            }

            // Clock
            Text {
                id: clockText
                anchors.centerIn: parent
                text: Qt.formatDateTime(clock.date, "ddd d MMM  HH:mm")
                color: root.fg
                font { family: root.font; pixelSize: 13; bold: true }
            }

            // Status
            RowLayout {
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                spacing: 14

                // System tray (Discord, Steam, ...): left click activates, right click opens its menu,
                // middle click secondary-activates, scroll is passed to the app
                Row {
                    visible: SystemTray.items.values.length > 0
                    spacing: 6

                    Repeater {
                        model: SystemTray.items

                        Rectangle {
                            id: trayItem
                            required property SystemTrayItem modelData
                            width: 22; height: 22; radius: 6
                            color: trayArea.containsMouse ? root.surface : "transparent"

                            IconImage {
                                anchors.centerIn: parent
                                implicitSize: 16
                                // some apps (Discord/Electron) send "name?path=/dir" instead of a theme icon
                                source: {
                                    let icon = trayItem.modelData.icon
                                    if (icon.includes("?path=")) {
                                        const [name, path] = icon.split("?path=")
                                        icon = "file://" + path + "/" + name.slice(name.lastIndexOf("/") + 1)
                                    }
                                    return icon
                                }
                            }

                            function showMenu() {
                                const p = trayItem.mapToItem(null, 0, 0)
                                root.toggleTrayMenu(trayItem.modelData, barWindow.modelData.name, p.x, trayItem.width)
                            }

                            MouseArea {
                                id: trayArea
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                onClicked: mouse => {
                                    const item = trayItem.modelData
                                    if (mouse.button === Qt.RightButton
                                        || (mouse.button === Qt.LeftButton && item.onlyMenu)) {
                                        if (item.hasMenu) trayItem.showMenu()
                                    } else if (mouse.button === Qt.LeftButton) {
                                        item.activate()
                                    } else {
                                        item.secondaryActivate()
                                    }
                                }
                                onWheel: wheel => trayItem.modelData.scroll(wheel.angleDelta.y / 120, false)
                            }
                        }
                    }
                }

                // Wallpaper picker button
                Text {
                    readonly property bool open: root.popup === "wallpaper" && root.popupScreen === barWindow.modelData.name
                    text: "󰸉"
                    color: open || wallArea.containsMouse ? root.accent : root.fg
                    font { family: root.font; pixelSize: 14 }

                    MouseArea {
                        id: wallArea
                        anchors { fill: parent; margins: -4 }
                        hoverEnabled: true
                        onClicked: root.togglePopup("wallpaper", barWindow.modelData.name)
                    }
                }

                // Bluetooth: click opens the device menu, right click toggles power
                Text {
                    id: btButton
                    readonly property var adapter: Bluetooth.defaultAdapter
                    readonly property bool open: root.popup === "bluetooth" && root.popupScreen === barWindow.modelData.name
                    readonly property var connected: adapter?.devices?.values.filter(d => d.connected) ?? []
                    visible: !!adapter
                    text: !adapter?.enabled ? "󰂲" : connected.length ? "󰂱" : "󰂯"
                    color: open || btArea.containsMouse ? root.accent
                           : !adapter?.enabled ? root.dim : root.fg
                    font { family: root.font; pixelSize: 14 }

                    MouseArea {
                        id: btArea
                        anchors { fill: parent; margins: -4 }
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                btButton.adapter.enabled = !btButton.adapter.enabled
                                return
                            }
                            root.togglePopup("bluetooth", barWindow.modelData.name)
                        }
                    }
                }

                // Memory: used / installed RAM in GiB. MemTotal is a bit under the installed amount
                // (firmware/GPU reserve), so it is rounded up to an even GiB (14.5 -> 16).
                // Used is padded to a fixed width so the widget never changes size (monospace font).
                Text {
                    readonly property int pct: root.memTotal > 0 ? Math.round(root.memUsed / root.memTotal * 100) : 0
                    readonly property int installed: Math.ceil(root.memTotal / 1048576 / 2) * 2
                    visible: root.memTotal > 0
                    text: "󰍛 " + (root.memUsed / 1048576).toFixed(1).padStart(String(installed).length + 2)
                          + "/" + installed + "G"
                    color: pct >= 90 ? root.red : root.fg
                    font { family: root.font; pixelSize: 13 }
                }

                // Volume: click opens the audio device menu, right click mutes, scroll changes volume
                Text {
                    id: volButton
                    readonly property var audio: Pipewire.defaultAudioSink?.audio
                    readonly property bool open: root.popup === "audio" && root.popupScreen === barWindow.modelData.name
                    visible: !!audio
                    text: !audio ? "" : audio.muted ? "󰝟 mute"
                          : "󰕾 " + Math.round(audio.volume * 100) + "%"
                    color: open || volArea.containsMouse ? root.accent : audio?.muted ? root.dim : root.fg
                    font { family: root.font; pixelSize: 13 }

                    MouseArea {
                        id: volArea
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) parent.audio.muted = !parent.audio.muted
                            else root.togglePopup("audio", barWindow.modelData.name)
                        }
                        onWheel: wheel => {
                            const a = parent.audio
                            a.volume = Math.max(0, Math.min(1, a.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05)))
                        }
                    }
                }

                Text {
                    readonly property var bat: UPower.displayDevice
                    readonly property int pct: Math.round(bat.percentage * 100)
                    // Plugged in = not on battery. UPower.onBattery also covers the Deck's
                    // "pending charge" / "not charging" states near full, which state alone misses.
                    readonly property bool charging: !UPower.onBattery
                                                     || bat.state === UPowerDeviceState.Charging
                                                     || bat.state === UPowerDeviceState.PendingCharge
                                                     || bat.state === UPowerDeviceState.FullyCharged
                    visible: bat.isLaptopBattery
                    text: (charging ? "󰂄 " : pct > 60 ? "󰁹 " : pct > 20 ? "󰁾 " : "󰂃 ") + pct + "%"
                    color: !charging && pct <= 20 ? root.red : root.fg
                    font { family: root.font; pixelSize: 13 }
                }
            }
          }
        }
    }
}
