// Audio visualizer bars for the bar. Draws `values` (0–100 each), which shell.qml
// feeds from cava (cava.conf) while music plays.
import QtQuick

Row {
    id: viz

    property var values: []
    property color color: "white"
    property int count: 14
    property real barWidth: 3
    property real maxHeight: 16

    spacing: 2
    height: maxHeight

    Repeater {
        model: viz.count

        Rectangle {
            required property int index
            anchors.bottom: parent.bottom
            width: viz.barWidth
            radius: width / 2
            height: Math.max(2, viz.maxHeight * Math.min(100, viz.values[index] ?? 0) / 100)
            color: viz.color
            Behavior on height { NumberAnimation { duration: 60 } }
        }
    }
}
