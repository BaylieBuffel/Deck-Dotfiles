// Slider from 0 to 1: drag, tap or scroll. It only reports `moved(value)`; the owner sets `value`.
import QtQuick

Item {
    id: slider

    required property var theme
    property real value: 0
    property bool muted: false
    property real step: 0.05
    signal moved(real value)

    readonly property real shown: Math.max(0, Math.min(1, value))
    implicitHeight: 20

    function move(v) { moved(Math.max(0, Math.min(1, v))) }

    Rectangle {
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        height: 6; radius: 3
        color: slider.theme.surface
        Rectangle {
            width: parent.width * slider.shown
            height: parent.height; radius: 3
            color: slider.muted ? slider.theme.dim : slider.theme.accent
        }
    }
    Rectangle {
        width: 14; height: 14; radius: 7
        anchors.verticalCenter: parent.verticalCenter
        x: (slider.width - width) * slider.shown
        color: slider.theme.fg
    }
    MouseArea {
        anchors { fill: parent; topMargin: -8; bottomMargin: -8 }
        preventStealing: true
        onPressed: mouse => slider.move(mouse.x / slider.width)
        onPositionChanged: mouse => { if (pressed) slider.move(mouse.x / slider.width) }
        onWheel: wheel => slider.move(slider.shown + (wheel.angleDelta.y > 0 ? slider.step : -slider.step))
    }
}
