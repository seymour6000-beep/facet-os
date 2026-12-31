import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// 3.0: the Live desktop's rail (Greg picked it from mock-ups): slanted plates down one side,
// each a step further in than the one above, so they lie on the metal's own line. Part of the
// wallpaper (Wallpaper.qml), under every window. Drag a plate up or down to move it;
// right-click for more. Nothing here runs while a window fills the screen.
Item {
    id: rail
    property bool hold: false                 // a game or a window fills the screen
    property var screen: null
    readonly property bool on: Live.on && width / Math.max(1, height) > 1.2 && rows.length > 0
    readonly property bool awake: Live.on && !hold && visible
    readonly property int gap: 16
    readonly property int plateW: 900
    readonly property var tall: ({ weather: 230, game: 262, music: 200, pc: 200, phone: 230, scene: 150, home: 150, car: 150 })

    // what there is to show right now
    readonly property var rows: Live.plates.filter(p => p === "weather" ? Weather.enabled && Weather.has
        : p === "game" ? rail.game !== null : p === "music" ? rail.player !== null : p === "pc" ? rail.pc !== null
        : p === "phone" ? rail.phone !== null : p === "home" ? Home.linked : p === "car" ? Home.cars.length > 0 : p === "scene" ? Scenes.ready && Scenes.list.length > 0 : false)
    readonly property int total: { var t = 0; for (var i = 0; i < rows.length; i++) t += tall[rows[i]] + (i ? gap : 0); return t; }
    readonly property real s: Math.min(1, height / 1440, width / 2900, (height - Theme.barHeight2 - 70) / Math.max(1, total))
    readonly property real top0: Math.max(44, (height - Theme.barHeight2 - total * s) / 2)
    function offsetOf(i) { var t = 0; for (var k = 0; k < i; k++) t += tall[rows[k]] + gap; return t; }
    // a plate's left end, in the rail's own (unscaled) pixels, for one that's `at` down and `h` tall
    function xOf(at, h) { return Live.side === "left" ? 40 + (total - at - h) * 0.55 : width / s - 46 - at * 0.55 - plateW; }
    // is this place on the desktop under a plate? (new icons are put somewhere else)
    function covers(x, y, w, h) {
        if (!on) return false;
        for (var i = 0; i < rows.length; i++) {
            var at = offsetOf(i), hh = tall[rows[i]], x0 = xOf(at, hh) * s, y0 = top0 + at * s;
            if (x < x0 + plateW * s && x + w > x0 && y < y0 + hh * s && y + h > y0) return true;
        }
        return false;
    }

    // ── what the plates say ──
    property var game: null
    Process {
        id: gameProc
        command: ["facet-steam-recent", "--limit", "1"]
        stdout: StdioCollector { onStreamFinished: { try { var l = JSON.parse(this.text); rail.game = l.length > 0 ? l[0] : null; } catch (e) {} } }
    }
    function lookGame() { if (Live.on && Live.has("game") && !gameProc.running) gameProc.running = true; }
    Component.onCompleted: lookGame()
    Connections { target: Live; function onPlatesChanged() { rail.lookGame(); } function onOnChanged() { rail.lookGame(); } }
    readonly property bool playing: Core.st !== null && Core.st.gaming === true
    onPlayingChanged: if (!playing) lookGame()
    Timer { interval: 900000; repeat: true; running: rail.awake; onTriggered: rail.lookGame() }

    readonly property var player: {
        var all = Mpris.players ? Mpris.players.values : [], best = null;
        for (var i = 0; i < all.length; i++) {
            if (!all[i] || String(all[i].trackTitle || "") === "") continue;
            if (all[i].isPlaying) return all[i];
            if (!best) best = all[i];
        }
        return best;
    }

    property var pc: null
    Process {
        running: rail.awake && Live.has("pc")
        command: ["/usr/libexec/facet/tasks.py", "heat"]
        stdout: SplitParser { onRead: line => { try { rail.pc = JSON.parse(String(line)); } catch (e) {} } }
    }

    readonly property var phone: { var l = Phone.home ? Phone.list.filter(p => p.reachable) : []; return l.length > 0 ? l[0] : null; }

    function menuOf(id) {
        var i = rows.indexOf(id), above = rows[i - 1], below = rows[i + 1], name = Live.all.filter(a => a.id === id)[0].name;
        return [
            { title: name },
            { label: "Move up", action: () => { if (above) Live.move(id, Live.plates.indexOf(above)); }, facet: "back" },
            { label: "Move down", action: () => { if (below) Live.move(id, Live.plates.indexOf(below)); }, facet: "next" },
            { label: "Take it off the desktop", action: () => Live.show(id, false), facet: "close" },
            Menus.sep,
            { label: Live.side === "left" ? "Put them on the right" : "Put them on the left", action: () => Live.set("side", Live.side === "left" ? "right" : "left"), facet: "taskbar" },
            { label: "Live desktop settings", action: () => Ui.openSettings("live"), facet: "settings" }
        ];
    }

    component Words: Text { textFormat: Text.PlainText; color: "#ffffff"; font.family: Theme.font; font.pixelSize: 26; font.weight: Font.DemiBold; elide: Text.ElideRight }
    component Small: Words { font.pixelSize: 24; font.weight: Font.Medium; color: "#dfe7ea" }
    component Bar: Item {
        id: mt
        property real v: 0
        property color tone: Theme.pal.light
        height: 14
        SlantBox { anchors.fill: parent; slant: 8; round: 3; metal: false; color: Qt.rgba(1, 1, 1, 0.18) }
        SlantBox { visible: mt.v > 0.01; width: Math.max(14, parent.width * Math.min(1, mt.v)); height: parent.height; slant: 8; round: 3; metal: false; color: mt.tone; Behavior on width { enabled: !Theme.reduceMotion; NumberAnimation { duration: 500; easing.type: Easing.OutCubic } } }
    }
    component Tap: Item {
        id: tp
        property string icon
        property string says
        signal clicked()
        width: 52; height: 46
        SlantBox { anchors.fill: parent; slant: 20; round: 7; metal: false; color: Qt.rgba(1, 1, 1, tapArea.containsMouse ? 0.28 : 0.14) }
        Icon { anchors.centerIn: parent; facet: tp.icon; size: 21; tint: "#ffffff" }
        Accessible.role: Accessible.Button
        Accessible.name: tp.says
        MouseArea { id: tapArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tp.clicked() }
    }

    Item {
        visible: rail.on
        y: rail.top0
        scale: rail.s
        transformOrigin: Item.TopLeft
        width: rail.width / rail.s
        Repeater {
            model: ScriptModel { values: rail.rows }
            Item {
                id: row
                required property string modelData
                required property int index
                readonly property int at: rail.offsetOf(index)
                width: rail.plateW
                height: rail.tall[modelData] || 200
                z: grab.drag.active ? 5 : 0
                x: rail.xOf(y, height)                 // it follows the slant while you drag it too
                Binding on y { when: !grab.drag.active; value: row.at; restoreMode: Binding.RestoreNone }
                Behavior on y { enabled: !grab.drag.active && !Theme.reduceMotion; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                MouseArea {
                    id: grab
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    hoverEnabled: true
                    drag.target: row
                    drag.axis: Drag.YAxis
                    drag.threshold: 12
                    drag.minimumY: -40
                    drag.maximumY: rail.total
                    onPressed: Ui.closeAll()
                    onReleased: {
                        if (!drag.active) return;
                        // where its middle ended up among the others
                        var mid = row.y + row.height / 2, to = 0;
                        for (var i = 0; i < rail.rows.length; i++) if (i !== row.index && rail.offsetOf(i) + rail.tall[rail.rows[i]] / 2 < mid) to = i + (i > row.index ? 0 : 1);
                        var next = rail.rows.filter(p => p !== row.modelData)[to];           // the one it now stands above
                        var rest = Live.plates.filter(p => p !== row.modelData);
                        Live.move(row.modelData, next ? rest.indexOf(next) : rest.length);
                    }
                    onClicked: e => {
                        if (e.button === Qt.RightButton) { var pt = mapToItem(null, e.x, e.y); Ui.openMenu(rail.menuOf(row.modelData), pt.x, rail.screen, pt.y); return; }
                        if (body.item && body.item.tap) body.item.tap();
                    }
                }
                Loader {
                    id: body
                    anchors.fill: parent
                    sourceComponent: ({ weather: pWeather, game: pGame, music: pMusic, pc: pPc, phone: pPhone, scene: pScene, home: pHome, car: pCar })[row.modelData]
                }
            }
        }
    }

    Component {
        id: pWeather
        GlassPlate {
            id: we
            kind: "metal"
            readonly property var d: Weather.has ? Weather.data : null
            function tap() { Ui.weatherRight = rail.width / 2; Ui.flyoutScreen = rail.screen; Ui.toggleWeather(); }
            Icon { x: we.west(74) + 26; y: 40; facet: we.d ? "weather-" + we.d.current.icon : ""; size: 68; tint: Weather.has ? Weather.tintOf(we.d.current.icon) : Theme.text }
            Words { id: deg; x: we.west(74) + 116; y: 22; text: we.d ? we.d.current.temp + "°" : ""; font.pixelSize: 88; font.weight: Font.Bold; color: Theme.text }
            Words { x: deg.x + deg.width + 34; y: 44; width: 380; text: we.d ? we.d.current.word : ""; font.pixelSize: 29; color: Theme.text }
            Small { x: deg.x + deg.width + 14; y: 84; width: 380; text: we.d ? "High " + we.d.high + "°, low " + we.d.low + "°" : ""; color: Theme.dim }
            Small { x: we.west(178) + 40; y: 162; width: 640; text: Weather.storm ? Weather.storm.title : we.d ? we.d.place : ""; color: Weather.storm ? Theme.bad : Theme.dim; font.weight: Weather.storm ? Font.DemiBold : Font.Medium }
        }
    }
    Component {
        id: pGame
        GlassPlate {
            id: ga
            kind: "picture"
            readonly property var g: rail.game
            function play() { if (g) Ui.run(["facet-open", "steam", "steam://rungameid/" + g.appid]); }
            SlantPic { anchors.fill: parent; anchors.margins: 3; shade: 0.88; source: { var f = ga.g ? ga.g.hero || ga.g.poster || "" : ""; return f === "" ? Theme.wallpaperFile("nighthaul", 1920, 1080) : f.indexOf("://") > 0 ? f : "file://" + f.split("/").map(encodeURIComponent).join("/"); } }
            Words { x: ga.west(136) + 40; y: 108; width: 660; text: ga.g ? ga.g.name : ""; font.pixelSize: 42; font.weight: Font.Bold }
            SlantKey { id: playKey; x: ga.west(212) + 40; y: 180; main: true; icon: "play"; text: "Play"; onClicked: ga.play() }
            SlantKey { id: bookKey; x: playKey.x + playKey.width - 6; y: 180; visible: ga.g !== null && Truck.isTruck(ga.g.appid); dark: true; icon: "truck"; text: "Logbook"; onClicked: Truck.open = true }
            Small { x: (bookKey.visible ? bookKey.x + bookKey.width : playKey.x + playKey.width) + 16; y: 194; text: ga.g ? ga.g.when : ""; color: "#ffffff" }
        }
    }
    Component {
        id: pMusic
        GlassPlate {
            id: mu
            kind: "copper"
            readonly property var p: rail.player
            readonly property string art: p ? String(p.trackArtUrl || "") : ""
            function tap() { if (p && p.canTogglePlaying) p.togglePlaying(); }
            SlantPic { visible: mu.art !== ""; x: 3; y: 3; width: 330; height: mu.height - 6; slant: Math.round(height * 0.55); source: mu.art }
            SlantBox { visible: mu.art === ""; x: 3; y: 3; width: 330; height: mu.height - 6; slant: Math.round(height * 0.55); round: 11; metal: false; color: Qt.rgba(0.2, 0.07, 0.02, 0.28) }
            Icon { visible: mu.art === ""; x: 140; anchors.verticalCenter: parent.verticalCenter; facet: "music"; size: 60; tint: Qt.rgba(1, 1, 1, 0.7) }
            Words { x: 384; y: 28; width: 420; text: mu.p ? String(mu.p.trackTitle || "") : ""; font.pixelSize: 34; font.weight: Font.Bold }
            Small { x: 360; y: 74; width: 420; text: mu.p ? String(mu.p.trackArtist || mu.p.identity || "") : ""; color: "#ffe9dc" }
            Row {
                x: 316; y: 128
                spacing: 2
                Tap { icon: "back"; says: "The one before"; enabled: mu.p !== null && mu.p.canGoPrevious; opacity: enabled ? 1 : 0.4; onClicked: mu.p.previous() }
                Tap { width: 74; icon: mu.p && mu.p.isPlaying ? "pause" : "play"; says: mu.p && mu.p.isPlaying ? "Pause" : "Play"; onClicked: mu.tap() }
                Tap { icon: "next"; says: "The next one"; enabled: mu.p !== null && mu.p.canGoNext; opacity: enabled ? 1 : 0.4; onClicked: mu.p.next() }
            }
        }
    }
    Component {
        id: pPc
        GlassPlate {
            id: he
            kind: "dark"
            function tap() { Ui.run(["facet-open", "taskmanager"]); }
            readonly property var lines: { var p = rail.pc, l = []; if (!p) return l; if (p.gpu) l.push(["Graphics", p.gpu.temp, p.gpu.load]); l.push(["Processor", p.cpu.temp, p.cpu.load]); if (!p.gpu) l.push(["Memory", null, 100 * p.mem.used / Math.max(1, p.mem.total)]); return l; }
            Repeater {
                model: he.lines.length
                Item {
                    id: hl
                    required property int index
                    readonly property var l: he.lines[index] || ["", null, 0]
                    readonly property bool hot: l[1] !== null && l[1] >= 85
                    x: he.west(26 + index * 80 + 30) + 40
                    y: 24 + index * 80
                    width: 660; height: 66
                    Words { text: hl.l[0] }
                    Words { anchors.right: parent.right; text: (hl.l[1] !== null && hl.l[1] !== undefined ? hl.l[1] + "°   " : "") + Math.round(hl.l[2]) + "%"; color: hl.hot ? "#ff9d6b" : "#ffffff" }
                    Bar { y: 40; width: parent.width; v: hl.l[2] / 100; tone: hl.hot ? "#e8743b" : hl.index === 1 ? "#e08e5f" : Theme.pal.light }
                }
            }
        }
    }
    Component {
        id: pPhone
        GlassPlate {
            id: ph
            kind: "dark"
            readonly property var p: rail.phone
            readonly property var n: p && p.notifications && p.notifications.length > 0 ? p.notifications[0] : null
            function tap() { if (p) Phone.toggle(p.id); }
            Icon { x: ph.west(50) + 34; y: 32; facet: "phone"; size: 36; tint: Theme.pal.light }
            Words { x: ph.west(50) + 88; y: 32; width: 420; text: ph.p ? ph.p.name : ""; font.pixelSize: 30; font.weight: Font.Bold }
            Words { anchors.right: parent.right; anchors.rightMargin: 60; y: 34; visible: ph.p !== null && ph.p.battery >= 0; text: ph.p ? ph.p.battery + "%" + (ph.p.charging ? ", charging" : "") : ""; color: ph.p && ph.p.battery < 20 && !ph.p.charging ? "#ff9d6b" : "#ffffff" }
            Small { x: ph.west(106) + 40; y: 90; width: 640; text: ph.n ? ph.n.app : "Nothing new"; color: Theme.plateDim }
            Words { x: ph.west(150) + 40; y: 132; width: 650; visible: ph.n !== null; text: ph.n ? ph.n.text : ""; font.weight: Font.Medium }
        }
    }
    Component {
        id: pHome
        GlassPlate {
            id: ho
            kind: Home.ok && Home.rooms.some(r => r.on) ? "copper" : "dark"
            function tap() { Home.open = true; }
            Icon { x: ho.west(75) + 60; anchors.verticalCenter: parent.verticalCenter; facet: "home"; size: 54; tint: "#ffffff" }
            Words { x: ho.west(60) + 146; y: 36; width: 480; text: "Home"; font.pixelSize: 36; font.weight: Font.Bold }
            Small { x: ho.west(100) + 146; y: 84; width: 560; text: Home.summary }
        }
    }
    Component {
        id: pCar
        GlassPlate {
            id: ca
            readonly property var c: Home.cars[0] || null
            readonly property real full: c && Home.levelOf(c) !== null ? Home.levelOf(c) : -1
            kind: c && Home.carNeeds(c) !== "" ? "copper" : "dark"
            function tap() { if (c) Home.look(c.id); }
            Icon { x: ca.west(75) + 60; anchors.verticalCenter: parent.verticalCenter; facet: "wheel"; size: 54; tint: "#ffffff" }
            Words { x: ca.west(52) + 146; y: 22; width: 420; text: ca.c ? ca.c.name : ""; font.pixelSize: 36; font.weight: Font.Bold }
            Words { anchors.right: parent.right; anchors.rightMargin: 60; y: 22; visible: ca.full >= 0; text: Math.round(ca.full) + "%"; font.pixelSize: 36; font.weight: Font.Bold }
            Small { x: ca.west(84) + 146; y: 68; width: 560; text: ca.c ? Home.saysCar(ca.c) : "" }
            SlantBox { visible: ca.full >= 0; x: ca.west(124) + 140; y: 114; width: 590; height: 12; slant: 7; round: 3; metal: false; color: Qt.rgba(1, 1, 1, 0.2) }
            SlantBox { visible: ca.full > 0; x: ca.west(124) + 140; y: 114; width: Math.max(14, 590 * Math.min(100, ca.full) / 100); height: 12; slant: 7; round: 3; metal: false; color: "#ffffff" }
        }
    }
    Component {
        id: pScene
        GlassPlate {
            id: sc
            kind: Scenes.current ? "picture" : "sheet"
            readonly property color ink: Scenes.current ? "#ffffff" : Theme.text
            function tap() { Scenes.open = true; }
            SlantPic { visible: Scenes.current !== null; anchors.fill: parent; anchors.margins: 3; shade: 0.7; source: Scenes.current ? Theme.wallpaperFile(Scenes.current.picture, 1920, 1080) : "" }
            Icon { x: sc.west(75) + 60; anchors.verticalCenter: parent.verticalCenter; facet: Scenes.current ? Scenes.current.icon : "shifter"; size: 54; tint: sc.ink }
            Words { x: sc.west(60) + 146; y: 36; width: 480; text: Scenes.current ? Scenes.current.name : "Neutral"; font.pixelSize: 36; font.weight: Font.Bold; color: sc.ink }
            Small { x: sc.west(100) + 146; y: 84; text: "Click to shift"; color: Scenes.current ? "#dfe7ea" : Theme.dim }
        }
    }
}
