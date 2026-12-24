//@ pragma UseQApplication
// Minimal Quickshell bar: start menu + workspaces + Spotify picker + music (visualizer, controls) | clock | tray + notifications + memory + battery + quick access menu
// Also draws the desktop wallpaper (Wallpaper.qml) and its picker (WallpaperPicker.qml).
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Notifications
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

    // Which popup is open ("menu", "clipboard", "wallpaper", "tray", "bluetooth", "audio", "media", "keybinds",
    // "notifications", "screenshot", "quick", "deck", "wifi", "spotify" or "") and on which screen.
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
                if (m.keyboard) { root.toggleKeyboard(root.focusedScreen()); return }
                if (!m.active) { root.radialMenu = null; return }
                root.radialItem = m.item; root.radialX = m.x; root.radialY = m.y
                if (m.menu) { root.radialScreen = root.focusedScreen(); root.radialMenu = m.menu }
            }
        }
        stderr: SplitParser { onRead: line => console.log(line) }
        onExited: { root.radialMenu = null; steamRadialRestart.start() }
    }
    Timer { id: steamRadialRestart; interval: 5000; onTriggered: steamRadial.running = true }

    // ---- On-screen keyboard ----
    // OnScreenKeyboard.qml draws it, vkeys (Dotfiles/scripts) types. Not one of the popups: it
    // stays open next to them, so they can be typed in. Screen it is on, "" while closed.
    property string keyboardScreen: ""
    readonly property int keyboardHeight: 310
    function toggleKeyboard(screenName) { keyboardScreen = keyboardScreen ? "" : screenName }
    function sendKey(key, down) { if (vkeys.running) vkeys.write((down ? "1 " : "0 ") + key + "\n") }
    function releaseKeys() { if (vkeys.running) vkeys.write("reset\n") }
    // Height a popup can have between the bar and the keyboard
    function popupRoom(screen) {
        return (screen?.height ?? 660) - 60 - (screen && keyboardScreen === screen.name ? keyboardHeight - 20 : 0)
    }
    Process {
        id: vkeys
        running: true
        stdinEnabled: true
        command: [root.home + "/.local/bin/vkeys"]
        stderr: SplitParser { onRead: line => console.warn("vkeys:", line) }
        onExited: vkeysRestart.start()
    }
    Timer { id: vkeysRestart; interval: 5000; onTriggered: vkeys.running = true }

    // `qs -c minimal ipc call keyboard toggle` (SUPER+K; Steam+X comes in through steamradial)
    IpcHandler {
        target: "keyboard"
        function toggle(): void { root.toggleKeyboard(root.focusedScreen()) }
        function open(): void { root.keyboardScreen = root.focusedScreen() }
        function close(): void { root.keyboardScreen = "" }
    }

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

    // Desktop background visualizer (BackgroundVisualizer.qml in Wallpaper.qml): its own cava
    // with more bars and frames (cava-bg.conf), also only while music plays
    property var bgVizValues: []
    Process {
        running: root.musicPlaying
        command: ["cava", "-p", Quickshell.shellDir + "/cava-bg.conf"]
        stdout: SplitParser {
            onRead: line => root.bgVizValues = line.split(";").filter(v => v !== "").map(Number)
        }
        onRunningChanged: if (!running) root.bgVizValues = []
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

    readonly property string spotifyctl: home + "/.local/bin/spotifyctl"
    // Runs spotifyctl (play … / resume / transfer). If the music plays here (not `remote`, on another
    // device), other players are paused so they don't play over it
    function playSpotify(args, remote = false) {
        if (!remote) pinnedPlayer = null
        for (const p of remote ? [] : Mpris.players.values)
            if (p.isPlaying && p.canPause && !p.dbusName.includes("spotify")) p.pause()
        Quickshell.execDetached([root.spotifyctl].concat(args))
    }

    // Playback on any of the account's devices
    property bool deckMusicShown: false   // set by DeckMenu
    readonly property SpotifyRemote spotify: SpotifyRemote {
        theme: root
        active: root.popup === "spotify" || root.deckMusicShown
    }

    // `qs -c minimal ipc call spotify toggle | resume`
    IpcHandler {
        target: "spotify"
        function toggle(): void { root.togglePopup("spotify", root.focusedScreen()) }
        function close(): void { root.closePopup() }
        function resume(): void { root.playSpotify(["resume"]) }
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

    // ---- Notifications ----
    // This is the desktop's notification server. Every notification stays in the history
    // (trackedNotifications) until it is dismissed here or closed by its app; `toastIds` are
    // the ones also showing as popups right now. The history is lost when the shell restarts.
    property var toastIds: []
    property string toastScreen: ""
    property var notificationTimes: ({})   // id -> Date it arrived
    property int unread: 0
    property bool dnd: false
    readonly property string dndState: stateHome + "/quickshell-minimal/dnd"
    readonly property var notifications: notificationServer.trackedNotifications.values.slice().reverse()
    readonly property var toasts: notifications.filter(n => n && toastIds.includes(n.id)).slice(0, 4)

    NotificationServer {
        id: notificationServer
        keepOnReload: true
        bodyMarkupSupported: true
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true
        onNotification: n => {
            const urgent = n.urgency === NotificationUrgency.Critical
            const panelOpen = root.popup === "notifications"
            // transient = popup only, so there is nothing to do with it when popups are off
            if (n.transient && ((root.dnd && !urgent) || panelOpen)) return
            n.tracked = true
            if (n.lastGeneration) return   // carried over from before a config reload
            root.notificationTimes = Object.assign({}, root.notificationTimes, { [n.id]: new Date() })
            if (panelOpen) return
            root.unread++
            if (!root.dnd || urgent) {
                if (!root.toasts.length) root.toastScreen = root.focusedScreen()
                root.toastIds = root.toastIds.concat(n.id)
            }
            // keep the history bounded
            const all = notificationServer.trackedNotifications.values
            if (all.length > 100) all[0].dismiss()
        }
    }
    onNotificationsChanged: {
        if (unread > notifications.length) unread = notifications.length
    }

    function hideToast(n) {
        if (!n) return
        toastIds = toastIds.filter(id => id !== n.id)
        if (n.transient) Qt.callLater(expireNotification, n.id)   // later: a click still has to run its action
    }
    function expireNotification(id) { notifications.find(n => n.id === id)?.expire() }
    function clearNotifications() {
        for (const n of notifications) n.dismiss()
        toastIds = []
    }
    function setDnd(on) {
        dnd = on
        if (on) toastIds = []
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf "%s\\n" "$2" > "$1"',
                                 "sh", dndState, on ? "on" : "off"])
    }
    function notificationTime(n) {
        const t = n ? notificationTimes[n.id] : null
        if (!t) return ""
        const min = Math.floor((clock.date - t) / 60000)
        return min < 1 ? "now" : min < 60 ? min + "m" : Qt.formatDateTime(t, min < 720 ? "HH:mm" : "ddd HH:mm")
    }
    onPopupChanged: if (popup === "notifications") { unread = 0; toastIds = [] }

    Process {
        running: true
        command: ["cat", root.dndState]
        stdout: StdioCollector { onStreamFinished: root.dnd = text.trim() === "on" }
    }

    // `qs -c minimal ipc call notifications toggle` (SUPER+N), `... dnd` (SUPER+SHIFT+N), `... clearAll`
    IpcHandler {
        target: "notifications"
        function toggle(): void { root.togglePopup("notifications", root.focusedScreen()) }
        function close(): void { root.closePopup() }
        function dnd(): string { root.setDnd(!root.dnd); return root.dnd ? "on" : "off" }
        function clearAll(): void { root.clearNotifications() }
    }

    // ---- Brightness ----
    // Percentages use brightnessctl's -e4 curve, the same as the brightness keys (keys.lua).
    property string backlight: ""
    property int brightnessMax: 0
    property int brightnessRaw: 0
    property int brightnessWanted: -1      // latest value asked for while brightnessctl was still busy
    readonly property int brightness: brightnessMax > 0 ? Math.round(Math.pow(brightnessRaw / brightnessMax, 1 / 4) * 100) : 0
    readonly property string brightnessIcon: brightness > 66 ? "󰃠" : brightness > 33 ? "󰃟" : "󰃞"

    Process {
        running: true
        command: ["brightnessctl", "-m", "-c", "backlight"]   // device,class,current,percent,max
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim().split("\n")[0].split(",")
                if (f.length < 5) return
                root.brightnessRaw = Number(f[2]); root.brightnessMax = Number(f[4]); root.backlight = f[0]
            }
        }
    }
    FileView {
        id: brightnessFile
        path: root.backlight ? "/sys/class/backlight/" + root.backlight + "/brightness" : ""
        watchChanges: true                 // the keys and other programs change it too
        onFileChanged: reload()
        onLoaded: if (!brightnessSetter.running) root.brightnessRaw = Number(text())
    }
    Process {
        id: brightnessSetter
        onExited: {
            if (root.brightnessWanted >= 0) { const p = root.brightnessWanted; root.brightnessWanted = -1; root.setBrightness(p) }
            else brightnessFile.reload()
        }
    }
    // Never below 10%, so the screen can't be made unreadable from the slider
    function setBrightness(percent) {
        if (!backlight) return
        const p = Math.max(10, Math.min(100, Math.round(percent)))
        brightnessRaw = Math.round(Math.pow(p / 100, 4) * brightnessMax)
        if (brightnessSetter.running) { brightnessWanted = p; return }
        brightnessSetter.command = ["brightnessctl", "-q", "-c", "backlight", "-e4", "-n2", "set", p + "%"]
        brightnessSetter.running = true
    }

    // `qs -c minimal ipc call brightness set 60`, `... get`  (the slider is in QuickMenu)
    IpcHandler {
        target: "brightness"
        function set(percent: int): void { root.setBrightness(percent) }
        function get(): int { return root.brightness }
    }

    // ---- Night light ----
    // On while hyprsunset runs; it dies with the shell. The tile is hidden if it isn't installed.
    property bool nightLightAvailable: false
    readonly property bool nightLight: nightLightProcess.running
    function setNightLight(on) { nightLightProcess.running = on }
    Process {
        running: true
        command: ["sh", "-c", "command -v hyprsunset"]
        onExited: code => root.nightLightAvailable = code === 0
    }
    Process { id: nightLightProcess; command: ["hyprsunset", "-t", "4000"] }

    // `qs -c minimal ipc call wifi toggle`
    IpcHandler {
        target: "wifi"
        function toggle(): void { root.togglePopup("wifi", root.focusedScreen()) }
        function close(): void { root.closePopup() }
    }

    // `qs -c minimal ipc call quick toggle` (SUPER+A)
    IpcHandler {
        target: "quick"
        function toggle(): void { root.togglePopup("quick", root.focusedScreen()) }
        function close(): void { root.closePopup() }
    }

    // ---- Game Mode style menu (DeckMenu.qml) ----
    // deckbuttons (Dotfiles/scripts) reports the Deck's "..." button and the bumpers
    signal deckTab(int by)
    Process {
        id: deckButtons
        running: true
        command: [root.home + "/.local/bin/deckbuttons"]
        stdout: SplitParser {
            onRead: line => {
                if (line === "quick") root.toggleDeck()
                else if (line === "l1") root.deckTab(-1)
                else if (line === "r1") root.deckTab(1)
            }
        }
        stderr: SplitParser { onRead: line => console.log(line) }
        onExited: deckButtonsRestart.start()
    }
    Timer { id: deckButtonsRestart; interval: 5000; onTriggered: deckButtons.running = true }
    function toggleDeck() { togglePopup("deck", focusedScreen()) }

    // `qs -c minimal ipc call deck toggle` (SUPER+SHIFT+A)
    IpcHandler {
        target: "deck"
        function toggle(): void { root.toggleDeck() }
        function close(): void { root.closePopup() }
    }

    // `qs -c minimal ipc call screenshot toggle` (SUPER+SHIFT+S)
    IpcHandler {
        target: "screenshot"
        function toggle(): void { root.togglePopup("screenshot", root.focusedScreen()) }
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
            vizValues: root.bgVizValues
            vizActive: root.musicPlaying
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
            button: quickButton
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

          OnScreenKeyboard {
            id: keyboardWindow
            screen: perScreen.modelData
            theme: root
            open: root.keyboardScreen === perScreen.modelData.name
            onCloseRequested: root.keyboardScreen = ""
          }

          MediaPanel {
            theme: root
            bar: barWindow
            button: mediaRow
            visible: root.popup === "media" && root.popupScreen === perScreen.modelData.name
            onCloseRequested: root.closePopup()
          }

          SpotifyMenu {
            screen: perScreen.modelData
            theme: root
            bar: barWindow
            button: spotifyRow
            visible: root.popup === "spotify" && root.popupScreen === perScreen.modelData.name
            onCloseRequested: root.closePopup()
          }

          AudioMenu {
            theme: root
            bar: barWindow
            button: quickButton
            visible: root.popup === "audio" && root.popupScreen === perScreen.modelData.name
            onCloseRequested: root.closePopup()
          }

          NotificationPopups {
            screen: perScreen.modelData
            theme: root
            toasts: root.toasts
            visible: root.toasts.length > 0 && root.toastScreen === perScreen.modelData.name
          }

          NotificationPanel {
            screen: perScreen.modelData
            theme: root
            bar: barWindow
            button: bellButton
            notifications: root.notifications
            visible: root.popup === "notifications" && root.popupScreen === perScreen.modelData.name
            onCloseRequested: root.closePopup()
          }

          WifiMenu {
            screen: perScreen.modelData
            theme: root
            bar: barWindow
            button: quickButton
            visible: root.popup === "wifi" && root.popupScreen === perScreen.modelData.name
            onCloseRequested: root.closePopup()
          }

          QuickMenu {
            screen: perScreen.modelData
            theme: root
            bar: barWindow
            visible: root.popup === "quick" && root.popupScreen === perScreen.modelData.name
            onCloseRequested: root.closePopup()
          }

          DeckMenu {
            id: deckMenu
            screen: perScreen.modelData
            theme: root
            bar: barWindow
            visible: root.popup === "deck" && root.popupScreen === perScreen.modelData.name
            onCloseRequested: root.closePopup()
            Connections {
                target: root
                function onDeckTab(by) { deckMenu.stepTab(by) }
            }
          }

          ScreenshotMenu {
            screen: perScreen.modelData
            theme: root
            bar: barWindow
            visible: root.popup === "screenshot" && root.popupScreen === perScreen.modelData.name
            onCloseRequested: root.closePopup()
          }

          PanelWindow {
            id: barWindow
            readonly property var modelData: perScreen.modelData
            readonly property var keyboard: keyboardWindow   // for the popups' focus grabs
            screen: modelData

            anchors { top: true; left: true; right: true }
            implicitHeight: 28
            color: root.bg

            // Start button
            Rectangle {
                id: startButton
                readonly property bool open: root.popup === "menu" && root.popupScreen === barWindow.modelData.name
                anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
                width: 26; height: 22; radius: 0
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

            // Workspaces on this bar's monitor, with the one it is showing highlighted
            Row {
                id: workspaceRow
                anchors { left: startButton.right; leftMargin: 8; verticalCenter: parent.verticalCenter }
                spacing: 4

                Repeater {
                    model: Hyprland.workspaces

                    Rectangle {
                        required property HyprlandWorkspace modelData
                        visible: modelData.id > 0   // hide special workspaces
                            && modelData.monitor?.name === barWindow.modelData.name
                        width: modelData.active ? 28 : 18
                        height: 18
                        radius: 0
                        color: modelData.active ? root.accent : root.surface
                        Behavior on width { NumberAnimation { duration: 150 } }

                        Text {
                            anchors.centerIn: parent
                            text: modelData.id
                            color: modelData.active ? root.bg : root.fg
                            font { family: root.font; pixelSize: 11; bold: true }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: modelData.activate()
                        }
                    }
                }
            }

            // Spotify: pick something to play, plus a play button while no player is open
            Row {
                id: spotifyRow
                readonly property bool open: root.popup === "spotify" && root.popupScreen === barWindow.modelData.name
                anchors { left: workspaceRow.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
                spacing: 10

                Text {
                    text: "󰓇"
                    color: spotifyRow.open || spotifyArea.containsMouse ? root.accent : root.fg
                    font { family: root.font; pixelSize: 15 }
                    MouseArea {
                        id: spotifyArea
                        anchors { fill: parent; margins: -4 }
                        hoverEnabled: true
                        onClicked: root.togglePopup("spotify", barWindow.modelData.name)
                    }
                }
                Text {
                    visible: !root.activePlayer
                    text: "󰐊"
                    color: resumeArea.containsMouse ? root.accent : root.fg
                    font { family: root.font; pixelSize: 15 }
                    MouseArea {
                        id: resumeArea
                        anchors { fill: parent; margins: -4 }
                        hoverEnabled: true
                        onClicked: root.playSpotify(["resume"])
                    }
                }
            }

            // Music: visualizer + title (click: media panel) + previous / play-pause / next
            Row {
                id: mediaRow
                readonly property var player: root.activePlayer
                readonly property bool open: root.popup === "media" && root.popupScreen === barWindow.modelData.name
                visible: !!player
                anchors { left: spotifyRow.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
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
                            width: 22; height: 22; radius: 0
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
                                // symbolic icons (Deskflow) are one dark colour meant to be tinted by the
                                // panel: paint them in the text colour or they vanish on the bar
                                layer.enabled: /-symbolic($|\?)/.test(trayItem.modelData.icon)
                                layer.effect: MultiEffect {
                                    brightness: 1
                                    colorization: 1
                                    colorizationColor: root.fg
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

                // Notifications: click opens the history, right click toggles do not disturb
                Text {
                    id: bellButton
                    readonly property bool open: root.popup === "notifications" && root.popupScreen === barWindow.modelData.name
                    text: (root.dnd ? "󰂛" : "󰂚") + (root.unread ? " " + root.unread : "")
                    color: open || bellArea.containsMouse || (root.unread && !root.dnd) ? root.accent
                           : root.dnd ? root.dim : root.fg
                    font { family: root.font; pixelSize: 14 }

                    MouseArea {
                        id: bellArea
                        anchors { fill: parent; margins: -4 }
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) root.setDnd(!root.dnd)
                            else root.togglePopup("notifications", barWindow.modelData.name)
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

                // Quick access menu (also has Bluetooth, volume, brightness and the wallpaper picker)
                Text {
                    id: quickButton
                    readonly property bool open: root.popup === "quick" && root.popupScreen === barWindow.modelData.name
                    text: "󰘮"
                    color: open || quickArea.containsMouse ? root.accent : root.fg
                    font { family: root.font; pixelSize: 15 }

                    MouseArea {
                        id: quickArea
                        anchors { fill: parent; margins: -6 }
                        hoverEnabled: true
                        onClicked: root.togglePopup("quick", barWindow.modelData.name)
                    }
                }
            }
          }
        }
    }
}
