import QtQuick
import Quickshell
import Quickshell.Wayland

// 3.3: Home, the "Deck" (Greg picked it from mock-ups): a metal sheet that rises from the
// taskbar with a plate for each room and thing in the house. Click a room to turn it on or
// off, slide its line to dim it, right-click it for its lights one by one. Home.qml has the words.
PanelWindow {
    id: win
    visible: Home.open
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-home"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property int foot: Theme.barHeight2 + 8       // the clock stands higher than the rest of the taskbar
    readonly property int across: 4
    readonly property int fullW: 2980
    readonly property int rowH: 188
    property string inside: ""               // the room you're looking into
    readonly property var room: inside === "" ? null : Home.room(inside)
    property string carId: ""               // … or the car
    readonly property var car: carId === "" ? null : Home.car(carId)
    readonly property var things: car ? [] : room ? room.lights.map(l => ({ t: "light", v: l })) : Home.rooms.map(r => ({ t: "room", v: r })).concat(Home.others.map(o => ({ t: "other", v: o })), Home.cars.map(c => ({ t: "car", v: c })))
    readonly property int lines: Math.ceil(things.length / across)
    readonly property int fits: Math.max(1, Math.min(4, Math.floor((height - foot - 330) / (rowH * Math.min(1, (width - 40) / fullW)))))
    readonly property int showing: Math.max(1, Math.min(fits, lines))
    readonly property int fullH: Home.linked ? (car ? 830 : 200 + showing * rowH + 34) : 560
    readonly property real fit: Math.min(1, (width - 40) / fullW, (height - foot - 40) / fullH)
    property int from: 0                     // the first line you see
    property int pick: -1                    // the arrows' place
    property string sure: ""                 // the lock that asks before it opens
    onLinesChanged: from = Math.max(0, Math.min(from, lines - showing))
    onThingsChanged: if (pick >= things.length) pick = -1
    function leave() { if (carId !== "") { carId = ""; Home.at = ""; } else if (inside !== "") { from = 0; pick = -1; inside = ""; } else Home.open = false; }
    function go(by) {
        if (things.length === 0) return;
        pick = pick < 0 ? 0 : Math.max(0, Math.min(things.length - 1, pick + by));
        var line = Math.floor(pick / across);
        if (line < from) from = line; else if (line >= from + showing) from = line - showing + 1;
    }
    function iconOf(v) { if (v.kind === "lock") return "lock"; if (v.kind === "sensor") return v.active ? "warning" : "check"; return "power"; }
    function levelOf(x) { return x.t === "room" ? x.v.level : x.t === "light" ? (x.v.on ? x.v.bri : 0) : 0; }
    function setLevel(x, v) { if (x.t === "room") Home.level(x.v, v); else if (v < 1) Home.light([x.v.id], { on: false }); else Home.light([x.v.id], { on: true, bri: Math.max(1, Math.min(100, Math.round(v))) }); }
    function press(x) {
        if (x.t === "car") { pick = -1; carId = x.v.id; return; }
        if (x.t === "room") { Home.toggle(x.v); return; }
        if (x.t === "light") { Home.light([x.v.id], { on: !x.v.on }); return; }
        if (x.v.kind === "plug") Home.other(x.v, { on: !x.v.on });
        else if (x.v.kind === "lock") {
            // a door never opens on one click
            if (x.v.locked && sure !== x.v.id) { sure = x.v.id; unsure.restart(); return; }
            sure = "";
            Home.other(x.v, { locked: !x.v.locked });
        }
    }
    function nudge(x, by) { if (x.t === "car") return; if (x.t !== "other") setLevel(x, levelOf(x) + by * 10); else if (x.v.kind === "heat") Home.heat(x.v, by); }
    Timer { id: unsure; interval: 4000; onTriggered: win.sure = "" }

    property real rise: 0
    NumberAnimation { id: come; target: win; property: "rise"; from: Theme.reduceMotion ? 0 : 150; to: 0; duration: Theme.reduceMotion ? 0 : 260; easing.type: Easing.OutQuint }
    Component.onCompleted: { carId = Home.at; keys.forceActiveFocus(); come.restart(); }
    onVisibleChanged: if (visible) { inside = ""; carId = Home.at; from = 0; pick = -1; sure = ""; keys.forceActiveFocus(); come.restart(); }

    component Words: Text { textFormat: Text.PlainText; color: "#ffffff"; font.family: Theme.font; font.pixelSize: 38; font.weight: Font.Bold; elide: Text.ElideRight }
    component Small: Words { font.pixelSize: 28; font.weight: Font.Medium; color: "#dfe7ea" }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0.03, 0.06, 0.08, 0.42) }
    MouseArea { anchors.fill: parent; onClicked: Home.open = false; onWheel: w => win.from = Math.max(0, Math.min(win.lines - win.showing, win.from + (w.angleDelta.y < 0 ? 1 : -1))) }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            var x = win.things[win.pick], ok = true;
            if (e.key === Qt.Key_Escape) win.leave();
            else if (e.key === Qt.Key_Backspace && (win.inside !== "" || win.carId !== "")) win.leave();
            else if (e.key === Qt.Key_Right) win.go(1);
            else if (e.key === Qt.Key_Left) win.go(-1);
            else if (e.key === Qt.Key_Down) win.go(win.pick < 0 ? 0 : win.across);
            else if (e.key === Qt.Key_Up) win.go(-win.across);
            else if (x && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space)) win.press(x);
            else if (x && (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal)) win.nudge(x, 1);
            else if (x && e.key === Qt.Key_Minus) win.nudge(x, -1);
            else if (x && x.t === "room" && e.key === Qt.Key_Menu) { win.pick = 0; win.from = 0; win.inside = x.v.name; }
            else ok = false;
            e.accepted = ok;
        }
    }

    Item {
        width: win.fullW
        height: win.fullH
        scale: win.fit
        transformOrigin: Item.Bottom
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - win.foot - height + win.rise
        MouseArea { anchors.fill: parent; onWheel: w => win.from = Math.max(0, Math.min(win.lines - win.showing, win.from + (w.angleDelta.y < 0 ? 1 : -1))) }
        GlassPlate { id: sheet; anchors.fill: parent; kind: "metal" }

        Words { id: title; x: sheet.west(40) + 70; y: 36; text: win.car ? win.car.name : win.room ? win.room.name : "Home"; font.pixelSize: 66; color: Theme.text }
        Small { x: sheet.west(130) + 70; y: 118; width: 1100; text: Home.error !== "" && Home.linked ? Home.error : win.car ? Home.saysCar(win.car) + (win.car.at > 0 ? ". Heard from it " + (new Date().toDateString() === new Date(win.car.at).toDateString() ? "at " + Qt.formatDateTime(new Date(win.car.at), Theme.timeFormat) : "on " + Qt.formatDateTime(new Date(win.car.at), "MMMM d")) : "") : win.room ? Home.says(win.room) : Home.linked ? Home.summary : "Your lights and doors, through Harbour"; color: Home.error !== "" ? Theme.bad : Theme.dim }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 90
            y: 46
            spacing: -6
            Repeater {
                model: Home.ok && !win.room && !win.car ? Home.scenes.slice(0, 7) : []
                SlantKey { required property string modelData; height: 72; text: modelData; onClicked: Home.scene(modelData) }
            }
            SlantKey { visible: win.room !== null || win.car !== null; height: 72; icon: "back"; text: "The whole house"; onClicked: win.leave() }
        }

        // ── every room and thing ──
        Repeater {
            model: Home.linked ? win.things.length : 0
            Item {
                id: th
                required property int index
                readonly property var x_: win.things[index] || { t: "", v: {} }
                readonly property var v: x_.v
                readonly property bool dims: x_.t === "room" || x_.t === "light"
                readonly property bool here: x_.t === "car" ? true : x_.t === "room" ? v.there === true : v.online === true
                readonly property bool lit: here && (x_.t === "car" ? Home.carNeeds(v) !== "" : dims ? v.on === true : v.kind === "plug" ? v.on === true : v.kind === "lock" ? v.locked === false : v.kind === "sensor" ? v.active === true : false)
                readonly property int line: Math.floor(index / win.across) - win.from
                readonly property real level: line_.held >= 0 ? line_.held : win.levelOf(x_)
                visible: line >= 0 && line < win.showing
                y: 200 + line * win.rowH
                x: sheet.west(y + height) + 66 + (index % win.across) * 604
                width: 640; height: 168
                opacity: here ? 1 : 0.6
                GlassPlate { id: plate; anchors.fill: parent; shadow: false; kind: th.lit ? "copper" : "dark" }
                SlantBox { visible: win.pick === th.index || area.containsMouse; anchors.fill: parent; slant: plate.slant; round: 12; metal: false; color: Qt.rgba(1, 1, 1, win.pick === th.index ? 0.16 : 0.07); edge: win.pick === th.index ? "#ffffff" : "transparent" }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: th.dims || th.x_.t === "car" || th.v.kind === "plug" || th.v.kind === "lock" ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: e => { win.pick = -1; if (e.button === Qt.RightButton) { if (th.x_.t === "room") { win.from = 0; win.inside = th.v.name; } } else win.press(th.x_); }
                    onWheel: w => { if (win.lines > win.showing) w.accepted = false; else win.nudge(th.x_, w.angleDelta.y > 0 ? 1 : -1); }
                }
                Accessible.role: Accessible.Button
                Accessible.name: (v.name || "") + ", " + sub.text
                Words { x: plate.west(44) + 34; y: 20; width: 400; text: th.v.name || "" }
                Small { id: sub; x: plate.west(88) + 34; y: 68; width: 420; text: win.sure !== "" && win.sure === th.v.id ? "Click again to unlock it" : th.x_.t === "room" ? Home.says(th.v) : th.x_.t === "light" ? (!th.v.online ? "Not answering" : th.v.on ? "On" : "Off") : th.x_.t === "other" ? Home.saysOther(th.v) : th.x_.t === "car" ? Home.saysCar(th.v) : ""; color: th.lit ? "#ffe9dc" : "#dfe7ea" }
                Words {
                    anchors.right: parent.right; anchors.rightMargin: 54; y: 22
                    font.pixelSize: 54
                    text: th.x_.t === "car" ? (Home.levelOf(th.v) !== null ? Math.round(Home.levelOf(th.v)) + "%" : "") : th.dims ? (th.lit || line_.held > 0 ? Math.round(th.level) + "%" : "") : th.v.kind === "heat" && th.v.temp !== null && th.v.temp !== undefined ? th.v.temp + "°" : ""
                }
                Icon { visible: th.v.kind === "lock" || th.v.kind === "plug" || th.v.kind === "sensor"; anchors.right: parent.right; anchors.rightMargin: 72; y: 34; facet: win.iconOf(th.v); size: 42; tint: th.lit ? "#ffffff" : Theme.plateDim }
                Row {
                    visible: th.v.kind === "heat" && th.here
                    x: plate.west(136) + 28; y: 108
                    spacing: -2
                    SlantKey { height: 46; dark: true; text: "Cooler"; onClicked: Home.heat(th.v, -1) }
                    SlantKey { height: 46; dark: true; text: "Warmer"; onClicked: Home.heat(th.v, 1) }
                }
                Item {      // how full its tank is
                    visible: th.x_.t === "car" && Home.levelOf(th.v) !== null
                    x: plate.west(130) + 30; y: 121
                    width: 510; height: 22
                    SlantBox { anchors.fill: parent; slant: 12; round: 4; metal: false; color: Qt.rgba(1, 1, 1, 0.2) }
                    SlantBox { width: th.x_.t === "car" ? Math.max(20, parent.width * Math.min(100, Home.levelOf(th.v) || 0) / 100) : 0; height: parent.height; slant: 12; round: 4; metal: false; color: "#ffffff" }
                }
                Item {      // the line you slide
                    id: line_
                    property real held: -1
                    visible: th.dims && th.here
                    x: plate.west(130) + 30; y: 112
                    width: 510; height: 40
                    SlantBox { y: 9; width: parent.width; height: 22; slant: 12; round: 4; metal: false; color: Qt.rgba(1, 1, 1, 0.2) }
                    SlantBox { visible: th.level > 0; y: 9; width: Math.max(20, parent.width * th.level / 100); height: 22; slant: 12; round: 4; metal: false; color: th.lit ? "#ffffff" : "#f2b35c" }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -8
                        cursorShape: Qt.PointingHandCursor
                        preventStealing: true
                        function at(e) { var v = Math.max(0, Math.min(100, (e.x - 8) / line_.width * 100)); return v < 3 ? 0 : Math.max(1, Math.round(v)); }
                        onPressed: e => line_.held = at(e)
                        onPositionChanged: e => { if (pressed) { line_.held = at(e); if (!often.running) often.start(); } }
                        onReleased: { often.stop(); win.setLevel(th.x_, line_.held); line_.held = -1; }
                        onCanceled: { often.stop(); line_.held = -1; }
                    }
                    Timer { id: often; interval: 250; onTriggered: if (line_.held >= 1) win.setLevel(th.x_, line_.held) }
                }
            }
        }
        Loader { active: win.car !== null; y: 200; width: parent.width; height: 596; sourceComponent: CarSheet { car: win.car; lean: sheet } }
        Small { visible: Home.linked && Home.ok && !win.car && win.things.length === 0; x: sheet.west(260) + 70; y: 236; text: "Nothing is in Harbour yet. Add your lights there first."; color: Theme.dim }
        Column {      // more of them below or above
            visible: Home.linked && win.lines > win.showing
            anchors.right: parent.right
            anchors.rightMargin: 40 + sheet.slant * 0.42
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Repeater { model: Math.max(0, win.lines - win.showing + 1); Rectangle { required property int index; x: -index * 10; width: 12; height: 12; radius: 6; color: index === win.from ? Theme.accentLight : Theme.faint } }
        }

        // ── not linked yet ──
        Item {
            visible: Home.known && !Home.linked
            anchors.fill: parent
            Words { x: sheet.west(230) + 70; y: 206; text: Home.code !== "" ? Home.code.slice(0, 3) + " " + Home.code.slice(3) : Home.linking ? "Looking for Harbour" : "Link this PC to Harbour"; font.pixelSize: Home.code !== "" ? 130 : 56; color: Home.code !== "" ? Theme.accentLight : Theme.text }
            Small { x: sheet.west(370) + 70; y: Home.code !== "" ? 366 : 292; width: 1900; text: Home.code !== "" ? "In Harbour, open Settings, then \"Approve a TV\", and type this code. It works for five minutes." : Home.error !== "" ? Home.error : "You type a short code into Harbour, so Alloy never needs your password."; color: Home.error !== "" ? Theme.bad : Theme.dim }
            Row {
                x: sheet.west(470) + 60; y: 424
                spacing: 6
                SlantKey { visible: !Home.linking; height: 76; main: true; icon: "search"; text: Home.askWhere ? "Look again" : "Find Harbour"; onClicked: Home.link("") }
                SlantKey { visible: Home.linking; height: 76; text: "Stop"; onClicked: Home.stopLinking() }
                Item {
                    visible: !Home.linking && Home.askWhere
                    width: 640; height: 76
                    SlantBox { anchors.fill: parent; slant: 28; round: 8; metal: false; color: "#ffffff"; edge: Theme.accentLight }
                    TextInput {
                        id: where
                        anchors.fill: parent; anchors.leftMargin: 54; anchors.rightMargin: 44
                        verticalAlignment: TextInput.AlignVCenter
                        color: "#12191d"; selectionColor: Theme.accent; font.family: Theme.font; font.pixelSize: 30; clip: true
                        onAccepted: if (text.trim() !== "") Home.link(text.trim())
                        Keys.onEscapePressed: keys.forceActiveFocus()
                        Text { visible: where.text === ""; anchors.verticalCenter: parent.verticalCenter; text: "192.168.1.50:8080"; color: "#7b878d"; font: where.font }
                    }
                }
                SlantKey { visible: !Home.linking && Home.askWhere; height: 76; text: "Use this address"; enabled: where.text.trim() !== ""; onClicked: Home.link(where.text.trim()) }
            }
        }
        SlantKey { visible: Home.linked && win.room === null && win.car === null && title.x > 0; x: title.x + title.width + 20; y: 52; height: 52; opacity: 0.8; text: unlinkSure.running ? "Yes, unlink this PC" : "Unlink"; onClicked: { if (!unlinkSure.running) { unlinkSure.restart(); return; } unlinkSure.stop(); Home.unlink(); } Timer { id: unlinkSure; interval: 4000 } }
    }
}
