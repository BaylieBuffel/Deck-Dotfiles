// Game Mode style quick access menu: a panel along the right edge with tabs for notifications,
// settings, performance and music. Opened with the Deck's "..." button (scripts/deckbuttons),
// SUPER+SHIFT+A or `qs -c minimal ipc call deck toggle`.
//   D-pad / arrows   up and down pick a row, left and right change a slider; elsewhere left
//                    goes to the tabs and right comes back
//   A / Enter        switch or open the row        B / Escape   close
//   L1, R1 / Tab     previous, next tab            Y / Space    dismiss a notification
// Performance settings go through steamosctl (SteamOS Manager), like Game Mode's own.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Wayland

PanelWindow {
    id: popup

    required property var theme
    required property var bar
    signal closeRequested()

    anchors { top: true; right: true; bottom: true }
    exclusiveZone: 0
    color: "transparent"
    implicitWidth: 420

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-deck"

    HyprlandFocusGrab {
        active: popup.visible
        windows: [popup, popup.bar, popup.bar.keyboard]
        onCleared: popup.closeRequested()
    }

    onVisibleChanged: if (visible) { current = null; tabsPicked = false; keys.forceActiveFocus() }

    // ---- Tabs ----
    readonly property var tabs: [
        { icon: "󰂚", title: "Notifications" },
        { icon: "󰒓", title: "Quick settings" },
        { icon: "󰓅", title: "Performance" },
        { icon: "󰎆", title: "Music" },
    ]
    property int tab: 1                 // the last one is kept until the shell restarts
    property bool tabsPicked: false         // the D-pad is on the tab strip
    function showTab(i) { tab = (i + tabs.length) % tabs.length; current = null; flick.contentY = 0 }
    function stepTab(by) { if (visible) showTab(tab + by) }

    // ---- Moving through the rows ----
    // The picked row, null until the D-pad or arrows are used
    property Item current: null

    function rows() {
        const found = []
        const visit = item => {
            if (!item.visible) return
            if (item.isRow) { if (item.enabled) found.push(item); return }
            for (const child of item.children) visit(child)
        }
        visit(page)
        // a repeater's items aren't always in screen order
        return found.sort((a, b) => a.mapToItem(page, 0, 0).y - b.mapToItem(page, 0, 0).y)
    }
    function moveRow(by) {
        const all = rows()
        if (!all.length) return
        const i = all.indexOf(current)
        current = i < 0 ? all[0] : all[Math.max(0, Math.min(all.length - 1, i + by))]
        const y = current.mapToItem(page, 0, 0).y
        if (current === all[0]) flick.contentY = 0
        else if (y < flick.contentY) flick.contentY = y
        else if (y + current.height > flick.contentY + flick.height)
            flick.contentY = y + current.height - flick.height
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            event.accepted = true
            switch (event.key) {
            case Qt.Key_Escape: popup.closeRequested(); break
            case Qt.Key_Tab: popup.stepTab(1); break
            case Qt.Key_Backtab: popup.stepTab(-1); break
            case Qt.Key_Up: if (popup.tabsPicked) popup.stepTab(-1); else popup.moveRow(-1); break
            case Qt.Key_Down: if (popup.tabsPicked) popup.stepTab(1); else popup.moveRow(1); break
            case Qt.Key_Left:
                if (!popup.tabsPicked && !popup.current?.adjust(-1)) { popup.tabsPicked = true; popup.current = null }
                break
            case Qt.Key_Right:
                if (popup.tabsPicked) { popup.tabsPicked = false; popup.moveRow(0) }
                else popup.current?.adjust(1)
                break
            case Qt.Key_Return:
            case Qt.Key_Enter:
                if (popup.tabsPicked) { popup.tabsPicked = false; popup.moveRow(0) }
                else if (!event.isAutoRepeat) popup.current?.activate()
                break
            case Qt.Key_Space: if (!event.isAutoRepeat) popup.current?.secondary(); break
            default: event.accepted = false
            }
        }
    }

    // ---- State ----
    readonly property var wifiNetwork: Networking.devices.values.find(d => d.type === DeviceType.Wifi)
        ?.networks.values.find(n => n.connected) ?? null
    readonly property bool hasWifi: Networking.devices.values.some(d => d.type === DeviceType.Wifi)
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var btConnected: adapter?.devices?.values.filter(d => d.connected) ?? []
    readonly property var audio: Pipewire.defaultAudioSink?.audio ?? null
    readonly property var battery: UPower.displayDevice
    readonly property var player: theme.activePlayer
    readonly property bool showingPerf: visible && tab === 2
    readonly property bool showingMusic: visible && tab === 3
    onShowingMusicChanged: theme.deckMusicShown = showingMusic

    // The music tab is about Spotify on another device when that was picked or is playing (and
    // nothing plays here), or when there is no player here
    readonly property var spotify: theme.spotify
    readonly property bool remote: !!spotify.player?.title
        && (!player || (spotify.chosen ? spotify.elsewhere : spotify.elsewhere && !theme.musicPlaying))

    readonly property var profiles: [PowerProfile.PowerSaver, PowerProfile.Balanced]
        .concat(PowerProfiles.hasPerformanceProfile ? [PowerProfile.Performance] : [])
    function stepProfile(by) {
        const n = profiles.length
        PowerProfiles.profile = profiles[(profiles.indexOf(PowerProfiles.profile) + by + n) % n]
    }

    function duration(s) {
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60)
        return h > 0 ? h + "h " + m + "m" : m + "m"
    }

    // Temperatures and fan speed, only while they are shown
    property var sensors: ({})
    Timer {
        running: popup.showingPerf
        interval: 2000; repeat: true; triggeredOnStart: true
        onTriggered: sensorReader.running = true
    }
    Process {
        id: sensorReader
        command: ["sh", "-c", 'for d in /sys/class/hwmon/*; do case $(cat "$d/name") in '
            + 'k10temp) echo "cpu $(cat "$d/temp1_input")";; '
            + 'amdgpu) echo "gpu $(cat "$d/temp1_input")";; '
            + 'steamdeck_hwmon) echo "fan $(cat "$d/fan1_input")";; esac; done']
        stdout: StdioCollector {
            onStreamFinished: {
                const s = {}
                for (const line of text.trim().split("\n")) {
                    const [name, value] = line.split(" ")
                    if (value) s[name] = Number(value)
                }
                popup.sensors = s
            }
        }
    }

    // SteamOS Manager's settings. `perf` is empty if it isn't running, which hides them.
    property var perf: ({})
    onShowingPerfChanged: if (showingPerf) readPerf()
    function readPerf() { if (!perfReader.running) perfReader.running = true }
    Process {
        id: perfReader
        command: ["steamosctl", "get-all-properties"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (popup.perfBusy) return      // out of date already
                const get = name => text.match(new RegExp("\\." + name + ": (?:uint32 )?\"?([^\"\\n]*)"))?.[1]
                const p = {}
                if (get("TdpLimit")) {
                    p.tdp = Number(get("TdpLimit")); p.tdpMin = Number(get("TdpLimitMin")); p.tdpMax = Number(get("TdpLimitMax"))
                }
                if (get("GpuPerformanceLevel")) {
                    p.gpuManual = get("GpuPerformanceLevel") === "manual"
                    p.gpu = Number(get("ManualGpuClock")); p.gpuMin = Number(get("ManualGpuClockMin")); p.gpuMax = Number(get("ManualGpuClockMax"))
                }
                if (get("CpuBoostState")) p.boost = get("CpuBoostState") === "1"
                popup.perf = p
            }
        }
    }

    // Changes show at once and are sent one at a time; while a slider moves only the newest
    // value of each setting is kept. Afterwards the real values are read back.
    property var perfQueue: ({})        // steamosctl command -> value
    readonly property bool perfBusy: perfSetter.running || perfDelay.running
    function setPerf(change, command, value) {
        perf = Object.assign({}, perf, change)
        perfQueue = Object.assign({}, perfQueue, { [command]: String(value) })
        perfDelay.restart()
    }
    function sendPerf() {
        if (perfSetter.running) return      // continues when it is done
        const command = Object.keys(perfQueue)[0]
        if (!command) { readPerf(); return }
        const value = perfQueue[command]
        const rest = Object.assign({}, perfQueue)
        delete rest[command]
        perfQueue = rest
        perfSetter.command = ["steamosctl", command, value]
        perfSetter.running = true
    }
    Timer { id: perfDelay; interval: 150; onTriggered: popup.sendPerf() }
    Process {
        id: perfSetter
        stderr: SplitParser { onRead: line => console.warn("steamosctl:", line) }
        onExited: Qt.callLater(popup.sendPerf)
    }

    // MPRIS doesn't push position updates: poll while visible and playing
    Timer {
        running: popup.visible && popup.tab === 3 && popup.theme.musicPlaying
        interval: 500; repeat: true
        onTriggered: popup.player?.positionChanged()
    }
    function time(s) {
        s = Math.max(0, Math.floor(s))
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
    }

    // ---- Building blocks ----
    component Label: Text {
        color: popup.theme.fg
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: popup.theme.font; pixelSize: 13 }
    }

    // Anything the D-pad can pick. adjust() is left/right and says whether it did something.
    component BaseRow: Rectangle {
        id: base
        readonly property bool isRow: true
        readonly property bool picked: popup.current === base
        property bool hoverable: true
        signal clicked()
        signal dismissed()
        function activate() { clicked() }
        function secondary() { dismissed() }
        function adjust(by) { return false }
        Layout.fillWidth: true
        implicitHeight: 48
        radius: 0
        color: picked || (hoverable && baseArea.containsMouse) ? popup.theme.surface2 : popup.theme.surface
        MouseArea {
            id: baseArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: base.clicked()
        }
        Rectangle {
            visible: base.picked
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: 3
            color: popup.theme.accent
            z: 1
        }
    }

    // Icon, title and detail with a switch and/or an arrow. With an arrow only, the row opens
    // something; with both, the arrow is a tap target of its own.
    component SwitchRow: BaseRow {
        id: sw
        property string icon
        property string title
        property string detail
        property bool toggle: false
        property bool on: false
        property bool more: false
        signal moreClicked()
        RowLayout {
            anchors { fill: parent; leftMargin: 14; rightMargin: 12 }
            spacing: 12
            Label {
                Layout.preferredWidth: 22
                text: sw.icon
                color: popup.theme.accent
                font.pixelSize: 18
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Label { Layout.fillWidth: true; text: sw.title }
                Label {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: sw.detail
                    opacity: 0.7
                    font.pixelSize: 10
                }
            }
            Rectangle {
                visible: sw.toggle
                implicitWidth: 40; implicitHeight: 20; radius: 0
                color: sw.on ? popup.theme.accent : popup.theme.bg
                Rectangle {
                    width: 16; height: 16; radius: 0
                    y: 2
                    x: sw.on ? 22 : 2
                    color: sw.on ? popup.theme.bg : popup.theme.dim
                    Behavior on x { NumberAnimation { duration: 100 } }
                }
            }
            Label {
                visible: sw.more
                text: "󰅂"
                font.pixelSize: 20
                MouseArea {
                    anchors { fill: parent; margins: -12 }
                    enabled: sw.toggle
                    onClicked: sw.moreClicked()
                }
            }
        }
    }

    component SliderRow: BaseRow {
        id: sl
        property string icon
        property string title
        property string valueText: Math.round(value * 100) + "%"
        property alias value: level.value
        property alias muted: level.muted
        property alias step: level.step
        signal moved(real value)
        hoverable: false
        implicitHeight: 62
        function adjust(by) { level.move(level.shown + by * level.step); return true }
        ColumnLayout {
            anchors { fill: parent; leftMargin: 14; rightMargin: 14; topMargin: 6; bottomMargin: 6 }
            spacing: 2
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Label {
                    Layout.preferredWidth: 22
                    text: sl.icon
                    color: sl.muted ? popup.theme.red : popup.theme.accent
                    font.pixelSize: 18
                }
                Label { Layout.fillWidth: true; text: sl.title }
                Label { text: sl.valueText; font.pixelSize: 12 }
            }
            LevelSlider {
                id: level
                Layout.fillWidth: true
                theme: popup.theme
                onMoved: v => sl.moved(v)
            }
        }
    }

    component Stat: Rectangle {
        id: stat
        property string label
        property string value
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 50
        radius: 0
        color: popup.theme.surface
        Column {
            anchors.centerIn: parent
            spacing: 2
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: stat.value; font.bold: true }
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: stat.label; opacity: 0.7; font.pixelSize: 10 }
        }
    }

    component Page: ColumnLayout {
        width: parent?.width ?? 0
        spacing: 6
    }

    // ---- Pages ----
    Component {
        id: notificationsPage
        Page {
            SwitchRow {
                icon: popup.theme.dnd ? "󰂛" : "󰂚"
                title: "Do not disturb"
                toggle: true
                on: popup.theme.dnd
                onClicked: popup.theme.setDnd(!popup.theme.dnd)
            }
            SwitchRow {
                visible: popup.theme.notifications.length > 0
                icon: "󰃢"
                title: "Clear all"
                onClicked: { popup.current = null; popup.theme.clearNotifications() }
            }
            Label {
                visible: popup.theme.notifications.length === 0
                Layout.fillWidth: true
                Layout.topMargin: 40
                horizontalAlignment: Text.AlignHCenter
                text: "No notifications"
                color: popup.theme.dim
            }
            Repeater {
                model: ScriptModel { values: popup.theme.notifications }
                BaseRow {
                    id: entry
                    required property var modelData
                    implicitHeight: card.implicitHeight
                    // the card handles taps itself, this is for the D-pad
                    onClicked: {
                        const action = card.defaultAction
                        if (action) { popup.closeRequested(); action.invoke() }
                    }
                    onDismissed: { popup.moveRow(-1); modelData?.dismiss() }
                    NotificationCard {
                        id: card
                        width: parent.width
                        height: implicitHeight
                        theme: popup.theme
                        notif: entry.modelData
                        bodyLines: 6
                        color: entry.picked || hovered ? popup.theme.surface2 : popup.theme.surface
                        onClicked: if (defaultAction) popup.closeRequested()
                    }
                }
            }
        }
    }

    Component {
        id: settingsPage
        Page {
            SliderRow {
                visible: popup.theme.brightnessMax > 0
                icon: popup.theme.brightnessIcon
                title: "Brightness"
                value: popup.theme.brightness / 100
                onMoved: v => popup.theme.setBrightness(v * 100)
            }
            SliderRow {
                visible: !!popup.audio
                icon: muted ? "󰝟" : "󰕾"
                title: muted ? "Volume (muted)" : "Volume"
                value: popup.audio?.volume ?? 0
                muted: popup.audio?.muted ?? false
                onMoved: v => popup.audio.volume = v
                onClicked: popup.audio.muted = !popup.audio.muted
            }
            SwitchRow {
                icon: "󰓃"
                title: "Audio devices"
                detail: Pipewire.defaultAudioSink?.description ?? ""
                more: true
                onClicked: popup.theme.openPopup("audio", popup.screen.name)
            }
            SwitchRow {
                visible: popup.hasWifi
                icon: Networking.wifiEnabled ? "󰤨" : "󰤭"
                title: "Wi-Fi"
                detail: !Networking.wifiEnabled ? "Off" : popup.wifiNetwork?.name ?? "Not connected"
                more: true
                onClicked: popup.theme.openPopup("wifi", popup.screen.name)
            }
            SwitchRow {
                visible: !!popup.adapter
                icon: popup.adapter?.enabled ? "󰂯" : "󰂲"
                title: "Bluetooth"
                detail: !popup.adapter?.enabled ? "Off" : popup.btConnected.map(d => d.name).join(", ") || "On"
                toggle: true
                on: popup.adapter?.enabled ?? false
                more: true
                onClicked: popup.adapter.enabled = !popup.adapter.enabled
                onMoreClicked: popup.theme.openPopup("bluetooth", popup.screen.name)
            }
            SwitchRow {
                visible: popup.theme.nightLightAvailable
                icon: "󰖔"
                title: "Night light"
                toggle: true
                on: popup.theme.nightLight
                onClicked: popup.theme.setNightLight(!popup.theme.nightLight)
            }
            SwitchRow {
                icon: "󰌌"
                title: "On-screen keyboard"
                toggle: true
                on: popup.theme.keyboardScreen !== ""
                onClicked: { popup.theme.toggleKeyboard(popup.screen.name); popup.closeRequested() }
            }
            SwitchRow {
                icon: "󰩭"
                title: "Screenshot"
                more: true
                onClicked: popup.theme.openPopup("screenshot", popup.screen.name)
            }
            SwitchRow {
                icon: "󰐥"
                title: "Power and more"
                more: true
                onClicked: popup.theme.openPopup("quick", popup.screen.name)
            }
        }
    }

    Component {
        id: performancePage
        Page {
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Stat {
                    visible: popup.battery.isLaptopBattery
                    label: {
                        const b = popup.battery
                        if (UPower.onBattery) return b.timeToEmpty > 0 ? popup.duration(b.timeToEmpty) + " left" : "Battery"
                        return b.timeToFull > 0 ? popup.duration(b.timeToFull) + " to full" : "Plugged in"
                    }
                    value: Math.round(popup.battery.percentage * 100) + "%"
                }
                Stat {
                    visible: popup.battery.isLaptopBattery
                    label: UPower.onBattery ? "Power use" : "Charging"
                    value: Math.abs(popup.battery.changeRate).toFixed(1) + " W"
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Stat { visible: "cpu" in popup.sensors; label: "CPU"; value: Math.round(popup.sensors.cpu / 1000) + "°C" }
                Stat { visible: "gpu" in popup.sensors; label: "GPU"; value: Math.round(popup.sensors.gpu / 1000) + "°C" }
                Stat { visible: "fan" in popup.sensors; label: "Fan"; value: popup.sensors.fan > 0 ? popup.sensors.fan + " rpm" : "Off" }
            }
            SwitchRow {
                readonly property int profile: PowerProfiles.profile
                icon: profile === PowerProfile.PowerSaver ? "󰌪" : profile === PowerProfile.Performance ? "󰓅" : "󰾅"
                title: "Power mode"
                detail: profile === PowerProfile.PowerSaver ? "Power saver"
                        : profile === PowerProfile.Performance ? "Performance" : "Balanced"
                onClicked: popup.stepProfile(1)
            }
            SliderRow {
                visible: "tdp" in popup.perf
                readonly property real range: popup.perf.tdpMax - popup.perf.tdpMin || 1
                icon: "󱐋"
                title: "Power limit (TDP)"
                valueText: (popup.perf.tdp ?? 0) + " W"
                value: (popup.perf.tdp - popup.perf.tdpMin) / range || 0
                step: 1 / range
                onMoved: v => {
                    const w = Math.round(popup.perf.tdpMin + v * range)
                    if (w !== popup.perf.tdp) popup.setPerf({ tdp: w }, "set-tdp-limit", w)
                }
            }
            SwitchRow {
                visible: "gpuManual" in popup.perf
                icon: "󰢮"
                title: "Fixed GPU clock"
                detail: popup.perf.gpuManual ? "On" : "Automatic"
                toggle: true
                on: popup.perf.gpuManual ?? false
                onClicked: popup.setPerf({ gpuManual: !on }, "set-gpu-performance-level", on ? "auto" : "manual")
            }
            SliderRow {
                visible: popup.perf.gpuManual ?? false
                readonly property real range: popup.perf.gpuMax - popup.perf.gpuMin || 1
                icon: "󰾆"
                title: "GPU clock"
                valueText: (popup.perf.gpu ?? 0) + " MHz"
                value: (popup.perf.gpu - popup.perf.gpuMin) / range || 0
                step: 100 / range
                onMoved: v => {
                    const mhz = Math.round((popup.perf.gpuMin + v * range) / 100) * 100
                    if (mhz !== popup.perf.gpu) popup.setPerf({ gpu: mhz }, "set-manual-gpu-clock", mhz)
                }
            }
            SwitchRow {
                visible: "boost" in popup.perf
                icon: "󰻠"
                title: "CPU boost"
                toggle: true
                on: popup.perf.boost ?? false
                onClicked: popup.setPerf({ boost: !on }, "set-cpu-boost-state", on ? "disabled" : "enabled")
            }
        }
    }

    Component {
        id: musicPage
        Page {
            Rectangle {
                visible: popup.remote || !!popup.player
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 200; implicitHeight: 200; radius: 0
                color: popup.theme.surface
                Label {
                    anchors.centerIn: parent
                    visible: art.status !== Image.Ready
                    text: "󰎆"
                    color: popup.theme.dim
                    font.pixelSize: 56
                }
                Image {
                    id: art
                    anchors.fill: parent
                    source: (popup.remote ? popup.spotify.player.art : popup.player?.trackArtUrl) ?? ""
                    sourceSize { width: 400; height: 400 }
                    fillMode: Image.PreserveAspectCrop
                    clip: true
                    asynchronous: true
                }
            }
            Label {
                Layout.fillWidth: true
                Layout.topMargin: popup.remote || popup.player ? 6 : 40
                horizontalAlignment: Text.AlignHCenter
                text: popup.remote ? popup.spotify.player.title : !popup.player ? "Nothing playing" : popup.player.trackTitle || popup.player.identity
                color: popup.remote || popup.player ? popup.theme.fg : popup.theme.dim
                font.bold: popup.remote || !!popup.player
            }
            Label {
                Layout.fillWidth: true
                visible: text !== ""
                horizontalAlignment: Text.AlignHCenter
                text: (popup.remote ? popup.spotify.player.sub : popup.player?.trackArtist) ?? ""
                color: popup.theme.accent
                font.pixelSize: 12
            }
            SliderRow {
                visible: !popup.remote && !!popup.player && popup.player.lengthSupported && popup.player.length > 0
                enabled: popup.player?.canSeek ?? false
                readonly property real length: popup.player?.length || 1
                icon: "󰔛"
                title: popup.time(popup.player?.position ?? 0)
                valueText: popup.time(length)
                value: (popup.player?.position ?? 0) / length
                step: 10 / length
                onMoved: v => popup.player.position = v * length
            }
            SwitchRow {
                readonly property bool playing: popup.remote ? popup.spotify.player.playing : popup.theme.musicPlaying
                visible: popup.remote || !!popup.player
                enabled: popup.remote || (popup.player?.canTogglePlaying ?? false)
                icon: playing ? "󰏤" : "󰐊"
                title: playing ? "Pause" : "Play"
                onClicked: popup.remote ? popup.spotify.togglePlaying() : popup.player.togglePlaying()
            }
            SwitchRow {
                visible: (popup.remote ? popup.spotify.player.canNext : popup.player?.canGoNext) ?? false
                icon: "󰒭"
                title: "Next"
                onClicked: popup.remote ? popup.spotify.control("next") : popup.player.next()
            }
            SwitchRow {
                visible: (popup.remote ? popup.spotify.player.canPrevious : popup.player?.canGoPrevious) ?? false
                icon: "󰒮"
                title: "Previous"
                onClicked: popup.remote ? popup.spotify.control("previous") : popup.player.previous()
            }
            SliderRow {
                visible: popup.remote && popup.spotify.hasVolume
                icon: "󰕾"
                title: "Volume on " + (popup.spotify.targetDevice?.name ?? "")
                value: popup.spotify.volume
                onMoved: v => popup.spotify.setVolume(v)
            }
            SwitchRow {
                icon: "󰓇"
                title: "Pick from Spotify"
                more: true
                onClicked: popup.theme.openPopup("spotify", popup.screen.name)
            }
            Label {
                visible: popup.spotify.devices.length > 0
                Layout.topMargin: 8
                text: "Play Spotify on"
                color: popup.theme.dim
                font.pixelSize: 11
            }
            Repeater {
                // ids, so that rows stay (and stay picked) when the rest is refreshed
                model: ScriptModel { values: popup.spotify.devices.map(d => d.id) }
                SwitchRow {
                    required property string modelData
                    icon: popup.spotify.icon(modelData)
                    title: popup.spotify.device(modelData)?.name ?? ""
                    toggle: true
                    on: modelData === popup.spotify.target
                    onClicked: popup.spotify.pickDevice(modelData)
                }
            }
        }
    }

    // ---- Layout ----
    Rectangle {
        anchors.fill: parent
        radius: 0
        color: popup.theme.bg
        border { width: 2; color: popup.theme.surface }

        // Tab strip
        Column {
            id: strip
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 2 }
            width: 56
            Repeater {
                model: popup.tabs
                Rectangle {
                    id: tabButton
                    required property var modelData
                    required property int index
                    readonly property bool active: popup.tab === index
                    width: strip.width; height: 56; radius: 0
                    color: active ? (popup.tabsPicked ? popup.theme.accent : popup.theme.surface)
                           : tabArea.containsMouse ? popup.theme.surface2 : "transparent"
                    Label {
                        anchors.centerIn: parent
                        text: tabButton.modelData.icon
                        color: !tabButton.active ? popup.theme.fg : popup.tabsPicked ? popup.theme.bg : popup.theme.accent
                        font.pixelSize: 22
                    }
                    Rectangle {     // unread notifications
                        visible: tabButton.index === 0 && popup.theme.unread > 0
                        anchors { right: parent.right; top: parent.top; margins: 12 }
                        width: 8; height: 8; radius: 0
                        color: popup.theme.red
                    }
                    MouseArea {
                        id: tabArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: { popup.tabsPicked = false; popup.showTab(tabButton.index) }
                    }
                }
            }
        }
        Rectangle {
            anchors { left: strip.right; top: parent.top; bottom: parent.bottom }
            width: 2
            color: popup.theme.surface
        }

        Label {
            id: heading
            anchors { left: strip.right; right: parent.right; top: parent.top; margins: 14; leftMargin: 16 }
            text: popup.tabs[popup.tab].title
            font { pixelSize: 16; bold: true }
        }

        Flickable {
            id: flick
            anchors {
                left: strip.right; right: parent.right; top: heading.bottom; bottom: parent.bottom
                leftMargin: 14; rightMargin: 12; topMargin: 12; bottomMargin: 12
            }
            clip: true
            contentHeight: page.height
            boundsBehavior: Flickable.StopAtBounds
            Loader {
                id: page
                width: flick.width
                active: popup.visible
                sourceComponent: [notificationsPage, settingsPage, performancePage, musicPage][popup.tab]
            }
        }
    }

    // seen once the notifications tab is showing
    readonly property bool seen: visible && tab === 0
    onSeenChanged: if (seen) theme.unread = 0
}
