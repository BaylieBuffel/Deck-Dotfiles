// Keybinds menu: lists every Hyprland bind that has a description (from `hyprctl binds -j`).
// Click a bind to change its keys or what it runs; built-in binds can also be turned
// off and reset, and new binds can be added (and deleted again).
// Changes go to ~/.local/state/keybinds/overrides.json (this menu's record, with each
// bind's default keys) and overrides.lua (read by hypr/keys.lua), then Hyprland reloads.
// Opened with SUPER+/ or `qs -c minimal ipc call keybinds toggle`.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: menu

    required property var theme   // the ShellRoot, for colours/font
    required property var bar     // the bar window on this screen (part of the focus grab)
    signal closeRequested()

    // no anchors: centred on the screen
    implicitWidth: 580
    implicitHeight: Math.min(660, theme.popupRoom(screen))
    exclusiveZone: 0
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-keybinds"

    HyprlandFocusGrab {
        active: menu.visible
        windows: [menu, menu.bar, menu.bar.keyboard]
        onCleared: menu.closeRequested()
    }

    readonly property string dir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/keybinds"
    readonly property string selfDesc: "Keybinds"   // this menu's own bind: never turned off

    property var binds: []        // live, from hyprctl: [{ desc, mask, key, keys }] in config order
    property var changed: ({})    // built-in binds: desc -> { default, keys?, cmd?, off? }
    property var custom: []       // added binds: [{ desc, keys, cmd }]
    property string message: ""
    property string query: ""

    // What the list shows: live binds, then turned-off ones, then added ones that failed to bind
    readonly property var entries: {
        const live = binds.map(b => Object.assign({}, b, { isCustom: custom.some(c => c.desc === b.desc), off: false }))
        const off = Object.keys(changed).filter(d => changed[d].off)
            .map(d => ({ desc: d, keys: changed[d].default, key: "", mask: -1, isCustom: false, off: true }))
        const broken = custom.filter(c => !binds.some(b => b.desc === c.desc))
            .map(c => ({ desc: c.desc, keys: c.keys, key: "", mask: -1, isCustom: true, off: false, broken: true }))
        return live.concat(off, broken)
    }

    readonly property var filtered: {
        const q = query.toLowerCase()
        return entries.filter(b => !q || b.desc.toLowerCase().includes(q) || pretty(b.keys).toLowerCase().includes(q))
    }

    onVisibleChanged: {
        if (visible) {
            search.text = ""
            message = ""
            formOpen = false
            list.currentIndex = 0
            lister.running = true
            search.forceActiveFocus()
        } else {
            stopRecording()
        }
    }

    // ---- Reading binds ----
    Process {
        id: lister
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    menu.binds = JSON.parse(text)
                        .filter(b => b.description && !b.submap && b.key)
                        .map(b => ({ desc: b.description, mask: b.modmask, key: b.key,
                                     keys: menu.combo(b.modmask, b.key) }))
                } catch (e) {
                    menu.message = "Couldn't read hyprctl binds: " + e
                }
            }
        }
    }

    FileView {
        path: menu.dir + "/overrides.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const d = JSON.parse(text())
                if ("keys" in d || "custom" in d) { menu.changed = d.keys || {}; menu.custom = d.custom || [] }
                else { menu.changed = d; menu.custom = [] }   // first version of the file
            } catch (e) {
                menu.changed = {}; menu.custom = []
            }
        }
    }

    // ---- Key names ----
    // Hyprland modmask bits, in the order they are written
    readonly property var modNames: [[64, "SUPER"], [4, "CTRL"], [8, "ALT"], [1, "SHIFT"]]

    function combo(mask, key) {
        const parts = modNames.filter(m => mask & m[0]).map(m => m[1])
        parts.push(key)
        return parts.join(" + ")
    }

    function qtMask(m) {
        return (m & Qt.MetaModifier ? 64 : 0) | (m & Qt.ControlModifier ? 4 : 0)
             | (m & Qt.AltModifier ? 8 : 0) | (m & Qt.ShiftModifier ? 1 : 0)
    }

    // Qt key -> xkb keysym name as Hyprland wants it. Shifted symbols map back to
    // their unshifted key (US layout), since SHIFT is already in the modifiers.
    readonly property var keyMap: ({
        [Qt.Key_Return]: "Return", [Qt.Key_Enter]: "Return", [Qt.Key_Space]: "Space",
        [Qt.Key_Tab]: "Tab", [Qt.Key_Backtab]: "Tab", [Qt.Key_Backspace]: "BackSpace",
        [Qt.Key_Delete]: "Delete", [Qt.Key_Insert]: "Insert", [Qt.Key_Home]: "Home", [Qt.Key_End]: "End",
        [Qt.Key_PageUp]: "Prior", [Qt.Key_PageDown]: "Next", [Qt.Key_Escape]: "Escape", [Qt.Key_Print]: "Print",
        [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down",
        [Qt.Key_Slash]: "slash", [Qt.Key_Question]: "slash",
        [Qt.Key_Backslash]: "backslash", [Qt.Key_Bar]: "backslash",
        [Qt.Key_Comma]: "comma", [Qt.Key_Less]: "comma",
        [Qt.Key_Period]: "period", [Qt.Key_Greater]: "period",
        [Qt.Key_Semicolon]: "semicolon", [Qt.Key_Colon]: "semicolon",
        [Qt.Key_Apostrophe]: "apostrophe", [Qt.Key_QuoteDbl]: "apostrophe",
        [Qt.Key_BracketLeft]: "bracketleft", [Qt.Key_BraceLeft]: "bracketleft",
        [Qt.Key_BracketRight]: "bracketright", [Qt.Key_BraceRight]: "bracketright",
        [Qt.Key_Minus]: "minus", [Qt.Key_Underscore]: "minus",
        [Qt.Key_Equal]: "equal", [Qt.Key_Plus]: "equal",
        [Qt.Key_QuoteLeft]: "grave", [Qt.Key_AsciiTilde]: "grave",
        [Qt.Key_Exclam]: "1", [Qt.Key_At]: "2", [Qt.Key_NumberSign]: "3", [Qt.Key_Dollar]: "4",
        [Qt.Key_Percent]: "5", [Qt.Key_AsciiCircum]: "6", [Qt.Key_Ampersand]: "7",
        [Qt.Key_Asterisk]: "8", [Qt.Key_ParenLeft]: "9", [Qt.Key_ParenRight]: "0",
        [Qt.Key_VolumeUp]: "XF86AudioRaiseVolume", [Qt.Key_VolumeDown]: "XF86AudioLowerVolume",
        [Qt.Key_VolumeMute]: "XF86AudioMute", [Qt.Key_MediaPlay]: "XF86AudioPlay",
        [Qt.Key_MediaTogglePlayPause]: "XF86AudioPlay", [Qt.Key_MediaNext]: "XF86AudioNext",
        [Qt.Key_MediaPrevious]: "XF86AudioPrev",
        [Qt.Key_MonBrightnessUp]: "XF86MonBrightnessUp", [Qt.Key_MonBrightnessDown]: "XF86MonBrightnessDown"
    })

    readonly property var modifierKeys: [Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_AltGr, Qt.Key_Meta,
                                         Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_Hyper_L, Qt.Key_Hyper_R, Qt.Key_CapsLock]

    // "" for a modifier on its own (wait for the rest), null for a key we can't name
    function keyName(k) {
        if (modifierKeys.includes(k)) return ""
        if ((k >= Qt.Key_A && k <= Qt.Key_Z) || (k >= Qt.Key_0 && k <= Qt.Key_9)) return String.fromCharCode(k)
        if (k >= Qt.Key_F1 && k <= Qt.Key_F35) return "F" + (k - Qt.Key_F1 + 1)
        return keyMap[k] ?? null
    }

    readonly property var prettyMap: ({
        slash: "/", backslash: "\\", comma: ",", period: ".", semicolon: ";", apostrophe: "'",
        bracketleft: "[", bracketright: "]", minus: "-", equal: "=", grave: "`",
        Return: "Enter", BackSpace: "Backspace", Prior: "PageUp", Next: "PageDown",
        left: "Left", right: "Right", up: "Up", down: "Down",
        mouse_down: "Scroll down", mouse_up: "Scroll up", "mouse:272": "Left drag", "mouse:273": "Right drag",
        XF86AudioRaiseVolume: "Volume up", XF86AudioLowerVolume: "Volume down", XF86AudioMute: "Mute",
        XF86AudioPlay: "Play", XF86AudioNext: "Next track", XF86AudioPrev: "Previous track",
        XF86MonBrightnessUp: "Brightness up", XF86MonBrightnessDown: "Brightness down"
    })

    function pretty(keys) { return (keys || "").split(" + ").map(p => prettyMap[p] ?? p).join(" + ") }
    function isMouse(keys) { return /\bmouse/.test(keys || "") }

    // ---- Key recording ----
    property bool recording: false

    function startRecording() {
        recording = true
        message = ""
        // empty submap from hypr/keys.lua, so the keys reach this menu instead of running binds
        Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.submap("keyrecord")'])
        keyCatcher.forceActiveFocus()
    }

    function stopRecording() {
        if (!recording) return
        recording = false
        Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.submap("reset")'])
        cmdInput.forceActiveFocus()
    }

    function record(event) {
        const mask = qtMask(event.modifiers)
        if (event.key === Qt.Key_Escape && mask === 0) { stopRecording(); return }
        const key = keyName(event.key)
        if (key === "") return
        if (key === null) { message = "That key can't be bound from here."; return }
        if (mask === 0 && !/^(XF86|F\d|Print)/.test(key)) {
            message = "Add a modifier such as SUPER, so the key still types normally."
            return
        }
        const keys = combo(mask, key)
        const other = binds.find(b => b.desc !== formOrig && b.mask === mask
                                      && b.key.toLowerCase() === key.toLowerCase())
        if (other) { message = pretty(keys) + " is already used by \u201c" + other.desc + "\u201d."; return }
        formKeys = keys
        message = ""
        stopRecording()
    }

    // ---- Edit form (one bind, or a new one) ----
    property bool formOpen: false
    property string formOrig: ""        // description of the bind being edited, "" = new bind
    property bool formCustom: true      // added bind (name editable, command required)
    property string formKeys: ""

    function openForm(entry) {
        if (entry && entry.off) { message = "Turn \u201c" + entry.desc + "\u201d back on to edit it."; return }
        formOrig = entry ? entry.desc : ""
        formCustom = !entry || entry.isCustom
        const c = entry ? custom.find(x => x.desc === entry.desc) : null
        nameInput.text = entry ? entry.desc : ""
        cmdInput.text = c ? c.cmd : (entry && changed[entry.desc]?.cmd) || ""
        formKeys = entry ? entry.keys : ""
        message = ""
        formOpen = true
        if (formCustom) nameInput.forceActiveFocus()
        else cmdInput.forceActiveFocus()
    }

    function closeForm() {
        stopRecording()
        formOpen = false
        search.forceActiveFocus()
    }

    function clean(s) { return s.replace(/[\x00-\x1f]/g, " ").trim() }

    function saveForm() {
        const desc = clean(nameInput.text), cmd = clean(cmdInput.text)
        if (formCustom) {
            if (!desc || !cmd || !formKeys) { message = "A new bind needs a name, keys and a command."; return }
            if (desc !== formOrig && entries.some(e => e.desc === desc)) {
                message = "There's already a bind called \u201c" + desc + "\u201d."
                return
            }
            const c = custom.filter(x => x.desc !== formOrig)
            c.push({ desc: desc, keys: formKeys, cmd: cmd })
            custom = c
        } else {
            const o = Object.assign({}, changed)
            const def = o[formOrig]?.default ?? binds.find(b => b.desc === formOrig)?.keys
            const e = { default: def }
            if (formKeys && formKeys !== def) e.keys = formKeys
            if (cmd) e.cmd = cmd
            if (e.keys || e.cmd) o[formOrig] = e
            else delete o[formOrig]
            changed = o
        }
        message = "Saved \u201c" + (formCustom ? desc : formOrig) + "\u201d."
        persist()
        closeForm()
    }

    // ---- Row actions ----
    function setOff(desc, off) {
        const o = Object.assign({}, changed)
        if (off) {
            const def = o[desc]?.default ?? binds.find(b => b.desc === desc)?.keys
            o[desc] = Object.assign({}, o[desc] || {}, { default: def, off: true })
        } else {
            const e = Object.assign({}, o[desc])
            delete e.off
            if (e.keys || e.cmd) o[desc] = e
            else delete o[desc]
        }
        changed = o
        message = "\u201c" + desc + "\u201d is " + (off ? "off." : "back on.")
        persist()
    }

    function reset(desc) {
        const o = Object.assign({}, changed)
        delete o[desc]
        changed = o
        message = "\u201c" + desc + "\u201d is back to its default."
        persist()
    }

    function remove(desc) {
        custom = custom.filter(c => c.desc !== desc)
        message = "Deleted \u201c" + desc + "\u201d."
        persist()
    }

    // ---- Saving ----
    function lstr(s) { return JSON.stringify(String(s)) }   // a JSON string of plain text is a valid Lua string

    function persist() {
        const json = JSON.stringify({ keys: changed, custom: custom }, null, 2) + "\n"
        const keyLines = Object.keys(changed).map(d => {
            const e = changed[d], f = []
            if (e.keys) f.push("keys = " + lstr(e.keys))
            if (e.cmd) f.push("cmd = " + lstr(e.cmd))
            if (e.off) f.push("off = true")
            return "\t\t[" + lstr(d) + "] = { " + f.join(", ") + " },\n"
        })
        const customLines = custom.map(c =>
            "\t\t{ desc = " + lstr(c.desc) + ", keys = " + lstr(c.keys) + ", cmd = " + lstr(c.cmd) + " },\n")
        const lua = "-- written by the keybinds menu (quickshell/minimal/KeybindsMenu.qml)\nreturn {\n"
            + "\tkeys = {\n" + keyLines.join("") + "\t},\n"
            + "\tcustom = {\n" + customLines.join("") + "\t},\n}\n"
        writer.command = ["sh", "-c",
            'mkdir -p "$1" && printf "%s" "$2" > "$1/overrides.json" && printf "%s" "$3" > "$1/overrides.lua" && hyprctl reload >/dev/null',
            "sh", dir, json, lua]
        writer.running = true
    }

    Process {
        id: writer
        onExited: lister.running = true
    }

    // takes the keyboard while recording
    Item {
        id: keyCatcher
        Keys.onPressed: event => {
            event.accepted = true
            menu.record(event)
        }
    }

    // ---- UI ----
    component SmallButton: Rectangle {
        id: btn
        required property var theme
        property string label
        property color textColor: theme.dim
        signal clicked()

        implicitWidth: btnText.implicitWidth + 14
        implicitHeight: 24
        radius: 0
        color: btnHover.hovered ? theme.surface2 : "transparent"

        HoverHandler { id: btnHover }
        Text {
            id: btnText
            anchors.centerIn: parent
            text: btn.label
            color: btn.textColor
            font.family: btn.theme.font
            font.pixelSize: 11
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    component Field: Rectangle {
        id: field
        required property var theme
        property alias input: fieldInput
        property alias text: fieldInput.text
        property string placeholder
        property bool readOnly: false
        signal keyPressed(var event)
        signal accepted()

        Layout.fillWidth: true
        implicitHeight: 34
        radius: 0
        color: readOnly ? "transparent" : theme.surface
        border.color: theme.surface2
        border.width: readOnly ? 1 : 0

        TextInput {
            id: fieldInput
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            readOnly: field.readOnly
            color: field.readOnly ? field.theme.dim : field.theme.fg
            font.family: field.theme.font
            font.pixelSize: 13
            clip: true
            Keys.onPressed: event => field.keyPressed(event)
            onAccepted: field.accepted()
        }
        Text {
            anchors.fill: fieldInput
            verticalAlignment: Text.AlignVCenter
            visible: fieldInput.text === ""
            text: field.placeholder
            color: field.theme.dim
            font: fieldInput.font
            elide: Text.ElideRight
        }
    }

    component Label: Text {
        required property var theme
        color: theme.dim
        font.family: theme.font
        font.pixelSize: 11
    }

    Rectangle {
        anchors.fill: parent
        color: menu.theme.bg
        radius: 0
        border.color: menu.theme.surface2
        border.width: 1

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: menu.formOpen ? (menu.formOrig ? "Edit bind" : "New bind") : "Keybinds"
                    color: menu.theme.fg
                    font.family: menu.theme.font
                    font.pixelSize: 16
                    font.bold: true
                }
                SmallButton {
                    visible: !menu.formOpen
                    theme: menu.theme
                    label: "+ New bind"
                    textColor: menu.theme.accent
                    onClicked: menu.openForm(null)
                }
            }

            // ---- List ----
            Field {
                id: searchField
                visible: !menu.formOpen
                theme: menu.theme
                placeholder: "Search binds\u2026"
                onTextChanged: { menu.query = text; list.currentIndex = 0 }
                onKeyPressed: event => {
                    if (event.key === Qt.Key_Escape) { menu.closeRequested(); event.accepted = true }
                    else if (event.key === Qt.Key_Down) { list.incrementCurrentIndex(); event.accepted = true }
                    else if (event.key === Qt.Key_Up) { list.decrementCurrentIndex(); event.accepted = true }
                }
                onAccepted: if (menu.filtered[list.currentIndex]) menu.openForm(menu.filtered[list.currentIndex])
            }

            ListView {
                id: list
                visible: !menu.formOpen
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: menu.filtered

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property var entry: modelData
                    readonly property bool edited: !entry.isCustom && !!menu.changed[entry.desc]

                    width: ListView.view.width
                    height: 36
                    radius: 0
                    color: (ListView.isCurrentItem || hover.hovered) ? menu.theme.surface : "transparent"

                    HoverHandler { id: hover }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            list.currentIndex = row.index
                            menu.openForm(row.entry)
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 4
                        spacing: 6

                        Rectangle {   // accent dot: changed or added by you
                            visible: row.edited || row.entry.isCustom
                            implicitWidth: 6
                            implicitHeight: 6
                            radius: 0
                            color: row.entry.broken ? menu.theme.red : menu.theme.accent
                        }

                        Text {
                            Layout.fillWidth: true
                            text: row.entry.desc + (row.entry.broken ? "  (didn't bind)" : "")
                            elide: Text.ElideRight
                            color: row.entry.off ? menu.theme.dim : menu.theme.fg
                            font.family: menu.theme.font
                            font.pixelSize: 13
                            font.strikeout: row.entry.off
                        }

                        Rectangle {
                            implicitWidth: chip.implicitWidth + 16
                            implicitHeight: 24
                            radius: 0
                            color: menu.theme.surface2
                            opacity: row.entry.off ? 0.5 : 1

                            Text {
                                id: chip
                                anchors.centerIn: parent
                                text: menu.pretty(row.entry.keys)
                                color: menu.theme.fg
                                font.family: menu.theme.font
                                font.pixelSize: 12
                            }
                        }

                        SmallButton {
                            visible: row.edited && !row.entry.off
                            theme: menu.theme
                            label: "Reset"
                            onClicked: menu.reset(row.entry.desc)
                        }
                        SmallButton {
                            visible: !row.entry.isCustom && row.entry.desc !== menu.selfDesc
                            theme: menu.theme
                            label: row.entry.off ? "Turn on" : "Turn off"
                            onClicked: menu.setOff(row.entry.desc, !row.entry.off)
                        }
                        SmallButton {
                            visible: row.entry.isCustom
                            theme: menu.theme
                            label: "Delete"
                            textColor: menu.theme.red
                            onClicked: menu.remove(row.entry.desc)
                        }
                    }
                }
            }

            // ---- Form ----
            ColumnLayout {
                visible: menu.formOpen
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 6

                Label { theme: menu.theme; text: "Name" }
                Field {
                    id: nameField
                    theme: menu.theme
                    onKeyPressed: event => { if (event.key === Qt.Key_Escape) { menu.closeForm(); event.accepted = true } }
                    onAccepted: menu.saveForm()
                    readOnly: !menu.formCustom
                    placeholder: "e.g. Open music player"
                }

                Label { theme: menu.theme; text: "Keys"; Layout.topMargin: 6 }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: 0
                    color: menu.recording ? menu.theme.accent : menu.theme.surface
                    opacity: menu.isMouse(menu.formKeys) ? 0.5 : 1

                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        verticalAlignment: Text.AlignVCenter
                        text: menu.recording ? "Press the new keys\u2026 (Esc cancels)"
                            : menu.formKeys ? menu.pretty(menu.formKeys) + (menu.isMouse(menu.formKeys) ? "" : "   \u2014 click to change")
                            : "Click, then press the keys"
                        color: menu.recording ? menu.theme.bg : menu.formKeys ? menu.theme.fg : menu.theme.dim
                        font.family: menu.theme.font
                        font.pixelSize: 13
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !menu.isMouse(menu.formKeys)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: menu.recording ? menu.stopRecording() : menu.startRecording()
                    }
                }

                Label { theme: menu.theme; text: "Command"; Layout.topMargin: 6 }
                Field {
                    id: cmdField
                    theme: menu.theme
                    onKeyPressed: event => { if (event.key === Qt.Key_Escape) { menu.closeForm(); event.accepted = true } }
                    onAccepted: menu.saveForm()
                    placeholder: menu.formCustom ? "e.g. kitty -e htop" : "Leave empty to keep what it does now"
                }
                Label {
                    theme: menu.theme
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: "Runs in a shell. For a Hyprland action use hyprctl, e.g. hyprctl dispatch 'hl.dsp.window.fullscreen()'"
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.fillWidth: true
                    Item { Layout.fillWidth: true }
                    SmallButton { theme: menu.theme; label: "Cancel"; onClicked: menu.closeForm() }
                    SmallButton {
                        theme: menu.theme
                        label: "Save"
                        textColor: menu.theme.accent
                        onClicked: menu.saveForm()
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                visible: text !== ""
                wrapMode: Text.WordWrap
                text: menu.message
                color: menu.theme.dim
                font.family: menu.theme.font
                font.pixelSize: 12
            }
        }
    }

    // the inputs inside the Field components
    readonly property var search: searchField.input
    readonly property var nameInput: nameField.input
    readonly property var cmdInput: cmdField.input
}
