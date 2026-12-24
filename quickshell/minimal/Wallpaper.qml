// Desktop background for one screen, drawn by Quickshell on the Background layer
// (no hyprpaper/swww needed). Cross-fades when the wallpaper changes. Also holds the
// background audio visualizer (BackgroundVisualizer.qml), on top of the image.
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: win

    required property var theme
    property string path: ""        // absolute path of the image, "" = plain colour
    property var vizValues: []
    property bool vizActive: false

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore   // cover the whole screen, bar area included
    color: theme.bg

    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "quickshell-wallpaper"

    // Two images: the new one loads in `back`, then fades in over `front`.
    property Image front: imgA
    property Image back: imgB

    onPathChanged: {
        if (!path) { imgA.source = ""; imgB.source = ""; return }
        back.source = theme.fileUrl(path)
    }

    function swapIfReady(img) {
        if (img !== back || img.status !== Image.Ready) return
        back.opacity = 1; back.z = 1
        front.z = 0
        const old = front
        front = back; back = old
        fadeOut.target = old
        fadeOut.restart()
    }

    Image {
        id: imgA
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        sourceSize { width: win.width; height: win.height }
        asynchronous: true
        cache: false
        opacity: 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
        onStatusChanged: win.swapIfReady(imgA)
    }

    Image {
        id: imgB
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        sourceSize { width: win.width; height: win.height }
        asynchronous: true
        cache: false
        opacity: 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
        onStatusChanged: win.swapIfReady(imgB)
    }

    BackgroundVisualizer {
        z: 2
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }   // flush with the screen edges
        height: parent.height * 0.3
        theme: win.theme
        values: win.vizValues
        active: win.vizActive
    }

    // free the old image once the new one has faded in
    Timer {
        id: fadeOut
        property Image target
        interval: 320
        onTriggered: if (target && target !== win.front) { target.opacity = 0; target.source = "" }
    }
}
