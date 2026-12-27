import QtQuick
import Quickshell
import Quickshell.Wayland

// Night Drive: a quiet road that never ends, with your own weather, your town on the
// signs and your accent colours in the sky. It comes on when the PC has been left alone
// for a while (Settings > Power & sleep) and goes at the first key or touch of the mouse.
// Opened from Start you can drive it: arrows or A D W S, H for high beams, Esc to stop.
PanelWindow {
    id: win

    readonly property bool mine: Ui.driveMine            // opened by hand, not because the PC was idle
    readonly property bool waiting: age < 1.0            // (the pointer always "moves" when a window opens)
    property real age: 0
    property real dist: Math.random() * 6000
    property real speed: 25                              // metres a second
    property real wish: 25
    property real lane: 1.85
    property real wishLane: 1.85
    property real gap: 70                                // to the car in front
    property real oncoming: -1
    property real nextCar: 5
    property bool beam: false
    property real toTown: 9000                             // metres to your town
    property var sign: null                              // { at, lines, big }
    property real nextSign: 6
    property int signs: 0
    readonly property real cam: 1.55
    readonly property real horizon: 0.47

    // ── what it's like outside, from the weather on the taskbar ──
    readonly property var now: Weather.has && Weather.data.current ? Weather.data.current : null
    readonly property string sky: now ? String(now.icon || "") : ""
    readonly property string town: Weather.has && Weather.data.place ? String(Weather.data.place) : ""
    readonly property real snow: sky === "snow" ? 1 : sky === "sleet" ? 0.6 : 0
    readonly property real rain: sky === "rain" || sky === "storm" ? 1 : sky === "drizzle" ? 0.5 : sky === "sleet" ? 0.5 : 0
    readonly property real cloud: /^clear/.test(sky) || sky === "" ? 0 : /^partly/.test(sky) ? 0.35 : 0.95
    readonly property real hour: { var d = clock.date; return d.getHours() + d.getMinutes() / 60; }
    readonly property real dusk: Math.max(bump(hour, 6.8, 1.3), bump(hour, 17.6, 1.6)) * 0.9
    function bump(x, mid, wide) { return Math.max(0, 1 - Math.abs(x - mid) / wide); }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "black"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "vertex-drive"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    function stop() { Ui.driveOpen = false; }

    // the same road as in drive/road.frag
    function road(d) { return 26 * Math.sin(d * 0.0031) + 17 * Math.sin(d * 0.0085 + 1.3); }
    function slope(d) { return 26 * 0.0031 * Math.cos(d * 0.0031) + 17 * 0.0085 * Math.cos(d * 0.0085 + 1.3); }
    function bend(z) { return road(dist + z) - road(dist) - slope(dist) * z; }

    function makeSign() {
        var km = Math.round(toTown / 1000);
        var kinds = [];
        if (town !== "" && km > 0) kinds.push({ lines: [town], big: km + " km" });
        kinds.push({ lines: [Qt.formatDate(clock.date, "dddd")], big: Qt.formatTime(clock.date, Theme.timeFormat) });
        if (now) kinds.push({ lines: [String(now.word || "Outside")], big: now.temp + "°" });
        if (town !== "" && km > 0) kinds.push({ lines: [town], big: km + " km" });
        kinds.push(snow > 0 || rain > 0 ? { lines: ["Take it slow"], big: "Slippery" } : { lines: ["Rest area"], big: "Coffee" });
        var s = kinds[signs % kinds.length];
        signs += 1;
        sign = { at: dist + 260, lines: s.lines, big: s.big };
    }
    function step(dt) {
        age += dt;
        if (mine) {
            if (keys.goLeft !== keys.goRight) wishLane = Math.max(-2.6, Math.min(3.1, wishLane + (keys.goLeft ? -1 : 1) * 3.4 * dt));
            if (keys.goUp !== keys.goDown) wish = Math.max(0, Math.min(42, wish + (keys.goUp ? 1 : -1) * 9 * dt));
        }
        // nobody crashes here: back to your side when someone's coming, and no bumping the car in front
        if (oncoming > 0 && oncoming < 170 && wishLane < 1.2) wishLane = Math.min(1.85, wishLane + 6 * dt);
        var room = wishLane > 0.4 && gap < 40 ? 23 - (40 - gap) * 0.7 : 99;
        speed += (Math.min(wish, Math.max(0, room)) - speed) * Math.min(1, dt * 1.2);
        lane += (wishLane + 0.10 * Math.sin(age * 0.43) - lane) * Math.min(1, dt * 3);
        dist += speed * dt;
        gap += (23.5 + 2.5 * Math.sin(age * 0.09) - speed) * dt;
        if (gap < 3 || gap > 320) gap = 300;
        if (oncoming > 0) { oncoming -= (speed + 24) * dt; if (oncoming < 2) oncoming = -1; }
        else { nextCar -= dt; if (nextCar <= 0) { oncoming = 680; nextCar = 4 + Math.random() * 12; } }
        toTown -= speed * dt;
        if (toTown < -400) toTown = 12000;
        if (sign && sign.at - dist < 4) sign = null;
        if (!sign) {
            if (toTown < 300 && toTown > 0 && town !== "") { sign = { at: dist + 260, lines: ["Welcome to"], big: town }; nextSign = 9; }
            else if (speed > 3) { nextSign -= dt; if (nextSign <= 0) { makeSign(); nextSign = 9; } }
        }
    }
    FrameAnimation {
        // about 60 pictures a second is plenty for this: a 165 Hz screen gets every third one
        property real saved: 0
        property int skipped: 0
        running: win.visible
        onTriggered: {
            saved += frameTime;
            skipped += 1;
            if (skipped < Math.max(1, Math.round(0.018 / Math.max(0.002, smoothFrameTime)))) return;
            win.step(Math.min(0.1, saved));
            saved = 0;
            skipped = 0;
        }
    }
    SystemClock { id: clock; precision: SystemClock.Minutes }

    ShaderEffect {
        anchors.fill: parent
        property real time: win.age
        property real dist: win.dist
        property real lane: win.lane
        property real aspect: width / Math.max(1, height)
        property real snow: win.snow
        property real rain: win.rain
        property real cloud: win.cloud
        property real dusk: win.dusk
        property real beam: win.beam ? 1 : 0
        property real town: Math.max(0, Math.min(1, 1 - Math.max(0, win.toTown) / 9000))
        property real xmas: 0      // (the shader can light the trees; Alloy has no holiday extras)
        property real oncoming: win.oncoming
        property real ahead: win.gap
        property color accent: Theme.accent
        property color accent2: Theme.accent2
        fragmentShader: Qt.resolvedUrl("drive/road.frag.qsb")
        Behavior on beam { NumberAnimation { duration: 250 } }
    }

    // a road sign, standing 7 metres to the right
    Item {
        id: post
        readonly property real away: win.sign ? win.sign.at - win.dist : 999
        readonly property real m: 0.9 / Math.max(1, away) * win.height          // pixels in a metre
        visible: win.sign !== null && away > 4
        x: win.width / 2 + (7.6 + win.bend(away) - win.lane) * m
        y: win.horizon * win.height + win.cam * m
        opacity: Math.max(0, Math.min(1, (260 - away) / 60))
        Rectangle { x: -1.1 * post.m; y: -4.4 * post.m; width: 0.12 * post.m; height: 4.4 * post.m; color: "#3a3f4a" }
        Rectangle { x: 1.0 * post.m; y: -4.4 * post.m; width: 0.12 * post.m; height: 4.4 * post.m; color: "#3a3f4a" }
        Rectangle {
            id: plate
            width: 760
            height: 400
            radius: 30
            x: -width / 2
            y: -4.5 * post.m - height / 2
            scale: 3.8 * post.m / width
            readonly property real shine: 0.25 + 0.75 * Math.exp(-Math.max(0, post.away - 12) / (win.beam ? 120 : 60))
            color: Qt.rgba(0.02 * shine, 0.36 * shine, 0.22 * shine, 1)
            layer { enabled: true; smooth: true; mipmap: true }
            Rectangle {
                anchors.fill: parent
                anchors.margins: 12
                radius: 20
                color: "transparent"
                border.width: 7
                border.color: Qt.rgba(plate.shine, plate.shine, plate.shine, 1)
            }
            Column {
                anchors.centerIn: parent
                width: parent.width - 80
                spacing: 2
                Repeater {
                    model: win.sign ? win.sign.lines : []
                    Text {
                        required property string modelData
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        textFormat: Text.PlainText
                        color: Qt.rgba(plate.shine, plate.shine, plate.shine, 1)
                        font.family: Theme.font
                        font.pixelSize: 88
                        font.weight: Font.DemiBold
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 40
                    }
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: win.sign ? win.sign.big : ""
                    textFormat: Text.PlainText
                    color: Qt.rgba(plate.shine, plate.shine, plate.shine, 1)
                    font.family: Theme.font
                    font.pixelSize: 144
                    font.weight: Font.Bold
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 50
                }
            }
        }
    }

    // the time, high in the sky
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.10
        spacing: 4
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(clock.date, Theme.timeFormat).replace(/\s*[AP]M$/i, "")
            color: "#e8edfa"
            opacity: 0.88
            font.family: Theme.font
            font.pixelSize: Math.round(win.height * 0.10)
            font.weight: Font.ExtraLight
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDate(clock.date, "dddd, MMMM d") + (win.now ? "  ·  " + win.now.temp + "°" : "")
            textFormat: Text.PlainText
            color: "#c3cce2"
            opacity: 0.75
            font.family: Theme.font
            font.pixelSize: Math.round(win.height * 0.017)
        }
    }

    // driving it yourself: your speed, and how, for the first few seconds
    Text {
        visible: win.mine
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: win.height * 0.035
        text: Math.round(win.speed * 3.6) + " km/h"
        color: "#e8edfa"
        opacity: 0.7
        font.family: Theme.font
        font.pixelSize: Math.round(win.height * 0.026)
        font.weight: Font.Light
    }
    Text {
        visible: win.mine
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: win.height * 0.035
        text: "Arrow keys to drive  ·  H for high beams  ·  Esc to stop"
        color: "#c3cce2"
        opacity: Math.max(0, Math.min(0.8, 9 - win.age))
        font.family: Theme.font
        font.pixelSize: Math.round(win.height * 0.016)
    }
    Rectangle {          // fade in
        anchors.fill: parent
        color: "black"
        opacity: Math.max(0, 1 - win.age / 1.6)
        visible: opacity > 0
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.BlankCursor
        property point first: Qt.point(-1, -1)
        onPositionChanged: e => {
            if (win.mine) return;
            if (win.waiting || first.x < 0) { first = Qt.point(e.x, e.y); return; }
            if (Math.abs(e.x - first.x) + Math.abs(e.y - first.y) > 12) win.stop();
        }
        onPressed: win.stop()
        onWheel: if (!win.mine) win.stop()
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        property bool goLeft: false
        property bool goRight: false
        property bool goUp: false
        property bool goDown: false
        function hold(k, on) {
            if (k === Qt.Key_Left || k === Qt.Key_A) goLeft = on;
            else if (k === Qt.Key_Right || k === Qt.Key_D) goRight = on;
            else if (k === Qt.Key_Up || k === Qt.Key_W) goUp = on;
            else if (k === Qt.Key_Down || k === Qt.Key_S) goDown = on;
            else return false;
            return true;
        }
        Keys.onPressed: e => {
            e.accepted = true;
            if (!win.mine || e.key === Qt.Key_Escape) { win.stop(); return; }
            if (hold(e.key, true) || e.isAutoRepeat) return;
            if (e.key === Qt.Key_H) win.beam = !win.beam;
        }
        Keys.onReleased: e => { e.accepted = true; if (!e.isAutoRepeat) hold(e.key, false); }
    }
    // while you're driving, the screen stays on; when it came by itself, it still goes off on time
    Loader {
        source: Qt.resolvedUrl("KeepAwake.qml")
        onLoaded: { item.window = win; item.enabled = Qt.binding(() => win.visible && win.mine && win.speed > 1); }
    }
    Component.onCompleted: keys.forceActiveFocus()
}
