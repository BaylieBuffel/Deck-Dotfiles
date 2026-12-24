// Wallpaper picker: thumbnail grid of the images in the wallpaper folder
// (~/Pictures/Wallpapers by default, subfolders included).
// Opened with SUPER+SHIFT+W, the bar button, or `qs -c minimal ipc call wallpaper toggle`.
//   Click / tap     set as wallpaper (picker stays open to try others)
//   Enter           set the selected one and close
//   Arrows          move (Left/Right while the search box is empty)
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

PanelWindow {
    id: popup

    required property var theme
    required property var bar
    signal closeRequested()

    anchors.top: true            // only top anchored: centred horizontally
    margins.top: 6
    implicitWidth: Math.min(760, (screen?.width ?? 800) - 40)
    implicitHeight: Math.min(520, theme.popupRoom(screen))
    exclusiveZone: 0
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-wallpaper-picker"

    HyprlandFocusGrab {
        active: popup.visible
        windows: [popup, popup.bar, popup.bar.keyboard]
        onCleared: popup.closeRequested()
    }

    onVisibleChanged: if (visible) {
        search.text = ""
        theme.reloadWallpapers()
        grid.currentIndex = Math.max(0, shown.indexOf(theme.wallpaper))
        grid.positionViewAtIndex(grid.currentIndex, GridView.Contain)
        search.forceActiveFocus()
    }

    function name(path) { return path.slice(path.lastIndexOf("/") + 1).replace(/\.[^.]+$/, "").replace(/[_-]+/g, " ") }

    readonly property var shown: {
        const q = search.text.trim().toLowerCase()
        const all = theme.wallpapers
        return q ? all.filter(p => name(p).toLowerCase().includes(q)) : all
    }

    function apply(path, close) {
        if (!path) return
        theme.setWallpaper(path)
        if (close) closeRequested()
    }

    Rectangle {
        anchors.fill: parent
        radius: 0
        color: popup.theme.bg
        border { width: 2; color: popup.theme.surface }

        ColumnLayout {
            anchors { fill: parent; margins: 12 }
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                // Search box
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: 0
                    color: popup.theme.surface
                    border { width: 1; color: search.activeFocus ? popup.theme.accent : "transparent" }

                    Text {
                        id: searchIcon
                        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                        text: "󰸉"
                        color: popup.theme.dim
                        font { family: popup.theme.font; pixelSize: 16 }
                    }

                    TextInput {
                        id: search
                        anchors { left: searchIcon.right; right: parent.right; leftMargin: 10; rightMargin: 12
                                  verticalCenter: parent.verticalCenter }
                        color: popup.theme.fg
                        selectionColor: popup.theme.accent
                        font { family: popup.theme.font; pixelSize: 14 }
                        clip: true
                        onTextChanged: grid.currentIndex = 0

                        Text {
                            visible: !search.text
                            text: "Search wallpapers…"
                            color: popup.theme.dim
                            font: search.font
                        }

                        Keys.onEscapePressed: popup.closeRequested()
                        Keys.onReturnPressed: popup.apply(popup.shown[grid.currentIndex], true)
                        Keys.onEnterPressed: popup.apply(popup.shown[grid.currentIndex], true)
                        Keys.onDownPressed: grid.moveCurrentIndexDown()
                        Keys.onUpPressed: grid.moveCurrentIndexUp()
                        Keys.onLeftPressed: event => {
                            if (search.text) event.accepted = false
                            else grid.moveCurrentIndexLeft()
                        }
                        Keys.onRightPressed: event => {
                            if (search.text) event.accepted = false
                            else grid.moveCurrentIndexRight()
                        }
                    }
                }

                // Random wallpaper
                Rectangle {
                    implicitWidth: 38
                    implicitHeight: 38
                    radius: 0
                    color: randomArea.containsMouse ? popup.theme.surface2 : popup.theme.surface

                    Text {
                        anchors.centerIn: parent
                        text: "󰒝"
                        color: popup.theme.accent
                        font { family: popup.theme.font; pixelSize: 16 }
                    }

                    MouseArea {
                        id: randomArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            popup.theme.randomWallpaper()
                            grid.currentIndex = Math.max(0, popup.shown.indexOf(popup.theme.wallpaper))
                        }
                    }
                }
            }

            GridView {
                id: grid
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: popup.shown
                highlightMoveDuration: 0
                boundsBehavior: Flickable.StopAtBounds
                cacheBuffer: 400

                readonly property int columns: Math.max(2, Math.floor(width / 180))
                cellWidth: Math.floor(width / columns)
                cellHeight: Math.round(cellWidth * 10 / 16) + 22

                delegate: Item {
                    id: cell
                    required property string modelData
                    required property int index
                    readonly property bool selected: GridView.isCurrentItem
                    readonly property bool active: modelData === popup.theme.wallpaper

                    width: grid.cellWidth
                    height: grid.cellHeight

                    Rectangle {
                        id: frame
                        anchors { top: parent.top; left: parent.left; right: parent.right; margins: 4 }
                        height: width * 10 / 16
                        radius: 0
                        color: popup.theme.surface
                        border {
                            width: cell.active || cell.selected ? 2 : 0
                            color: cell.active ? popup.theme.accent : popup.theme.dim
                        }

                        Image {
                            anchors { fill: parent; margins: 3 }
                            source: popup.theme.fileUrl(cell.modelData)
                            sourceSize { width: 256; height: 160 }
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            smooth: true
                        }

                        Text {
                            visible: cell.active
                            anchors { right: parent.right; top: parent.top; margins: 6 }
                            text: "󰄬"
                            color: popup.theme.accent
                            style: Text.Outline
                            styleColor: popup.theme.bg
                            font { family: popup.theme.font; pixelSize: 16; bold: true }
                        }
                    }

                    Text {
                        anchors { top: frame.bottom; topMargin: 2; left: frame.left; right: frame.right }
                        horizontalAlignment: Text.AlignHCenter
                        text: popup.name(cell.modelData)
                        color: cell.selected ? popup.theme.fg : popup.theme.dim
                        elide: Text.ElideRight
                        font { family: popup.theme.font; pixelSize: 10 }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: grid.currentIndex = cell.index
                        onClicked: popup.apply(cell.modelData, false)
                    }
                }

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 40
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: grid.count === 0
                    text: popup.theme.wallpapersLoading ? "Loading…"
                        : search.text ? "No matches"
                        : "No images in " + popup.theme.wallpaperDir
                    color: popup.theme.dim
                    font { family: popup.theme.font; pixelSize: 13 }
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "Click set  ·  Enter set & close  ·  Esc close"
                color: popup.theme.dim
                font { family: popup.theme.font; pixelSize: 10 }
            }
        }
    }
}
