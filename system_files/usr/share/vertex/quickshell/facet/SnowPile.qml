import QtQuick
import Quickshell
import Quickshell.Wayland

// 4.3: at Christmas the snow settles: on the taskbar, and on top of every window that
// isn't maximised. It builds up over a few minutes. Move a window and its snow falls
// off; it starts again where you put it. Only a picture: clicks go straight through.
// Nothing shows over a full-screen game, and with Reduce motion on it just lies there.
// Settings > Look & feel > Snow piles up turns it off.
PanelWindow {
    id: win
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "vertex-snow"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { }

    // Always there at Christmas, only its contents come and go: a surface that comes back
    // later would land in front of a panel that's open (Settings, Updates…).
    readonly property bool showing: Theme.snowPile && !full

    property bool first: true           // Niri tells where windows are on one screen's desktop: the main one
    readonly property bool full: { var t = ToplevelManager.toplevels.values; for (var i = 0; i < t.length; i++) if (t[i].fullscreen) return true; return false; }
    readonly property bool maxed: { var t = ToplevelManager.toplevels.values; for (var i = 0; i < t.length; i++) if (t[i].maximized) return true; return false; }
    readonly property int barTop: height - Theme.barHeight - Theme.gap
    readonly property var pieces: (screen && Ui.barTops[win.screen.name]) || []
    readonly property bool calm: Theme.reduceMotion

    // the windows on this desktop: { id: { x, y, w, segs: [[from, to, openLeft, openRight], …] } }
    property var spots: ({})
    property var ids: []
    property string key: ""
    readonly property var now: first ? work(Windows.list, width, height) : ({})
    onNowChanged: {         // titles change all the time; only places matter here
        var k = JSON.stringify(now);
        if (k === key) return;
        key = k;
        spots = now;
        var l = Object.keys(now).sort();
        if (JSON.stringify(l) !== JSON.stringify(ids)) ids = l;
    }
    function work(list, sw, sh) {
        var up = [], out = {};
        for (var i = 0; i < list.length; i++) {
            var w = list[i];
            if (w.min || w.here === false || !w.g) continue;
            up.push({ id: w.id, x: w.g[0], y: w.g[1], w: w.g[2], h: w.g[3], z: w.active ? 1e9 : (w.z || 0) });
        }
        for (i = 0; i < up.length; i++) {
            var a = up[i];
            // maximised, or its top is off the screen: nothing to lie on
            if (a.y < 14 || a.y > barTop - 20 || a.w >= sw - 4) continue;
            var segs = [[Math.max(0, a.x), Math.min(sw, a.x + a.w), a.x < 0, a.x + a.w > sw]];
            for (var j = 0; j < up.length; j++) {
                var b = up[j];
                if (b === a || b.z <= a.z || b.y > a.y || b.y + b.h < a.y - 16) continue;      // not in front of this edge
                var cut = [];
                segs.forEach(function (s) {
                    if (b.x >= s[1] || b.x + b.w <= s[0]) { cut.push(s); return; }
                    if (b.x > s[0]) cut.push([s[0], b.x, s[2], true]);
                    if (b.x + b.w < s[1]) cut.push([b.x + b.w, s[1], true, s[3]]);
                });
                segs = cut;
            }
            segs = segs.filter(s => s[1] - s[0] > 40);
            if (segs.length > 0) out[a.id] = { x: a.x, y: a.y, w: a.w, segs: segs };
        }
        return out;
    }

    // one slow tick for all of it: a new drawing every few seconds, nothing in between
    property int ticks: 0
    signal fall()
    Timer {
        interval: 4000
        repeat: true
        running: win.showing && !win.calm && Theme.season === "christmas"
        onTriggered: { win.ticks++; win.fall(); }
    }

    // the taskbar's
    property real barAmount: calm ? 0.8 : 0.3
    onFall: if (barAmount < 1) barAmount = Math.min(1, barAmount + 0.015)

    // how much lies on each window, kept while it's covered, away or minimised: only moving
    // it (or its top edge) shakes the snow off
    property var kept: ({})
    Item {
        anchors.fill: parent
        visible: win.showing
        Repeater {
            model: win.ids
            delegate: Item {
                id: cap
                required property string modelData
                readonly property var spot: win.spots[modelData] || null
                readonly property string place: spot ? spot.x + "," + spot.y + "," + spot.w : ""
                readonly property int seed: (parseInt(modelData.replace(/[^0-9]/g, "").slice(-6), 10) || 1) % 97 + 3
                property real amount: win.calm ? 0.8 : 0
                property bool ready: false
                onPlaceChanged: if (ready && place !== "" && !win.calm) { amount = 0; keep(); }          // moved: it fell off
                onAmountChanged: if (ready) keep()
                function keep() { if (place !== "") win.kept[modelData] = { place: place, amount: amount }; }
                Component.onCompleted: {
                    var k = win.kept[modelData];
                    if (k && k.place === place && !win.calm) amount = k.amount;
                    ready = true;
                }
                Connections {
                    target: win
                    function onFall() { if (cap.amount < 1) cap.amount = Math.min(1, cap.amount + (cap.amount < 0.25 ? 0.04 : 0.02)); }
                }
                Repeater {
                    model: cap.spot ? cap.spot.segs : []
                    delegate: SnowBank {
                        required property var modelData
                        x: modelData[0]
                        y: cap.spot ? cap.spot.y : 0
                        width: modelData[1] - modelData[0]
                        openLeft: modelData[2]
                        openRight: modelData[3]
                        deep: 17
                        seed: cap.seed
                        amount: cap.amount
                    }
                }
            }
        }

        // the taskbar, by its pieces (Taskbar.qml says where they are)
        Repeater {
            model: win.pieces
            delegate: SnowBank {
                required property var modelData
                required property int index
                x: modelData.x
                y: win.barTop + modelData.y
                width: modelData.w
                openLeft: modelData.x <= 0
                openRight: modelData.x + modelData.w >= win.width
                deep: win.maxed ? 5 : 15            // out of the way of a maximised window
                seed: 11 + index * 7
                amount: win.barAmount
                readonly property var peak: (win.screen && Ui.barPeaks[win.screen.name]) || null
                bump: peak && Theme.taskbarStyle === "halo" ? peak.rise : 0
                bumpX: peak ? peak.x - x : 0
            }
        }
    }
}
