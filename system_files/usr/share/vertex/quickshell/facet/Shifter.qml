import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// 3.0: the shifter (Greg picked it from mock-ups). A gear gate in brushed metal: every gear
// is a scene, the middle is neutral. Drag the knob through the gate, click a gear, press its
// number, or use the arrows and Enter; a controller works too. Super+S.
PanelWindow {
    id: win
    visible: Scenes.open
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-shifter"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property int fullW: 2270
    readonly property int fullH: 900
    readonly property real fit: Math.min(1, (width - 60) / fullW, (height - Theme.barHeight - 60) / fullH)

    // ── the gate ──
    readonly property var gears: Scenes.list
    readonly property int shown: Math.max(1, Math.min(Scenes.room, gears.length + 1))       // and an empty one to fill
    readonly property int cols: Math.ceil(shown / 2)
    readonly property int midY: 450
    readonly property int reachY: 220                    // how far a gear is from the middle
    readonly property real gap: 246
    readonly property real west: 647 - gap * (cols - 1) / 2
    readonly property int middle: Math.floor((cols - 1) / 2 + 0.5)
    function across(c, y) { return west + gap * c + (midY - y) * 0.55; }
    function hasGear(c, up) { return c >= 0 && c * 2 + (up ? 0 : 1) < shown; }
    readonly property string gate: {
        var p = "", m = midY;
        for (var c = 0; c < cols; c++) {
            if (hasGear(c, true)) p += "M " + across(c, m - reachY) + " " + (m - reachY) + " L " + across(c, m) + " " + m + " ";
            if (hasGear(c, false)) p += "M " + across(c, m) + " " + m + " L " + across(c, m + reachY) + " " + (m + reachY) + " ";
        }
        return p + "M " + across(0, m) + " " + m + " L " + across(cols - 1, m) + " " + m;
    }
    // the knob: which channel it's in and how far up or down
    property real knobC: middle
    property real knobY: midY
    property int pick: -1                                // the gear you're looking at; -1 is neutral
    property bool choosing: false                        // this scene has more than one game: which one?
    property bool landed: false                          // you just shifted: it's being set up
    readonly property var scene: pick >= 0 && pick < gears.length ? gears[pick] : null
    readonly property bool blank: pick >= gears.length && pick < shown && pick >= 0
    readonly property int at: gears.map(s => s.id).indexOf(Scenes.on)

    onPickChanged: if (choosing && (!scene || scene.id !== Scenes.on)) choosing = false
    onVisibleChanged: {
        landed = false;
        choosing = false;
        leave.stop();
        travel.stop();
        if (!visible) return;
        place(at);
        pick = at >= 0 ? at : gears.length > 0 ? 0 : -1;
        keys.forceActiveFocus();
    }
    function place(i) { knobC = i < 0 ? middle : Math.floor(i / 2); knobY = i < 0 ? midY : i % 2 === 0 ? midY - reachY : midY + reachY; }
    // through the gate: back to the middle, across, and into the gear
    function drive(i) {
        var c = i < 0 ? middle : Math.floor(i / 2), y = i < 0 ? midY : i % 2 === 0 ? midY - reachY : midY + reachY;
        travel.stop();
        if (Theme.reduceMotion) { place(i); return; }
        toMid.to = Math.round(knobC) === c && knobC === c ? knobY : midY;
        toMid.duration = Math.abs(knobY - toMid.to) * 0.7;
        over.to = c;
        over.duration = Math.abs(knobC - c) * 130;
        into.to = y;
        into.duration = 90 + Math.abs(toMid.to - y) * 0.55;
        travel.start();
    }
    SequentialAnimation {
        id: travel
        NumberAnimation { id: toMid; target: win; property: "knobY"; easing.type: Easing.InOutQuad }
        NumberAnimation { id: over; target: win; property: "knobC"; easing.type: Easing.InOutQuad }
        NumberAnimation { id: into; target: win; property: "knobY"; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
    }
    function shiftTo(i) {
        if (i >= gears.length) { drive(at); addOne(); return; }
        pick = i;
        drive(i);
        if (i < 0) { if (Scenes.on !== "") Scenes.neutral(); landed = Scenes.on !== ""; }
        else { landed = Scenes.on !== gears[i].id; Scenes.go(gears[i].id); }
        choosing = i >= 0 && Scenes.gamesOf(gears[i]).length > 1;
        if (choosing) { landed = false; return; }
        if (landed) leave.restart(); else if (i >= 0 || Scenes.on === "") Scenes.open = false;
    }
    function addOne() { Scenes.open = false; Scenes.editing = "new"; Ui.openSettings("scenes"); }
    function change(id) { Scenes.open = false; Scenes.editing = id; Ui.openSettings("scenes"); }
    Timer { id: leave; interval: 1350; onTriggered: if (Scenes.error === "") Scenes.open = false }
    Connections { target: Scenes; function onErrorChanged() { if (Scenes.error !== "") { win.landed = false; win.drive(win.at); } } }

    function move(word) {
        var i = pick;
        if (word === "back") { Scenes.open = false; return; }
        if (word === "ok") { shiftTo(pick); return; }
        if (i < 0) { i = word === "left" ? Math.max(0, middle * 2 - 2) : word === "right" ? Math.min(shown - 1, middle * 2 + 2) : word === "up" ? middle * 2 : middle * 2 + 1; if (i >= shown) i = shown - 1; }
        else if (word === "left") i = i >= 2 ? i - 2 : i;
        else if (word === "right") i = i + 2 < shown ? i + 2 : i;
        else if (word === "up") i = i % 2 === 1 ? -1 : i;
        else if (word === "down") i = i % 2 === 0 ? -1 : i;
        pick = i;
    }
    Process {
        running: win.visible
        command: ["/usr/libexec/facet/gamepad.py"]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => { var w = String(line).trim(); if (["left", "right", "up", "down", "ok", "back"].indexOf(w) >= 0) win.move(w); } }
    }

    component Words: Text { textFormat: Text.PlainText; color: "#ffffff"; font.family: Theme.font; font.pixelSize: 27; font.weight: Font.DemiBold; elide: Text.ElideRight }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0.03, 0.06, 0.08, 0.42) }
    MouseArea { anchors.fill: parent; onClicked: Scenes.open = false }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            var k = e.key;
            if (e.isAutoRepeat) return;
            if (k === Qt.Key_Escape) win.move("back");
            else if (k === Qt.Key_Left) win.move("left");
            else if (k === Qt.Key_Right) win.move("right");
            else if (k === Qt.Key_Up) win.move("up");
            else if (k === Qt.Key_Down) win.move("down");
            else if (k === Qt.Key_Return || k === Qt.Key_Enter) win.move("ok");
            else if (k === Qt.Key_0 || k === Qt.Key_N) win.shiftTo(-1);
            else if (k >= Qt.Key_1 && k < Qt.Key_1 + win.shown) win.shiftTo(k - Qt.Key_1);
            else return;
            e.accepted = true;
        }
    }

    Item {
        id: board
        width: win.fullW
        height: win.fullH
        scale: win.fit
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round((parent.height - Theme.barHeight - height) / 2)
        opacity: win.visible ? 1 : 0
        MouseArea { anchors.fill: parent }          // (a click between things isn't a click outside)

        // ── the gear gate ──
        GlassPlate {
            id: metal
            width: 1300; height: 900
            kind: "metal"
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath { strokeColor: Theme.light ? "#ffffff" : "#6b7a83"; strokeWidth: 66; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathSvg { path: win.gate } }
                ShapePath { strokeColor: Theme.light ? "#8d999f" : "#2a343a"; strokeWidth: 60; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathSvg { path: win.gate } }
                ShapePath { strokeColor: Theme.light ? "#12191d" : "#07090b"; strokeWidth: 52; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathSvg { path: win.gate } }
            }
            Repeater {
                model: win.shown
                Item {
                    id: gear
                    required property int index
                    readonly property var s: win.gears[index] || null
                    readonly property int c: Math.floor(index / 2)
                    readonly property bool up: index % 2 === 0
                    readonly property int yy: up ? win.midY - win.reachY : win.midY + win.reachY
                    readonly property bool lit: win.pick === index
                    x: win.across(c, yy) - 118
                    y: up ? yy - 168 : yy - 60
                    width: 236; height: 228
                    Words {
                        width: parent.width
                        y: gear.up ? 8 : parent.height - 62
                        horizontalAlignment: Text.AlignHCenter
                        text: gear.s ? gear.s.name : "Add one"
                        font.pixelSize: gear.s ? 36 : 28
                        font.weight: Font.Bold
                        color: gear.lit ? Theme.accentLight : gear.s ? Theme.text : Theme.dim
                    }
                    Icon { visible: !gear.s; anchors.horizontalCenter: parent.horizontalCenter; y: gear.up ? 168 - 14 : 60 - 14; facet: "plus"; size: 28; tint: "#8d999f" }
                    Accessible.role: Accessible.Button
                    Accessible.name: gear.s ? gear.s.name : "Add a scene"
                    MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onContainsMouseChanged: if (containsMouse && !win.landed && !grip.pressed) win.pick = gear.index; onClicked: win.shiftTo(gear.index) }
                }
            }
            // neutral: the bar in the middle
            Item {
                x: win.across(0, win.midY) - 20; y: win.midY - 28
                width: win.gap * (win.cols - 1) + 40; height: 56
                Words { x: win.gap * win.middle + 20 - width / 2; anchors.verticalCenter: parent.verticalCenter; text: "N"; font.pixelSize: 30; font.weight: Font.Bold; color: win.pick === -1 ? Theme.pal.light : "#7d8a92" }
                MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onContainsMouseChanged: if (containsMouse && !win.landed && !grip.pressed) win.pick = -1; onClicked: win.shiftTo(-1) }
            }
            // the knob, in copper
            Item {
                id: knob
                x: win.across(win.knobC, win.knobY)
                y: win.knobY
                Repeater { model: 9; Rectangle { required property int index; readonly property int d: 162 + (9 - index) * 9; x: -d / 2; y: 16 - d / 2; width: d; height: d; radius: d / 2; color: Qt.rgba(0, 0, 0, 0.05) } }
                Rectangle {
                    x: -77; y: -77; width: 154; height: 154; radius: 77
                    border.color: "#f3c3a5"; border.width: 3
                    scale: grip.pressed ? 0.95 : 1
                    Behavior on scale { NumberAnimation { duration: 90 } }
                    gradient: Gradient { GradientStop { position: 0; color: grip.containsMouse ? "#f0ad87" : "#e9a27a" } GradientStop { position: 1; color: "#8f4622" } }
                    Icon { anchors.centerIn: parent; facet: win.at >= 0 && win.gears[win.at] ? win.gears[win.at].icon : "shifter"; size: 60; tint: "#ffffff" }
                }
                MouseArea {
                    id: grip
                    x: -80; y: -80; width: 160; height: 160
                    hoverEnabled: true
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: { travel.stop(); win.landed = false; leave.stop(); }
                    onPositionChanged: e => {
                        if (!pressed) return;
                        var p = mapToItem(metal, e.x, e.y);
                        // where that is in the gate: which channel, and how far along it
                        var c = (p.x - (win.midY - p.y) * 0.55 - win.west) / win.gap, near = Math.round(win.knobC);
                        if (Math.abs(win.knobY - win.midY) > 24) {              // in a channel: it only goes up and down
                            win.knobC = near;
                            win.knobY = win.limit(near, p.y);
                        } else {
                            var want = Math.max(0, Math.min(win.cols - 1, Math.round(c)));
                            if (Math.abs(p.y - win.midY) > 40 && Math.abs(c - want) < 0.42 && Math.abs(win.knobC - want) < 0.5 && win.limit(want, p.y) !== win.midY) { win.knobC = want; win.knobY = win.limit(want, p.y); }
                            else { win.knobC = Math.max(0, Math.min(win.cols - 1, c)); win.knobY = win.midY; }
                        }
                        win.pick = win.gearAt();
                    }
                    onReleased: {
                        var g = win.gearAt();
                        if (g === win.at) { win.drive(g); return; }       // put back where it was
                        win.shiftTo(g);
                    }
                }
            }
        }

        // ── the scene you're looking at ──
        GlassPlate {
            id: face
            x: 850; width: 1420; height: 900
            kind: "picture"
            SlantPic {
                anchors.fill: parent
                anchors.margins: 3
                shade: 0.95
                source: win.scene ? Theme.wallpaperFile(win.scene.picture, 1920, 1080) : Theme.wallpaperFile("alloysteel", 1920, 1080)
            }
            Words {
                x: face.west(y + 60) + 60
                y: 236
                width: 900
                text: win.scene ? win.scene.name : win.blank ? "Your own scene" : "Neutral"
                font.pixelSize: 86
                font.weight: Font.Bold
            }
            Words {
                x: face.west(y + 16) + 60
                y: 346
                font.weight: Font.Medium
                color: win.landed ? Theme.pal.light : "#dfe7ea"
                text: Scenes.error !== "" ? Scenes.error : !Scenes.ready ? "Scenes need Alloy Core, which isn't running." : win.choosing ? "Which one?" : win.landed ? (win.scene ? "Setting it up" : "Putting everything back")
                    : win.scene ? (win.pick === win.at ? "On now" : "Everything goes back when you leave it") : win.blank ? "Set up the PC the way you want it, and keep it as a gear." : "Your usual settings."
            }
            Column {
                y: 420
                spacing: 17
                Repeater {
                    model: win.scene ? Scenes.does(win.scene).slice(0, 7) : []
                    Row {
                        id: line
                        required property var modelData
                        required property int index
                        x: face.west(420 + index * 50 + 18) + 60
                        spacing: 17
                        opacity: 0
                        Component.onCompleted: opacity = 1
                        Behavior on opacity { SequentialAnimation { PauseAnimation { duration: line.index * 25 } NumberAnimation { duration: 140 } } }
                        Icon { facet: win.landed ? "check" : line.modelData[0]; size: 28; tint: Theme.pal.light; anchors.verticalCenter: parent.verticalCenter }
                        Words { text: line.modelData[1]; width: Math.min(implicitWidth, 800); anchors.verticalCenter: parent.verticalCenter }
                    }
                }
            }
            Row {
                y: 788
                x: face.west(y + 30) + 60
                spacing: -4
                visible: win.choosing
                Repeater {
                    model: win.choosing ? Scenes.gamesOf(win.scene) : []
                    SlantKey { required property string modelData; main: true; icon: "play"; text: Scenes.appName(modelData); onClicked: { Scenes.start(modelData); Scenes.open = false; } }
                }
                SlantKey { dark: true; text: "Neither"; onClicked: Scenes.open = false }
            }
            Row {
                y: 788
                x: face.west(y + 30) + 60
                spacing: -4
                visible: !win.landed && !win.choosing && Scenes.ready
                SlantKey {
                    main: true
                    visible: win.scene !== null || win.blank || win.at >= 0
                    icon: win.blank ? "plus" : win.scene && win.pick !== win.at ? "shifter" : "restart"
                    text: win.blank ? "Make one" : win.scene && win.pick !== win.at ? "Shift to " + win.scene.name : "Back to neutral"
                    onClicked: win.shiftTo(win.blank || (win.scene && win.pick !== win.at) ? win.pick : -1)
                }
                SlantKey { dark: true; visible: win.scene !== null; icon: "settings"; text: "Change it"; onClicked: win.change(win.scene.id) }
            }
        }
    }
    function limit(c, y) { return Math.max(hasGear(c, true) ? midY - reachY : midY, Math.min(hasGear(c, false) ? midY + reachY : midY, y)); }
    function gearAt() { return Math.abs(knobY - midY) < reachY * 0.5 ? -1 : Math.round(knobC) * 2 + (knobY < midY ? 0 : 1); }
}
