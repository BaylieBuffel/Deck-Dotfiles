// Notification popups, top right under the bar. They never take keyboard focus.
// A popup hides after a few seconds (paused while hovered) and stays in the history
// (NotificationPanel.qml); urgent ones stay until they are clicked or dismissed.
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Wayland

PanelWindow {
    id: popup

    required property var theme
    property var toasts: []       // Notifications to show, newest first

    anchors { top: true; right: true }
    margins { top: 6; right: 6 }
    exclusiveZone: 0
    color: "transparent"
    implicitWidth: 360
    implicitHeight: Math.max(1, column.implicitHeight)

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-notifications"

    Column {
        id: column
        width: parent.width
        spacing: 6

        Repeater {
            // ScriptModel keeps the existing cards (and their timers) when the list changes
            model: ScriptModel { values: popup.toasts }

            Rectangle {
                id: toast
                required property var modelData
                width: column.width
                height: card.implicitHeight + 4
                radius: 10
                color: popup.theme.bg
                border { width: 2; color: card.critical ? popup.theme.red : popup.theme.surface2 }

                NotificationCard {
                    id: card
                    anchors { fill: parent; margins: 2 }
                    theme: popup.theme
                    notif: toast.modelData
                    buttonColor: popup.theme.surface2
                    color: hovered ? popup.theme.surface : popup.theme.bg
                    onClicked: popup.theme.hideToast(toast.modelData)
                }

                Timer {
                    id: timer
                    // expireTimeout is in ms: -1 = up to us, 0 = never
                    readonly property real wanted: toast.modelData?.expireTimeout ?? -1
                    interval: wanted > 0 ? Math.max(2000, Math.min(wanted, 30000)) : 6000
                    running: popup.visible && !card.hovered && !card.critical && wanted !== 0
                    onTriggered: popup.theme.hideToast(toast.modelData)
                }

                // The app changed the notification: give the new text its full time
                Connections {
                    target: toast.modelData
                    function onSummaryChanged() { if (timer.running) timer.restart() }
                    function onBodyChanged() { if (timer.running) timer.restart() }
                }
            }
        }
    }
}
