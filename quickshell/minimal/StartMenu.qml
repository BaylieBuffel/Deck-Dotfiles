// Start menu: app search + launcher, with power buttons at the bottom.
// Apps are ordered by how often they were launched from this menu, and can be
// filtered by category (Tab / Shift+Tab, or tap a chip).
// Opened from the bar button, SUPER+Space, or `qs -c minimal ipc call menu toggle`.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

PanelWindow {
    id: menu

    required property var theme   // the ShellRoot, for colours/font
    required property var bar     // the bar window on this screen (part of the focus grab)
    signal closeRequested()

    anchors { top: true; left: true }
    margins { top: 6; left: 8 }
    implicitWidth: 380
    implicitHeight: Math.min(580, theme.popupRoom(screen))
    exclusiveZone: 0
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-startmenu"

    // Close when clicking/tapping anywhere outside the menu or the bar
    HyprlandFocusGrab {
        active: menu.visible
        windows: [menu, menu.bar, menu.bar.keyboard]
        onCleared: menu.closeRequested()
    }

    onVisibleChanged: if (visible) {
        search.text = ""
        category = "all"
        list.currentIndex = 0
        search.forceActiveFocus()
    }

    // ---- Usage tracking ----
    // Launch counts per desktop-entry id, kept in ~/.local/state/quickshell/by-shell/<id>/app-usage.json
    FileView {
        id: usageFile
        path: Quickshell.statePath("app-usage.json")
        onAdapterUpdated: writeAdapter()
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) writeAdapter() }

        JsonAdapter {
            id: usage
            property var counts: ({})     // id -> number of launches
            property var lastUsed: ({})   // id -> ms timestamp of last launch
        }
    }

    function recordLaunch(app) {
        // reassign copies so JsonAdapter notices the change and saves
        const c = Object.assign({}, usage.counts), l = Object.assign({}, usage.lastUsed)
        c[app.id] = (c[app.id] ?? 0) + 1
        l[app.id] = Date.now()
        usage.counts = c
        usage.lastUsed = l
    }

    // ---- Categories (freedesktop main categories) ----
    readonly property var categoryDefs: [
        { id: "all",         label: "All",         icon: "󰀻", cats: [] },
        { id: "games",       label: "Games",       icon: "󰊗", cats: ["Game"] },
        { id: "development", label: "Development", icon: "󰅩", cats: ["Development"] },
        { id: "internet",    label: "Internet",    icon: "󰖟", cats: ["Network"] },
        { id: "media",       label: "Media",       icon: "󰝚", cats: ["AudioVideo", "Audio", "Video"] },
        { id: "graphics",    label: "Graphics",    icon: "󰋩", cats: ["Graphics"] },
        { id: "office",      label: "Office",      icon: "󰈙", cats: ["Office"] },
        { id: "utilities",   label: "Utilities",   icon: "󰓫", cats: ["Utility"] },
        { id: "system",      label: "System",      icon: "󰒓", cats: ["System", "Settings"] },
    ]
    property string category: "all"

    readonly property var allApps: DesktopEntries.applications.values.filter(a => !a.noDisplay)

    function inCategory(app, def) {
        return def.cats.length === 0 || (app.categories ?? []).some(c => def.cats.includes(c))
    }

    // Only show chips that have at least one app
    readonly property var categories: categoryDefs.filter(d => allApps.some(a => inCategory(a, d)))

    function cycleCategory(step) {
        const i = categories.findIndex(d => d.id === category)
        category = categories[(i + step + categories.length) % categories.length].id
    }

    onCategoryChanged: {
        list.currentIndex = 0
        const i = categories.findIndex(d => d.id === category)
        if (i >= 0) chips.positionViewAtIndex(i, ListView.Contain)
    }

    readonly property var apps: {
        const q = search.text.trim().toLowerCase()
        const def = categoryDefs.find(d => d.id === category) ?? categoryDefs[0]
        const counts = usage.counts, last = usage.lastUsed
        const hit = a => !q
            || a.name.toLowerCase().includes(q)
            || (a.genericName ?? "").toLowerCase().includes(q)
            || (a.keywords ?? []).some(k => k.toLowerCase().includes(q))
        return allApps.filter(a => inCategory(a, def) && hit(a)).sort((a, b) => {
            // when searching, names that start with the query come first
            if (q) {
                const as = a.name.toLowerCase().startsWith(q), bs = b.name.toLowerCase().startsWith(q)
                if (as !== bs) return as ? -1 : 1
            }
            // then most used, then most recently used, then A–Z
            return (counts[b.id] ?? 0) - (counts[a.id] ?? 0)
                || (last[b.id] ?? 0) - (last[a.id] ?? 0)
                || a.name.localeCompare(b.name)
        })
    }

    function launch(app) {
        if (!app) return
        recordLaunch(app)
        if (app.runInTerminal)
            Quickshell.execDetached(["kitty", "-e", ...app.command])
        else
            app.execute()
        closeRequested()
    }

    function run(cmd) {
        Quickshell.execDetached(cmd)
        closeRequested()
    }

    Rectangle {
        anchors.fill: parent
        radius: 0
        color: menu.theme.bg
        border { width: 2; color: menu.theme.surface }

        ColumnLayout {
            anchors { fill: parent; margins: 12 }
            spacing: 10

            // Search box
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 38
                radius: 0
                color: menu.theme.surface
                border { width: 1; color: search.activeFocus ? menu.theme.accent : "transparent" }

                Text {
                    id: searchIcon
                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                    text: "󰍉"
                    color: menu.theme.dim
                    font { family: menu.theme.font; pixelSize: 16 }
                }

                TextInput {
                    id: search
                    anchors { left: searchIcon.right; right: parent.right; leftMargin: 10; rightMargin: 12
                              verticalCenter: parent.verticalCenter }
                    color: menu.theme.fg
                    selectionColor: menu.theme.accent
                    font { family: menu.theme.font; pixelSize: 14 }
                    clip: true
                    onTextChanged: list.currentIndex = 0

                    Text {
                        visible: !search.text
                        text: "Search apps…"
                        color: menu.theme.dim
                        font: search.font
                    }

                    Keys.onEscapePressed: menu.closeRequested()
                    Keys.onReturnPressed: menu.launch(menu.apps[list.currentIndex])
                    Keys.onEnterPressed: menu.launch(menu.apps[list.currentIndex])
                    Keys.onDownPressed: list.incrementCurrentIndex()
                    Keys.onUpPressed: list.decrementCurrentIndex()
                    Keys.onTabPressed: menu.cycleCategory(1)
                    Keys.onBacktabPressed: menu.cycleCategory(-1)
                }
            }

            // Category chips (swipe sideways on the Deck if they don't all fit)
            ListView {
                id: chips
                Layout.fillWidth: true
                implicitHeight: 28
                orientation: ListView.Horizontal
                spacing: 6
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: menu.categories

                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool active: menu.category === modelData.id
                    width: chipRow.implicitWidth + 20
                    height: 28
                    radius: 0
                    color: active ? menu.theme.accent : chipArea.containsMouse ? menu.theme.surface2 : menu.theme.surface

                    Row {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            text: chip.modelData.icon
                            color: chip.active ? menu.theme.bg : menu.theme.fg
                            font { family: menu.theme.font; pixelSize: 13 }
                        }
                        Text {
                            text: chip.modelData.label
                            color: chip.active ? menu.theme.bg : menu.theme.fg
                            font { family: menu.theme.font; pixelSize: 12; bold: chip.active }
                        }
                    }

                    MouseArea {
                        id: chipArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: menu.category = chip.modelData.id
                    }
                }
            }

            // App list
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: menu.apps
                highlightMoveDuration: 0
                boundsBehavior: Flickable.StopAtBounds   // feels right with touch on the Deck

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    height: 44
                    radius: 0
                    color: ListView.isCurrentItem ? menu.theme.surface : "transparent"

                    RowLayout {
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        spacing: 12

                        IconImage {
                            implicitSize: 28
                            source: Quickshell.iconPath(row.modelData.icon, "application-x-executable")
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                Layout.fillWidth: true
                                text: row.modelData.name
                                color: menu.theme.fg
                                elide: Text.ElideRight
                                font { family: menu.theme.font; pixelSize: 13; bold: true }
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: text !== ""
                                text: row.modelData.genericName || row.modelData.comment || ""
                                color: menu.theme.dim
                                elide: Text.ElideRight
                                font { family: menu.theme.font; pixelSize: 11 }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: list.currentIndex = row.index
                        onClicked: menu.launch(row.modelData)
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: list.count === 0
                    text: "No apps found"
                    color: menu.theme.dim
                    font { family: menu.theme.font; pixelSize: 13 }
                }
            }

            // Power row
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: [
                        { icon: "󰍃", label: "Log out",  cmd: ["hyprctl", "dispatch", "hl.dsp.exit()"] },
                        { icon: "󰒲", label: "Sleep",    cmd: ["systemctl", "suspend"] },
                        { icon: "󰜉", label: "Restart",  cmd: ["systemctl", "reboot"] },
                        { icon: "󰐥", label: "Shut down", cmd: ["systemctl", "poweroff"] },
                    ]

                    Rectangle {
                        id: btn
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 52
                        radius: 0
                        color: area.containsMouse ? menu.theme.surface : "transparent"

                        Column {
                            anchors.centerIn: parent
                            spacing: 2
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: btn.modelData.icon
                                color: btn.modelData.label === "Shut down" ? menu.theme.red : menu.theme.fg
                                font { family: menu.theme.font; pixelSize: 18 }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: btn.modelData.label
                                color: menu.theme.dim
                                font { family: menu.theme.font; pixelSize: 10 }
                            }
                        }

                        MouseArea {
                            id: area
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: menu.run(btn.modelData.cmd)
                        }
                    }
                }
            }
        }
    }
}
