import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// 2.4: what you see while windows snap (vertex-snap does the work, and says what to show
// through facet/snap.sock):
//   dragging: a sheet of glass where the window would land, and near the top of the screen a
//             row of little layouts to drop it on
//   Super+Z, or resting on a window's maximise button: the same layouts, to click or by number
//   after a window has landed: your other windows, to pick what goes beside it
Scope {
    id: snap
    property var drag: null              // { output, row, lit, ghost }
    property var menu: null              // { output, id, layouts, at }
    property var assist: null            // { output, places, skip }
    property string where: ""            // the screen the ghost was last on (it fades out there)

    function took(line) {
        var m;
        try { m = JSON.parse(line); } catch (e) { return; }
        if (m.t === "drag") { drag = m; where = m.output; menu = null; assist = null; }
        else if (m.t === "idle") drag = null;
        else if (m.t === "menu") { if (m.hover && menu) return; Ui.closeAll(); assist = null; menu = menu ? null : m; }
        else if (m.t === "assist") offer(m);
    }
    function tell(o) { if (door.connected) { door.write(JSON.stringify(o) + "\n"); door.flush(); } }
    // where windows can be: the screen without the taskbar
    readonly property string areas: Quickshell.screens.map(s => s.name + ":" + s.width + ":" + (s.height - (Ui.taskbarAutoHide ? 0 : Theme.barHeight + Theme.gap))).join("|")
    onAreasChanged: hello()
    function hello() {
        if (!door.connected) return;
        tell({ do: "shell" });
        areas.split("|").forEach(a => { var p = a.split(":"), n = p.length; if (n >= 3) tell({ do: "area", output: p.slice(0, n - 2).join(":"), area: [0, 0, +p[n - 2], +p[n - 1]] }); });
    }
    Socket {
        id: door
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/facet/snap.sock"
        connected: true
        parser: SplitParser { onRead: line => snap.took(line) }
        onConnectionStateChanged: { if (connected) snap.hello(); else { snap.drag = null; again.restart(); } }
    }
    Timer { id: again; interval: 2000; onTriggered: if (!door.connected) door.connected = true }
    Timer { interval: 5000; repeat: true; running: !door.connected; onTriggered: door.connected = true }

    // one little layout: metal plates, the lit one in your accent
    component Mini: Item {
        id: mini
        property var zones: []           // [x, y, w, h] in this item's pixels
        property int lit: -1
        Rectangle { anchors.fill: parent; radius: 6; color: Qt.rgba(1, 1, 1, 0.07); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10) }
        Repeater {
            model: mini.zones
            Rectangle {
                required property var modelData
                required property int index
                readonly property bool on: mini.lit === index
                x: modelData[0]; y: modelData[1]; width: modelData[2]; height: modelData[3]
                radius: 3
                gradient: Gradient {
                    GradientStop { position: 0; color: on ? Theme.pal.light : Qt.rgba(0.88, 0.93, 0.95, 0.80) }
                    GradientStop { position: 1; color: on ? Theme.accentOnDark : Qt.rgba(0.60, 0.68, 0.72, 0.62) }
                }
            }
        }
    }
    component Plate: Item {              // dark glass under a metal rail, like the taskbar
        Rectangle { anchors.fill: parent; anchors.margins: -7; anchors.topMargin: -2; radius: 18; color: Qt.rgba(0.02, 0.05, 0.07, 0.14) }
        Rectangle {
            anchors.fill: parent
            radius: 12
            border.width: 1
            border.color: Theme.glint
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.thin(Theme.plateTop, 0.92) }
                GradientStop { position: 1; color: Theme.thin(Theme.plateBottom, 0.94) }
            }
        }
        Rectangle { x: 14; width: parent.width - 28; height: 3; radius: 1.5; gradient: Gradient { GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } } }
    }

    // ── while a window is dragged: it takes no clicks ──
    readonly property bool busy: drag !== null && (drag.ghost !== null || drag.row !== null)
    onBusyChanged: if (!busy) fade.restart()
    Binding { target: Ui; property: "snapping"; value: snap.busy || snap.assist !== null }        // (the clock's block makes room)
    Timer { id: fade; interval: 260 }
    Variants {
        model: snap.busy || fade.running ? Quickshell.screens.filter(s => s.name === snap.where) : []
        delegate: Component {
            PanelWindow {
                id: air
                required property var modelData
                screen: modelData
                anchors { top: true; bottom: true; left: true; right: true }
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "vertex-snap"
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                mask: Region {}
                color: "transparent"
                Rectangle {
                    id: ghost
                    property var r: null
                    readonly property var now: snap.drag ? snap.drag.ghost : null
                    property bool still: true        // the first place it shows at: no sliding there
                    onNowChanged: if (now) { still = r === null || opacity === 0; r = now; still = false; }
                    Component.onCompleted: if (now) { r = now; still = false; }
                    x: r ? r[0] + 7 : 0
                    y: r ? r[1] + 7 : 0
                    width: r ? r[2] - 14 : 0
                    height: r ? r[3] - 14 : 0
                    Behavior on x { enabled: !ghost.still && !Theme.reduceMotion; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    Behavior on y { enabled: !ghost.still && !Theme.reduceMotion; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    Behavior on width { enabled: !ghost.still && !Theme.reduceMotion; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    Behavior on height { enabled: !ghost.still && !Theme.reduceMotion; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    opacity: now ? 1 : 0
                    scale: now || Theme.reduceMotion ? 1 : 0.97
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                    Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    radius: 12
                    border.width: 2
                    border.color: Theme.rail
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.rgba(0.86, 0.95, 0.97, 0.46) }
                        GradientStop { position: 1; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.42) }
                    }
                    Rectangle { anchors.fill: parent; anchors.margins: 2; radius: 10; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.35) }
                }
                Item {
                    id: row
                    property var d: null
                    readonly property var now: snap.drag ? snap.drag.row : null
                    onNowChanged: if (now) d = now
                    Component.onCompleted: if (now) d = now
                    x: d ? d.rect[0] : 0
                    width: d ? d.rect[2] : 0
                    height: d ? d.rect[3] : 0
                    y: now ? (d ? d.rect[1] : 0) : -height - 20
                    Behavior on y { enabled: !Theme.reduceMotion; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Plate { anchors.fill: parent }
                    Repeater {
                        model: row.d ? row.d.cards.length : 0
                        Mini {
                            required property int index
                            readonly property var c: row.d.cards[index]
                            x: c.rect[0] - row.d.rect[0]
                            y: c.rect[1] - row.d.rect[1]
                            width: c.rect[2]
                            height: c.rect[3]
                            zones: c.zones.map(z => [z[0] - c.rect[0], z[1] - c.rect[1], z[2], z[3]])
                            lit: snap.drag && snap.drag.lit && snap.drag.lit[0] === index ? snap.drag.lit[1] : -1
                        }
                    }
                }
            }
        }
    }

    // ── Super+Z: the layouts ──
    Variants {
        model: snap.menu ? Quickshell.screens.filter(s => s.name === snap.menu.output) : []
        delegate: Component {
            PanelWindow {
                id: pick
                required property var modelData
                screen: modelData
                anchors { top: true; bottom: true; left: true; right: true }
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "vertex-snap-menu"
                // from the maximise button: only the card takes the pointer, so the button still works
                readonly property bool light: snap.menu !== null && snap.menu.hover === true
                WlrLayershell.keyboardFocus: light ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
                mask: Region { item: pick.light ? card : everything }
                Item { id: everything; anchors.fill: parent }
                Timer { interval: 1500; running: pick.light && !cardHover.hovered; onTriggered: snap.menu = null }
                color: "transparent"
                readonly property var ls: snap.menu ? snap.menu.layouts : []
                property int first: -1           // the layout picked by number; the next number is the place in it
                function choose(l, z) {
                    if (!snap.menu) return;
                    var id = snap.menu.id;
                    snap.menu = null;
                    snap.tell({ do: "put", id: id, layout: l, zone: z });
                }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: snap.menu = null }
                Item {
                    focus: true
                    Component.onCompleted: forceActiveFocus()
                    Keys.onPressed: e => {
                        e.accepted = true;
                        var n = e.key - Qt.Key_1;
                        if (e.key === Qt.Key_Escape || e.key === Qt.Key_Z) snap.menu = null;
                        else if (n >= 0 && n < 9) {
                            if (pick.first < 0) { if (n < pick.ls.length) pick.first = n; }
                            else if (n < pick.ls[pick.first].length) pick.choose(pick.first, n);
                        } else if (e.key === Qt.Key_Backspace) pick.first = -1;
                    }
                }
                Item {
                    id: card
                    readonly property real cw: 150
                    readonly property real ch: Math.round(cw * (pick.height - 62) / Math.max(1, pick.width) * (pick.width > 2 * pick.height ? 1.15 : 1))
                    readonly property var at: snap.menu ? snap.menu.at : null
                    readonly property int across: Math.max(1, Math.min(pick.ls.length, Math.floor((pick.width - 100) / (cw + 16))))
                    width: across * (cw + 16) + 24
                    height: Math.ceil(pick.ls.length / across) * (ch + 16) + 66
                    x: Math.max(12, Math.min(pick.width - width - 12, at ? at[0] + at[2] / 2 - width / 2 : (pick.width - width) / 2))
                    y: Math.max(12, Math.min(pick.height - height - 90, at ? at[1] + 52 : 60))
                    opacity: 0
                    transform: Translate { id: rise; y: Theme.reduceMotion ? 0 : -16 }
                    Component.onCompleted: { opacity = 1; rise.y = 0; }
                    Behavior on opacity { NumberAnimation { duration: 130 } }
                    MouseArea { anchors.fill: parent }
                    HoverHandler { id: cardHover }
                    Plate { anchors.fill: parent }
                    Text {
                        x: 22; y: 17
                        text: pick.first >= 0 ? "Now the place: 1 to " + pick.ls[pick.first].length : "Where should this window go?"
                        color: Theme.plateText
                        font.family: Theme.font
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                    }
                    Repeater {
                        model: pick.ls.length
                        Mini {
                            id: one
                            required property int index
                            x: 20 + (index % card.across) * (card.cw + 16)
                            y: 52 + Math.floor(index / card.across) * (card.ch + 16)
                            width: card.cw
                            height: card.ch
                            opacity: pick.first < 0 || pick.first === index ? 1 : 0.4
                            zones: pick.ls[index].map(z => [4 + z[0] * (width - 6), 4 + z[1] * (height - 6), z[2] * (width - 6) - 2, z[3] * (height - 6) - 2])
                            lit: over.containsMouse ? at(over.mouseX, over.mouseY) : -1
                            function at(px, py) {
                                for (var i = 0; i < zones.length; i++) { var z = zones[i]; if (px >= z[0] - 2 && px < z[0] + z[2] + 2 && py >= z[1] - 2 && py < z[1] + z[3] + 2) return i; }
                                return -1;
                            }
                            Repeater {               // its number, or its places' numbers once it's picked
                                model: pick.first === one.index ? one.zones.length : pick.first < 0 ? 1 : 0
                                Text {
                                    required property int index
                                    readonly property var spot: pick.first === one.index ? one.zones[index] : [0, 0, 22, 24]
                                    x: spot[0] + (spot[2] - width) / 2
                                    y: spot[1] + (spot[3] - height) / 2
                                    text: pick.first === one.index ? index + 1 : one.index + 1
                                    color: Theme.plateText
                                    font.family: Theme.font
                                    font.pixelSize: pick.first === one.index ? 17 : 12
                                    font.weight: Font.DemiBold
                                }
                            }
                            MouseArea {
                                id: over
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { var z = one.at(mouseX, mouseY); if (z >= 0) pick.choose(one.index, z); }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── what goes beside it? your other windows, in the next empty place ──
    // The list is made here, before the window exists: a window that closed itself while it was being
    // made stayed behind, and came back empty the next time (2.5).
    property var besideWins: []          // as they were when it opened: nothing moves under the pointer
    property int besideAt: 0
    property int besideHot: 0
    function offer(m) {
        var w = others(m.skip || []);
        besideWins = w;
        besideAt = 0;
        besideHot = 0;
        assist = w.length > 0 && m.places.length > 0 ? m : null;
    }
    IpcHandler {
        target: "snap"
        function beside(): string { return snap.assist ? String(snap.besideWins.length) : "closed"; }
    }
    function others(skip) {
        var out = [];
        for (var i = 0; i < Windows.list.length; i++) {
            var w = Windows.list[i], n = parseInt(String(w.id).slice(-13, -1), 10);
            var app = Windows.strip(w.app || w.cls);
            if (isNaN(n) || skip.indexOf(n) >= 0 || !Windows.shown(w) || app === "" || app === "vertex-picker" || app.indexOf("steam_app_") === 0) continue;
            var e = Windows.entryFor(app);
            out.push({ n: n, top: w.z || 0, away: w.min === true, title: w.title || (e ? e.name : app), icons: [e ? String(e.icon) : "", app, "application-x-executable"] });
        }
        out.sort((p, q) => q.top - p.top);
        return out.slice(0, 12);
    }
    Variants {
        model: snap.assist ? Quickshell.screens.filter(s => s.name === snap.assist.output) : []
        delegate: Component {
            PanelWindow {
                id: beside
                required property var modelData
                screen: modelData
                anchors { top: true; bottom: true; left: true; right: true }
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "vertex-snap-beside"
                BackgroundEffect.blurRegion: Theme.glass && sheet.visible ? sheetBlur : null
                Region { id: sheetBlur; item: sheet }
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
                color: "transparent"
                readonly property var wins: snap.besideWins
                readonly property int at: snap.besideAt
                readonly property int hot: snap.besideHot
                readonly property var place: snap.assist && at < snap.assist.places.length ? snap.assist.places[at] : null
                function take(i) {
                    var w = wins[i];
                    if (!w || !place) return;
                    snap.tell({ do: "put", id: w.n, zone: place.zone, bring: w.away });
                    var left = wins.filter((_, k) => k !== i);
                    if (left.length === 0 || at + 1 >= snap.assist.places.length) { snap.assist = null; return; }
                    snap.besideWins = left;
                    snap.besideHot = 0;
                    snap.besideAt++;
                }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: snap.assist = null }
                Item {
                    focus: true
                    Component.onCompleted: forceActiveFocus()
                    Keys.onPressed: e => {
                        e.accepted = true;
                        var n = beside.wins.length;
                        if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab) snap.besideHot = (beside.hot + 1) % n;
                        else if (e.key === Qt.Key_Left) snap.besideHot = (beside.hot + n - 1) % n;
                        else if (e.key === Qt.Key_Down) snap.besideHot = Math.min(n - 1, beside.hot + grid.across);
                        else if (e.key === Qt.Key_Up) snap.besideHot = Math.max(0, beside.hot - grid.across);
                        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) beside.take(beside.hot);
                        else if (e.key !== Qt.Key_Meta && e.key !== Qt.Key_Super_L) snap.assist = null;
                    }
                }
                Item {
                    id: sheet
                    visible: beside.place !== null
                    x: beside.place ? beside.place.rect[0] + 7 : 0
                    y: beside.place ? beside.place.rect[1] + 7 : 0
                    width: beside.place ? beside.place.rect[2] - 14 : 0
                    height: beside.place ? beside.place.rect[3] - 14 : 0
                    opacity: 0
                    Component.onCompleted: opacity = 1
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                    MouseArea { anchors.fill: parent }
                    Rectangle {
                        anchors.fill: parent
                        radius: 12
                        border.width: 2
                        border.color: Theme.rail
                        gradient: Gradient {
                            GradientStop { position: 0; color: Theme.glassSheet }
                            GradientStop { position: 1; color: Theme.glassSheet2 }
                        }
                    }
                    IconButton {
                        anchors.right: parent.right
                        anchors.margins: 12
                        anchors.top: parent.top
                        facet: "close"
                        iconSize: 18
                        tint: Theme.text
                        onClicked: snap.assist = null
                    }
                    Text {
                        id: head
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Math.max(16, grid.y - 48)
                        text: "What goes here?"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 24
                        font.weight: Font.DemiBold
                    }
                    Item {
                        id: grid
                        readonly property int cw: 230
                        readonly property int ch: 124
                        readonly property int across: Math.max(1, Math.min(beside.wins.length, Math.floor((parent.width - 40) / (cw + 14))))
                        readonly property int fit: Math.max(1, Math.floor((parent.height - 90) / (ch + 14)))
                        readonly property int rows: Math.min(fit, Math.ceil(beside.wins.length / across))
                        width: across * (cw + 14) - 14
                        height: rows * (ch + 14)
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Math.max(64, (parent.height - height) / 2)
                        Repeater {
                            model: beside.wins.slice(0, grid.across * grid.rows)
                            Item {
                                id: tile
                                required property var modelData
                                required property int index
                                readonly property bool on: beside.hot === index
                                x: (index % grid.across) * (grid.cw + 14)
                                y: Math.floor(index / grid.across) * (grid.ch + 14)
                                width: grid.cw
                                height: grid.ch
                                SlantBox { x: 3; y: 5; width: parent.width; height: parent.height; slant: 26; round: 10; metal: false; color: Qt.rgba(0.02, 0.05, 0.07, 0.14) }
                                SlantBox {
                                    anchors.fill: parent
                                    slant: 26
                                    round: 10
                                    metal: false
                                    color: tile.on ? Theme.litTop : Theme.over(0.065)
                                    color2: tile.on ? Theme.litBottom : color
                                    edge: tile.on ? "transparent" : Theme.over(0.14)
                                }
                                Icon { anchors.horizontalCenter: parent.horizontalCenter; y: 20; names: tile.modelData.icons; size: 46; ownInk: tile.on ? Theme.litInk : "transparent"; opacity: tile.modelData.away ? 0.6 : 1 }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: 80
                                    width: parent.width - 56
                                    horizontalAlignment: Text.AlignHCenter
                                    text: tile.modelData.title
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    color: tile.on ? Theme.litInk : Theme.text
                                    font.family: Theme.font
                                    font.pixelSize: 16
                                    font.weight: Font.DemiBold
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: snap.besideHot = tile.index
                                    onClicked: beside.take(tile.index)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
