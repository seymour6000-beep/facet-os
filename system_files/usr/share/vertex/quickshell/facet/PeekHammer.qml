import QtQuick

// Smoke test only (4.0.1, issue #65; Taskbar.qml loads it when FACET_SMOKE=1):
// "ipc call peeks hammer" clicks the button of an app with several windows very
// fast, as Greg did with two minimised Chrome windows, at uneven moments so the
// clicks land in every part of the previews' fade.
Item {
    id: ham
    property var taskbar: null
    property var find: null         // finds the first app on the taskbar that has several windows
    property int clicks: 0
    property int hitsLeft: 0
    readonly property var gaps: [16, 33, 50, 90, 120, 135, 150, 25, 170, 118]
    // then slower ones, around the moment the window itself goes (BarPopup's 700 ms)
    readonly property var slow: [690, 700, 705, 720, 760, 900]
    Connections {
        target: Ui
        function onPeekHammerChanged() { ham.hitsLeft = 260; ham.clicks = 0; hit.start(); }
    }
    Timer {
        id: hit
        repeat: true
        interval: ham.hitsLeft > 20 ? ham.gaps[ham.hitsLeft % ham.gaps.length] : ham.slow[ham.hitsLeft % ham.slow.length]
        onTriggered: {
            var b = ham.find();         // looked up each time: the buttons can be made anew
            if (ham.hitsLeft <= 0) { stop(); ham.taskbar.peekDone(); console.info("PEEKS-DONE " + (ham.clicks > 200 ? "ok" : "only " + ham.clicks + " clicks")); return; }
            ham.hitsLeft -= 1;
            if (b) { ham.clicks += 1; b.clicked(); }
        }
    }
}
