import QtQuick

// Smoke test only (4.0.1, issue #65; Taskbar.qml loads it when FACET_SMOKE=1):
// "ipc call peeks hammer" clicks an open app's window previews on and off very
// fast, at uneven moments so clicks land in every part of the fade.
Item {
    id: ham
    property var taskbar: null
    property var button: null       // the first app on the taskbar that has a window
    property int left: 0
    readonly property var gaps: [16, 33, 50, 90, 120, 135, 150, 25, 170, 118]
    Connections {
        target: Ui
        function onPeekHammerChanged() { ham.left = 240; hit.start(); }
    }
    Timer {
        id: hit
        repeat: true
        interval: ham.gaps[ham.left % ham.gaps.length]
        onTriggered: {
            if (ham.left <= 0 || !ham.button) { stop(); ham.taskbar.peekDone(); console.log("PEEKS-DONE " + (ham.button ? "ok" : "no window")); return; }
            ham.left -= 1;
            if (ham.left % 2) ham.taskbar.peekAt(ham.button, true);
            else ham.taskbar.peekDone();
        }
    }
}
