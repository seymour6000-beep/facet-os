import QtQuick
import Quickshell
import Quickshell.Wayland

// 3.2: the Time machine (Greg picked "Lanes" from mock-ups): a lane for each game, last played
// first, with a plate for every copy of its saves, the newest on the right. Click a plate and
// it opens up in copper: go back to it, only its save, or keep it for ever. What you have now
// is always copied first (Rewind.qml, and saves.rs in Alloy Core).
PanelWindow {
    id: win
    visible: Rewind.open
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-timemachine"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property int laneW: 2640
    readonly property int laneH: 300
    readonly property int laneGap: 20
    readonly property int showing: Math.max(1, Math.min(3, Rewind.games.length))
    readonly property int tall: showing * (laneH + laneGap) - laneGap
    readonly property int fullW: laneW + Math.round((tall - laneH) * 0.55)
    readonly property int fullH: 230 + tall
    readonly property real fit: Math.min(1, (width - 60) / fullW, (height - Theme.barHeight - 50) / fullH)
    // the plate that's open
    property int lane: -1
    property string copy: ""
    onVisibleChanged: if (visible) { lane = -1; copy = ""; keys.forceActiveFocus(); }
    Component.onCompleted: keys.forceActiveFocus()
    Connections { target: Rewind; function onGamesChanged() { if (win.lane >= 0 && !(Rewind.games[win.lane] && Rewind.games[win.lane].copies.some(c => c.copy === win.copy))) { win.copy = ""; win.lane = -1; } } }
    function pick(i, c) { Rewind.said = ""; if (lane === i && copy === c) { lane = -1; copy = ""; } else { lane = i; copy = c; } }
    function step(dl, dc) {
        var g = Rewind.games.filter(x => x.copies.length > 0);
        if (g.length === 0) return;
        var i = lane < 0 ? 0 : Math.max(0, Math.min(g.length - 1, lane + dl));
        var l = g[i].copies;
        var at = lane === i ? l.map(c => c.copy).indexOf(copy) : -1;
        at = lane < 0 || at < 0 ? 0 : Math.max(0, Math.min(l.length - 1, at + dc));
        lane = i;
        copy = l[at].copy;
        lanes.positionViewAtIndex(i, ListView.Contain);
    }

    component Words: Text { textFormat: Text.PlainText; color: "#ffffff"; font.family: Theme.font; font.pixelSize: 30; font.weight: Font.DemiBold; elide: Text.ElideRight }
    component Small: Words { font.pixelSize: 26; font.weight: Font.Medium; color: "#dfe7ea" }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0.03, 0.06, 0.08, 0.5) }
    MouseArea { anchors.fill: parent; onClicked: Rewind.open = false }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape) { if (win.copy !== "") win.pick(win.lane, win.copy); else Rewind.open = false; }
            else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !e.isAutoRepeat) {
                var g = Rewind.games[win.lane], c = g ? g.copies.filter(x => x.copy === win.copy)[0] : null;
                if (c && Rewind.playing !== g.id) Rewind.back(g, c, false);
            }
            else if (e.key === Qt.Key_Left) win.step(0, 1);
            else if (e.key === Qt.Key_Right) win.step(0, -1);
            else if (e.key === Qt.Key_Up) win.step(-1, 0);
            else if (e.key === Qt.Key_Down) win.step(1, 0);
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
        MouseArea { anchors.fill: parent }

        Words { x: win.fullW - win.laneW + 230; y: 20; text: "Go back to when it worked"; font.pixelSize: 62; font.weight: Font.Bold }
        Small {
            x: win.fullW - win.laneW + 188
            y: 104
            width: 1900
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            font.pixelSize: 29
            color: Rewind.bad ? "#ffb08a" : Rewind.said !== "" ? Theme.pal.light : "#dfe7ea"
            text: Rewind.said !== "" ? Rewind.said : Rewind.ready && !Rewind.on ? "Nothing new is being copied, because copying game saves is turned off." : "Pick a time. What you have now is copied first, so you can always come forward again."
        }
        SlantKey { anchors.right: parent.right; anchors.rightMargin: 40; y: 40; height: 66; visible: Rewind.ready && !Rewind.on; main: true; icon: "check"; text: "Turn copying on"; onClicked: Rewind.turnOn() }
        Words { visible: Rewind.ready && Rewind.games.length === 0; anchors.horizontalCenter: parent.horizontalCenter; y: 330; text: "Play a Steam game, and its saves are kept here." }

        ListView {
            cacheBuffer: 0      // see Launcher.qml: rows made ahead, in the background, can take the desktop down
            id: lanes
            y: 230
            width: parent.width
            height: win.tall
            spacing: win.laneGap
            clip: Rewind.games.length > 3
            interactive: Rewind.games.length > 3
            boundsBehavior: Flickable.StopAtBounds
            model: Rewind.games
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property var g: modelData
                readonly property bool playing: Rewind.playing === g.id
                width: lanes.width
                height: win.laneH
                GlassPlate {
                    id: plate
                    // every lane lies on one slant, wherever it's scrolled to
                    x: Math.round((win.tall - (row.y - lanes.contentY) - win.laneH) * 0.55)
                    width: win.laneW
                    height: win.laneH
                    kind: "dark"
                    shadow: Rewind.games.length <= 3

                    // ── its copies ──
                    ListView {
                        cacheBuffer: 0      // see Launcher.qml: rows made ahead, in the background, can take the desktop down
                        id: cells
                        x: 780
                        y: 20
                        width: plate.width - x - 44
                        height: plate.height - 40
                        clip: true
                        orientation: ListView.Horizontal
                        layoutDirection: Qt.RightToLeft
                        snapMode: ListView.SnapToItem
                        boundsBehavior: Flickable.StopAtBounds
                        spacing: -128
                        model: row.g.copies
                        currentIndex: win.lane === row.index ? row.g.copies.map(c => c.copy).indexOf(win.copy) : -1
                        onCurrentIndexChanged: if (currentIndex >= 0) show.restart()
                        Timer { id: show; interval: 170; onTriggered: if (cells.currentIndex >= 0) cells.positionViewAtIndex(cells.currentIndex, ListView.Contain) }
                        delegate: Item {
                            id: cell
                            required property var modelData
                            required property int index
                            readonly property var c: modelData
                            readonly property bool on: ListView.isCurrentItem
                            readonly property int slant: Math.round(height * 0.55)
                            width: on ? 1010 : 400
                            height: cells.height
                            Behavior on width { enabled: !Theme.reduceMotion; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                            SlantBox {
                                anchors.fill: parent
                                anchors.topMargin: cell.on ? 0 : 16
                                anchors.bottomMargin: cell.on ? 0 : 16
                                anchors.leftMargin: cell.on ? 0 : 9
                                anchors.rightMargin: cell.on ? 0 : 9
                                slant: Math.round(height * 0.55)
                                round: 10
                                metal: false
                                color: cell.on ? "#d98a5f" : Qt.rgba(1, 1, 1, area.containsMouse ? 0.22 : 0.12)
                                color2: cell.on ? "#a4552e" : color
                            }
                            MouseArea { id: area; anchors.fill: parent; anchors.leftMargin: 60; anchors.rightMargin: 60; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.pick(row.index, cell.c.copy) }
                            Accessible.role: Accessible.Button
                            Accessible.name: Rewind.day(c.made) + ", " + Rewind.time(c.made)
                            // closed: just when
                            Column {
                                visible: !cell.on
                                anchors.centerIn: parent
                                spacing: 4
                                Words { anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: 12; text: Rewind.day(cell.c.made); font.pixelSize: 32 }
                                Small { anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: -8; text: cell.c.why === "Before going back" ? "Before you went back" : Rewind.time(cell.c.made); font.pixelSize: cell.c.why === "Before going back" ? 20 : 24 }
                            }
                            Icon { visible: !cell.on && cell.c.forever === true; x: cell.width - 98; y: 34; facet: "pin"; size: 24; tint: "#f0a37a" }
                            // open: what it is, and what you can do with it
                            Item {
                                visible: cell.on && cell.width > 900
                                anchors.fill: parent
                                Words { x: cell.slant + 14; y: 22; text: Rewind.day(cell.c.made) + ", " + Rewind.time(cell.c.made); font.pixelSize: 44; font.weight: Font.Bold }
                                Small { x: cell.slant - 26; y: 86; width: 760; color: "#ffe9dc"; text: Rewind.why(cell.c) + (cell.c.mods > 0 ? ". " + cell.c.mods + (cell.c.mods === 1 ? " mod" : " mods") + " with it" : "") }
                                Row {
                                    x: cell.slant - 84
                                    y: 160
                                    spacing: -4
                                    visible: !row.playing
                                    SlantKey { height: 62; main: true; enabled: Rewind.busy === ""; icon: "restart"; text: Rewind.busy === cell.c.copy ? "Going back" : "Go back to this"; onClicked: Rewind.back(row.g, cell.c, false) }
                                    SlantKey { height: 62; dark: true; visible: cell.c.mods > 0; enabled: Rewind.busy === ""; text: "Just the save"; onClicked: Rewind.back(row.g, cell.c, true) }
                                    SlantKey { height: 62; dark: true; icon: cell.c.forever ? "check" : "pin"; text: cell.c.forever ? "Kept" : "Keep it"; onClicked: Rewind.keep(row.g, cell.c, !cell.c.forever) }
                                }
                                Words { visible: row.playing; x: cell.slant - 74; y: 172; text: "Close the game to go back"; font.pixelSize: 28 }
                            }
                        }
                    }
                    Small {
                        visible: row.g.copies.length === 0
                        x: 1010
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1400
                        text: row.g.found ? "Nothing kept yet. That starts the next time you play." : "Alloy can't find where this game keeps its saves."
                        color: Theme.plateDim
                    }
                    // ── the game ── (over the copies, so they slide in under it)
                    GlassPlate { width: 960; height: parent.height; kind: "picture"; shadow: false }
                    SlantPic { x: 3; y: 3; width: 954; height: parent.height - 6; shade: 0.9; source: { var f = row.g.hero || row.g.art || ""; return f === "" ? Theme.wallpaperFile(["ocean", "alloysteel", "redrock", "aurora", "dunes"][row.index % 5], 1920, 1080) : f.indexOf("://") > 0 ? f : "file://" + f.split("/").map(encodeURIComponent).join("/"); } }
                    Words { x: plate.west(180) + 40; y: 148; width: 640; text: row.g.name; font.pixelSize: 44; font.weight: Font.Bold; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 28 }
                    Small { x: plate.west(226) + 40; y: 212; width: 600; text: row.playing ? "You're playing it now" : row.g.when !== "" ? "Last played " + row.g.when.replace(/^(Just now|Yesterday)$/, m => m.toLowerCase()) : ""; color: "#ffffff" }
                }
            }
        }
    }
}
