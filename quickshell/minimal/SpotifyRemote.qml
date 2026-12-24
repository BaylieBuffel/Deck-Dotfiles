// Spotify playback on any device of the account (phone, desktop, this one), through `spotifyctl`.
// One shared instance in shell.qml (`theme.spotify`), used by SpotifyMenu and DeckMenu's music tab.
// It only asks Spotify for news while `active`.
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: remote

    required property var theme
    required property bool active

    property var player: null    // `spotifyctl player`, null until loaded
    property string chosen: ""   // device picked since the menu was opened
    readonly property var devices: player?.devices ?? []
    // Where buttons and picked songs go: the picked device, else the one playing, else this one
    readonly property string target: {
        if (chosen) return chosen
        if (!player) return "auto"
        return player.playing ? devices.find(d => d.active)?.id ?? "local" : "local"
    }
    readonly property bool elsewhere: target !== "local" && target !== "auto"
    readonly property var targetDevice: device(target)
    readonly property bool hasVolume: typeof targetDevice?.volume === "number"
    property real volume: 0

    function device(id) { return devices.find(d => d.id === id) ?? null }
    function icon(id) {
        return ({ Smartphone: "󰄜", Tablet: "󰓶", Computer: "󰍹", TV: "󰔂" })[device(id)?.type] ?? "󰓃"
    }

    function changed() {
        poll.stale = playerFetch.running   // an answer already on its way is from before the change
        settle.restart()
    }
    function control(action) {
        const dev = target
        chosen = dev   // pausing shouldn't move the target to this device
        if (action === "pause" || action === "resume")
            player = Object.assign({}, player, { playing: action === "resume" })
        Quickshell.execDetached([theme.spotifyctl, "control", action, dev])
        changed()
    }
    function togglePlaying() { control(player?.playing ? "pause" : "resume") }
    function pickDevice(dev) {
        if (dev === target) { chosen = dev; return }
        const move = player?.playing ?? false
        volumeSend.stop()
        chosen = dev
        if (!move) return
        theme.playSpotify(["transfer", dev], dev !== "local")
        changed()
    }
    function setVolume(v) { volume = v; volumeSend.restart() }
    function play(uri, context) { theme.playSpotify(["play", uri, context, target], elsewhere) }

    onTargetDeviceChanged: if (!volumeSend.running && !settle.running) volume = (targetDevice?.volume ?? 0) / 100

    // Start afresh when a menu opens, but not when going from one menu to the other
    property real closedAt: 0
    onActiveChanged: {
        if (!active) closedAt = Date.now()
        else if (Date.now() - closedAt > 1000) { chosen = ""; player = null }
    }

    Process {
        id: playerFetch
        command: [remote.theme.spotifyctl, "player"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (poll.stale || settle.running || volumeSend.running) { poll.stale = false; return }
                try {
                    const r = JSON.parse(text)
                    if (!r.error) remote.player = r
                    else if (r.login) remote.player = null
                } catch (e) {}
            }
        }
    }
    Timer {
        id: poll
        property bool stale: false
        running: remote.active
        interval: 5000
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!settle.running) playerFetch.running = true
    }
    // Spotify takes a moment to report a change
    Timer { id: settle; interval: 1200; onTriggered: if (remote.active) playerFetch.running = true }
    Timer {
        id: volumeSend
        interval: 250
        onTriggered: {
            Quickshell.execDetached([remote.theme.spotifyctl, "volume", String(Math.round(remote.volume * 100)), remote.target])
            remote.changed()
        }
    }
}
