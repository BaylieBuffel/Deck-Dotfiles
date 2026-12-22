// Steam Input's radial menu for the desktop layout. Steam only draws it in games and Big
// Picture, so scripts/steamradial reports its state (`menu`) and this draws it. Display only:
// Steam handles the input, so this takes no clicks and no keyboard focus.
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: popup

    required property var theme   // the ShellRoot, for colours/font
    required property var menu    // { x, y, scale, opacity, keys } from steamradial, or null
    property int item: -1         // selected key's idx (0 = centre)
    property real stickX: 0       // stick / pad position, -1 to 1, y up
    property real stickY: 0

    readonly property var keys: menu?.keys ?? []
    readonly property var slices: keys.filter(k => k.idx !== 0)
    readonly property var centre: keys.find(k => k.idx === 0 && k.bound) ?? null
    readonly property real step: 360 / Math.max(1, slices.length)
    // Steam labels a key with its first binding only, so e.g. Super+1..0 all read the same.
    // Labels that don't tell the slices apart are replaced by the slice number.
    readonly property bool useLabels: new Set(slices.filter(k => k.bound).map(k => k.label)).size > 1

    function label(key) { return key.description || (useLabels && key.label) || String(key.idx) }

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}   // click-through

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-radial"

    Item {
        id: wheel
        readonly property real size: 230 * (popup.menu?.scale ?? 1)
        readonly property real outer: size / 2 - 2
        readonly property real inner: outer * 0.42

        // Always on the left (0 = left edge, 1 = right edge). Height on screen, scale and
        // opacity are as set in Steam's controller settings.
        x: (popup.width - width) * 0.1
        y: (popup.height - height) * (popup.menu?.y ?? 0.5)
        width: size
        height: size
        opacity: popup.menu?.opacity ?? 1

        Repeater {
            model: popup.slices

            Item {
                id: slice
                required property var modelData
                required property int index
                readonly property bool selected: modelData.idx === popup.item
                readonly property real mid: (index * popup.step - 90) * Math.PI / 180   // first slice on top
                anchors.fill: parent
                visible: modelData.bound

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: wheel.outer - wheel.inner
                        strokeColor: slice.selected ? popup.theme.accent : (slice.modelData.bg || popup.theme.bg)
                        fillColor: "transparent"
                        capStyle: ShapePath.FlatCap
                        PathAngleArc {
                            centerX: wheel.size / 2; centerY: wheel.size / 2
                            radiusX: (wheel.outer + wheel.inner) / 2; radiusY: radiusX
                            startAngle: slice.index * popup.step - 90 - popup.step / 2 + 1
                            sweepAngle: popup.step - 2
                        }
                    }
                }

                Text {
                    readonly property real r: (wheel.outer + wheel.inner) / 2
                    x: wheel.size / 2 + r * Math.cos(slice.mid) - width / 2
                    y: wheel.size / 2 + r * Math.sin(slice.mid) - height / 2
                    width: Math.min(implicitWidth, wheel.outer - wheel.inner - 8)
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    text: popup.label(slice.modelData)
                    color: slice.selected ? popup.theme.bg : (slice.modelData.fg || popup.theme.fg)
                    font { family: popup.theme.font; pixelSize: slice.modelData.description ? 11 : 16; bold: true }
                }
            }
        }

        // Centre button, or just the hub
        Rectangle {
            anchors.centerIn: parent
            width: (wheel.inner - 4) * 2
            height: width
            radius: width / 2
            color: popup.centre && popup.item === 0 ? popup.theme.accent : popup.theme.bg

            Text {
                anchors.centerIn: parent
                width: parent.width - 16
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                visible: !!popup.centre
                text: popup.centre ? popup.centre.description || popup.centre.label : ""
                color: popup.item === 0 ? popup.theme.bg : popup.theme.fg
                font { family: popup.theme.font; pixelSize: 13; bold: true }
            }
        }

        // Where the stick or finger is
        Rectangle {
            readonly property real len: Math.max(1, Math.hypot(popup.stickX, popup.stickY))
            width: 12; height: 12; radius: 6
            x: wheel.size / 2 + popup.stickX / len * wheel.outer - 6
            y: wheel.size / 2 - popup.stickY / len * wheel.outer - 6
            color: popup.theme.fg
            border { width: 2; color: popup.theme.bg }
        }
    }
}
