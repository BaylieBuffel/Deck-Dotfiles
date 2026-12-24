// On-screen keyboard along the bottom of the screen, instead of Steam's. Opened with Steam+X
// (scripts/steamradial catches it), SUPER+K, the quick access menu or
// `qs -c minimal ipc call keyboard toggle`.
// It never takes keyboard focus: scripts/vkeys sends the keys from a virtual keyboard device.
// Ctrl, Super, Alt, Shift and Fn: tap for the next key only, tap twice to lock, tap again to
// turn off, or hold while pressing other keys. Fn has F1-F12, Delete, Home, End and Page Up/Down.
// The labels are those of a US layout (kb_layout in hypr/input.lua).
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: keyboard

    required property var theme
    property bool open: false
    signal closeRequested()

    // Stays until the last finger is off: closed under a finger (Super+K typed on it), Qt would
    // never see that touch end and swallow the next one
    visible: open || pressed.length > 0

    anchors { bottom: true; left: true; right: true }
    implicitHeight: theme.keyboardHeight    // windows move up to make room for it
    color: theme.bg

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-keyboard"

    // k: key name, or mod / act; l: label; s: label with Shift; w: width in units;
    // fk / fl: key and label while Fn is on. Every row is 15 units wide.
    function chars(plain, shifted, names) {
        return names.map((n, i) => ({ k: "KEY_" + n, l: plain[i], s: shifted[i], letter: /[a-z]/.test(plain[i]) }))
    }
    function letters(text) { return chars(text, text.toUpperCase(), text.toUpperCase().split("")) }

    readonly property var rows: [
        chars("`1234567890-=", "~!@#$%^&*()_+", ["GRAVE", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "MINUS", "EQUAL"])
            .map((key, i) => i ? Object.assign(key, { fk: "KEY_F" + i, fl: "F" + i }) : key)
            .concat({ k: "KEY_BACKSPACE", l: "󰁮", w: 2, fk: "KEY_DELETE", fl: "Del" }),
        [{ k: "KEY_TAB", l: "Tab", w: 1.5 }].concat(letters("qwertyuiop"),
            chars("[]", "{}", ["LEFTBRACE", "RIGHTBRACE"]),
            { k: "KEY_BACKSLASH", l: "\\", s: "|", w: 1.5 }),
        [{ act: "caps", l: "Caps", w: 1.75 }].concat(letters("asdfghjkl"),
            chars(";'", ":\"", ["SEMICOLON", "APOSTROPHE"]),
            { k: "KEY_ENTER", l: "Enter", w: 2.25 }),
        [{ mod: "KEY_LEFTSHIFT", l: "Shift", w: 2.25 }].concat(letters("zxcvbnm"),
            chars(",./", "<>?", ["COMMA", "DOT", "SLASH"]),
            { k: "KEY_UP", l: "󰁝", fk: "KEY_PAGEUP", fl: "PgUp" }, { mod: "KEY_LEFTSHIFT", l: "Shift", w: 1.75 }),
        [{ mod: "KEY_LEFTCTRL", l: "Ctrl", w: 1.25 }, { mod: "KEY_LEFTMETA", l: "Super", w: 1.25 },
         { mod: "KEY_LEFTALT", l: "Alt", w: 1.25 }, { mod: "fn", l: "Fn", w: 1.25 },
         { k: "KEY_SPACE", l: "", w: 4.75 }, { k: "KEY_ESC", l: "Esc", w: 1.25 },
         { k: "KEY_LEFT", l: "󰁍", fk: "KEY_HOME", fl: "Home" }, { k: "KEY_DOWN", l: "󰁅", fk: "KEY_PAGEDOWN", fl: "PgDn" },
         { k: "KEY_RIGHT", l: "󰁔", fk: "KEY_END", fl: "End" }, { act: "hide", l: "󰌐" }],
    ]
    // the same keys in one list, each with its place in units
    readonly property var keys: {
        const out = []
        rows.forEach((row, y) => {
            let x = 0
            for (const key of row) {
                out.push(Object.assign({ x: x, y: y, w: 1 }, key))
                x += key.w ?? 1
            }
        })
        return out
    }

    property var mods: ({})        // modifier -> 1 (next key only) or 2 (locked)
    property bool caps: false
    property var touches: ({})     // touch point -> { index, code, mod, used }
    property var sentMods: []      // modifiers that are down on the virtual keyboard
    readonly property var pressed: Object.values(touches).map(t => t.index)
    readonly property bool shift: !!mods.KEY_LEFTSHIFT
    readonly property bool fn: !!mods.fn

    function setMod(mod, value) { mods = Object.assign({}, mods, { [mod]: value }) }
    function setTouch(id, touch) {
        const t = Object.assign({}, touches)
        if (touch) t[id] = touch; else delete t[id]
        touches = t
    }
    function sendMods(wanted) {
        for (const m of sentMods) if (!wanted.includes(m)) theme.sendKey(m, false)
        for (const m of wanted) if (!sentMods.includes(m)) theme.sendKey(m, true)
        sentMods = wanted
    }

    onOpenChanged: {
        mods = ({}); caps = false; sentMods = []
        theme.releaseKeys()
    }

    function press(id, x, y) {
        if (!open) return
        const ux = (x - area.x) / area.unit, uy = Math.floor((y - area.y) / area.rowHeight)
        const index = keys.findIndex(k => k.y === uy && ux >= k.x && ux < k.x + k.w)
        if (index < 0) return
        const key = keys[index]
        if (key.mod) {
            setTouch(id, { index: index, mod: key.mod, used: false })
            setMod(key.mod, ((mods[key.mod] ?? 0) + 1) % 3)
            return
        }
        if (key.act) {
            setTouch(id, { index: index, act: key.act })
            if (key.act === "caps") caps = !caps
            return
        }

        const code = fn && key.fk ? key.fk : key.k
        const wanted = Object.keys(mods).filter(m => mods[m] && m !== "fn")
        if (key.letter && caps) {
            const i = wanted.indexOf("KEY_LEFTSHIFT")
            if (i < 0) wanted.push("KEY_LEFTSHIFT"); else wanted.splice(i, 1)
        }
        // one-shot modifiers are used up now, unless a finger is still on them
        const held = Object.values(touches).filter(t => t.mod)
        for (const t of held) t.used = true
        for (const m of Object.keys(mods))
            if (mods[m] === 1 && !held.some(t => t.mod === m)) setMod(m, 0)

        // a second finger on the same key: start it again
        if (Object.values(touches).some(t => t.code === code)) theme.sendKey(code, false)
        setTouch(id, { index: index, code: code })
        sendMods(wanted)
        theme.sendKey(code, true)
    }

    function release(id) {
        const touch = touches[id]
        if (!touch) return
        setTouch(id, null)
        if (touch.mod) {
            if (touch.used) setMod(touch.mod, 0)
        } else if (touch.code) {
            const rest = Object.values(touches).filter(t => t.code)
            if (!rest.some(t => t.code === touch.code)) theme.sendKey(touch.code, false)
            if (!rest.length) sendMods([])
        } else if (touch.act === "hide") {
            closeRequested()
        }
    }

    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 2
        color: keyboard.theme.surface
    }

    Item {
        id: area
        anchors { fill: parent; margins: 4; topMargin: 6 }
        readonly property real unit: width / 15
        readonly property real rowHeight: height / keyboard.rows.length

        Repeater {
            model: keyboard.keys

            Rectangle {
                id: cap
                required property var modelData
                required property int index
                readonly property int mod: modelData.mod ? keyboard.mods[modelData.mod] ?? 0
                                           : modelData.act === "caps" && keyboard.caps ? 2 : 0
                readonly property bool down: keyboard.pressed.includes(index)
                readonly property bool upper: keyboard.shift !== (keyboard.caps && !!modelData.letter)
                readonly property bool lit: down || mod === 2

                x: modelData.x * area.unit + 2
                y: modelData.y * area.rowHeight + 2
                width: modelData.w * area.unit - 4
                height: area.rowHeight - 4
                radius: 0
                color: lit ? keyboard.theme.accent
                       : hover.hovered || !(modelData.letter || modelData.s || modelData.k === "KEY_SPACE")
                       ? keyboard.theme.surface2 : keyboard.theme.surface
                border { width: mod === 1 ? 2 : 0; color: keyboard.theme.accent }

                HoverHandler { id: hover; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad }

                Text {
                    anchors.centerIn: parent
                    text: keyboard.fn && cap.modelData.fl ? cap.modelData.fl
                          : cap.upper && cap.modelData.s ? cap.modelData.s : cap.modelData.l
                    textFormat: Text.PlainText
                    color: cap.lit ? keyboard.theme.bg : cap.mod === 1 ? keyboard.theme.accent : keyboard.theme.fg
                    font { family: keyboard.theme.font; pixelSize: text.length > 1 && text.charCodeAt(0) < 128 ? 14 : 20 }
                }
            }
        }
    }

    // One area for all keys, so several fingers can type at the same time
    MultiPointTouchArea {
        anchors.fill: parent
        onPressed: points => { for (const p of points) keyboard.press(p.pointId, p.x, p.y) }
        onReleased: points => { for (const p of points) keyboard.release(p.pointId) }
        onCanceled: points => { for (const p of points) keyboard.release(p.pointId) }
    }
}
