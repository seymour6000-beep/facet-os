import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

// 5.2: Task Manager. On top, how hard the PC is working; below, what's running, with
// each app's processes added up, and End task for one that's stuck.
// tasks.py does the looking and the ending.
FloatingWindow {
    id: win

    readonly property string helper: "/usr/libexec/facet/tasks.py"
    property var now: null
    property var items: ({})                 // key -> what tasks.py said last
    property string sortBy: "cpu"            // name / cpu / mem
    property bool sortDown: true
    property string show: "apps"             // apps / all
    property string query: ""
    property string picked: ""
    property var asking: null                // "End it?": { key, name }
    property var ending: ({})                // key -> true while it's closing
    property var stuckList: []               // didn't close when asked: [{ name, key, left }]
    // one window at a time, so Enter always means the one you're reading
    readonly property var stuck: asking === null && stuckList.length > 0 ? stuckList[0] : null
    function unstick() { stuckList = stuckList.slice(1); }
    property string toast: ""
    readonly property int span: 60           // two minutes
    property var hist: ({ cpu: [], gpu: [], mem: [], down: [], up: [], read: [], write: [] })
    property real netTop: 1e6                // the graph's full height, bytes a second
    property real diskTop: 2e7

    title: "Task Manager"
    implicitWidth: 1240
    implicitHeight: 780
    minimumSize: Qt.size(820, 560)
    color: Theme.glassPaper
    BackgroundEffect.blurRegion: Theme.glass ? windowGlass : null      // 2.3
    Region { id: windowGlass; item: win.contentItem }
    onVisibleChanged: if (!visible) Qt.quit()
    Component.onCompleted: keys.forceActiveFocus()

    Process {
        id: watcher
        running: win.visible
        command: [win.helper, "watch"]
        stdout: SplitParser { onRead: line => win.take(line) }
        onExited: if (win.visible) again.start()
    }
    Timer { id: again; interval: 1500; onTriggered: watcher.running = true }

    function take(line) {
        var d = null;
        try { d = JSON.parse(line); } catch (e) { return; }
        if (!d || !d.items) return;
        var m = {};
        for (var i = 0; i < d.items.length; i++) m[d.items[i].key] = d.items[i];
        items = m;
        now = d;
        var add = function (l, v) { return l.concat([v || 0]).slice(-win.span); };
        var h = hist;
        var down = add(h.down, d.net.down);
        var up = add(h.up, d.net.up);
        var rd = add(h.read, d.disk.read);
        var wr = add(h.write, d.disk.write);
        netTop = Math.max(1e6, Math.max.apply(null, down.concat(up)) * 1.1);
        diskTop = Math.max(2e7, Math.max.apply(null, rd.concat(wr)) * 1.1);
        hist = { cpu: add(h.cpu, d.cpu.load / 100), gpu: add(h.gpu, d.gpu ? d.gpu.load / 100 : 0), mem: add(h.mem, d.mem.total ? d.mem.used / d.mem.total : 0), down: down, up: up, read: rd, write: wr };
        if (picked !== "" && !m[picked]) picked = "";
        arrange();
    }

    // ---- the list: rows keep their place while you point at them, so what you click is what you meant ----
    ListModel { id: rows }
    function wanted() {
        var q = query.trim().toLowerCase(), out = [];
        for (var k in items) {
            var it = items[k];
            if (q !== "" ? it.name.toLowerCase().indexOf(q) < 0 : show === "apps" && it.kind !== "app") continue;
            out.push(k);
        }
        var dir = sortDown ? -1 : 1;
        out.sort(function (a, b) {
            var x = items[a];
            var y = items[b];
            if (sortBy !== "name" && x[sortBy] !== y[sortBy]) return (x[sortBy] - y[sortBy]) * dir;
            var c = x.name.toLowerCase() < y.name.toLowerCase() ? -1 : x.name.toLowerCase() > y.name.toLowerCase() ? 1 : a < b ? -1 : 1;
            return sortBy === "name" ? c * dir : c;
        });
        return out;
    }
    function arrange(force) {
        var want = wanted(), i, j;
        if (listHover.hovered && !force) {          // only take out what's gone and add what's new
            var here = {};
            for (i = rows.count - 1; i >= 0; i--) { var k = rows.get(i).key; if (want.indexOf(k) < 0) rows.remove(i); else here[k] = true; }
            for (i = 0; i < want.length; i++) if (!here[want[i]]) rows.append({ key: want[i] });
            return;
        }
        for (i = 0; i < want.length; i++) {
            if (i < rows.count && rows.get(i).key === want[i]) continue;
            for (j = i + 1; j < rows.count; j++) if (rows.get(j).key === want[i]) break;
            if (j < rows.count) rows.move(j, i, 1); else rows.insert(i, { key: want[i] });
        }
        if (rows.count > want.length) rows.remove(want.length, rows.count - want.length);
    }
    onShowChanged: { list.positionViewAtBeginning(); arrange(true); }
    onQueryChanged: arrange(true)
    function sort(by) { if (sortBy === by) sortDown = !sortDown; else { sortBy = by; sortDown = by !== "name"; } arrange(true); }

    // ---- ending ----
    function canEnd(it) { return it !== undefined && it !== null && it.end.length > 0; }
    function ask(key) { var it = items[key]; if (canEnd(it) && !ending[key]) { picked = key; asking = { key: key, name: it.name }; keys.forceActiveFocus(); } }
    Component {
        id: endComp
        Process {
            id: ep
            property var done: null
            stdout: StdioCollector { onStreamFinished: { var r = null; try { r = JSON.parse(this.text); } catch (e) { r = null; } if (ep.done) ep.done(r); ep.destroy(); } }
        }
    }
    function run(args, done) { endComp.createObject(win, { command: [helper].concat(args), done: done }).running = true; }
    function endIt() {
        var a = asking, it = a ? items[a.key] : null;
        asking = null;
        if (!canEnd(it)) return;
        var e = Object.assign({}, ending);
        e[a.key] = true;
        ending = e;
        run(["end"].concat(it.end), function (r) {
            var e2 = Object.assign({}, win.ending);
            delete e2[a.key];
            win.ending = e2;
            if (r && r.ok) win.say(a.name + " is closed");
            else if (r && r.left && r.left.length > 0 && r.error === "") win.stuckList = win.stuckList.concat([{ name: a.name, key: a.key, left: r.left }]);
            else win.say(r && r.error ? r.error : "Couldn't end " + a.name);
        });
    }
    function forceIt() {
        var s = stuck;
        if (!s) return;
        unstick();
        var it = items[s.key];
        // everything that's still part of it, not just what was asked first
        run(["force"].concat(it && it.end.length ? it.end : s.left), r => win.say(r && r.ok ? s.name + " is closed" : r && r.error ? r.error : "Couldn't end " + s.name + ". Restarting the PC will."));
    }
    function say(t) { toast = t; toastTimer.restart(); }
    Timer { id: toastTimer; interval: 5000; onTriggered: win.toast = "" }

    // ---- words ----
    function gb(n) { return (n / 1073741824).toFixed(n >= 1.05e10 ? 0 : 1); }
    function size(n) { return n >= 1073741824 ? gb(n) + " GB" : Math.round(n / 1048576) + " MB"; }
    function speed(n) { return n >= 1e6 ? [(n / 1e6).toFixed(n >= 1e7 ? 0 : 1), "MB/s"] : [Math.round(n / 1000), "KB/s"]; }
    function warm(t) { return t >= 88 ? Theme.bad : t >= 78 ? Theme.warn : Theme.dim; }
    function upFor(s) { var d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60); return "On for " + (d ? d + " d " : "") + (d || h ? h + " h " : "") + m + " min"; }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            var enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
            if (win.asking) { if (event.key === Qt.Key_Escape) win.asking = null; else if (enter) win.endIt(); else return; }
            else if (win.stuck) { if (event.key === Qt.Key_Escape) win.unstick(); else if (enter) win.forceIt(); else return; }
            else if (event.key === Qt.Key_Delete && win.picked !== "") win.ask(win.picked);
            else if (event.key === Qt.Key_F && event.modifiers & Qt.ControlModifier) search.forceActiveFocus();
            else if (event.key === Qt.Key_Escape) { if (win.query !== "") search.text = ""; else win.picked = ""; }
            else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                var i = -1;
                for (var j = 0; j < rows.count; j++) if (rows.get(j).key === win.picked) i = j;
                i = Math.max(0, Math.min(rows.count - 1, i + (event.key === Qt.Key_Down ? 1 : -1)));
                if (rows.count > 0) { win.picked = rows.get(i).key; list.positionViewAtIndex(i, ListView.Contain); }
            } else return;
            event.accepted = true;
        }
    }
    SlantBox {        // the graphs' dark side
        visible: win.beside
        width: 374
        height: parent.height
        round: 0
        metal: false
        color: Theme.glassDeep
        color2: Theme.glassDeep2
    }

    readonly property bool beside: width >= 1000      // Alloy: the graphs down the left, the list beside them
    GridLayout {
        anchors.fill: parent
        anchors.margins: 20
        rowSpacing: 14
        columnSpacing: win.beside ? 44 : 24
        columns: win.beside ? 2 : 1

        GridLayout {
            Layout.rowSpan: win.beside ? 3 : 1
            Layout.fillWidth: !win.beside
            Layout.fillHeight: win.beside
            Layout.preferredWidth: win.beside ? 330 : -1
            Layout.maximumWidth: win.beside ? 330 : 100000
            Layout.preferredHeight: win.beside ? -1 : 150
            Layout.maximumHeight: win.beside ? 100000 : 150
            flow: win.beside ? GridLayout.TopToBottom : GridLayout.LeftToRight
            columns: win.beside ? 1 : 5
            rows: win.beside ? 5 : 1
            rowSpacing: 12
            columnSpacing: 12
            uniformCellWidths: true
            uniformCellHeights: true
            LoadTile { dark: win.beside;
                Layout.fillWidth: true
                Layout.fillHeight: true
                label: "Processor"
                value: win.now ? Math.round(win.now.cpu.load) : "–"
                unit: "%"
                detail: win.now ? win.now.cpu.name : ""
                corner: win.now && win.now.cpu.temp ? win.now.cpu.temp + "°" : ""
                cornerColor: win.now && win.now.cpu.temp ? win.warm(win.now.cpu.temp) : Theme.dim
                points: win.hist.cpu
                t0: 0; t1: 0.25
            }
            LoadTile { dark: win.beside;
                visible: win.now !== null && win.now.gpu !== null && win.now.gpu !== undefined
                Layout.fillWidth: true
                Layout.fillHeight: true
                label: "Graphics"
                value: visible ? Math.round(win.now.gpu.load || 0) : "–"
                unit: "%"
                detail: visible ? (win.now.gpu.total ? win.gb(win.now.gpu.used) + " of " + win.gb(win.now.gpu.total) + " GB · " : "") + win.now.gpu.name : ""
                corner: visible && win.now.gpu.temp ? win.now.gpu.temp + "°" : ""
                cornerColor: visible && win.now.gpu.temp ? win.warm(win.now.gpu.temp) : Theme.dim
                points: win.hist.gpu
                t0: 0.25; t1: 0.5
            }
            LoadTile { dark: win.beside;
                Layout.fillWidth: true
                Layout.fillHeight: true
                label: "Memory"
                value: win.now ? win.gb(win.now.mem.used) : "–"
                unit: win.now ? "of " + Math.round(win.now.mem.total / 1073741824) + " GB" : ""
                detail: win.now && win.now.mem.swapUsed > 5e8 ? win.gb(win.now.mem.swapUsed) + " GB squeezed or moved to the drive" : "In use"
                points: win.hist.mem
                t0: 0.5; t1: 0.7
            }
            LoadTile { dark: win.beside;
                Layout.fillWidth: true
                Layout.fillHeight: true
                label: "Internet"
                value: win.now ? win.speed(win.now.net.down)[0] : "–"
                unit: win.now ? win.speed(win.now.net.down)[1] : ""
                detail: win.now ? "Sending " + win.speed(win.now.net.up).join(" ") : ""
                points: win.hist.down.map(v => v / win.netTop)
                points2: win.hist.up.map(v => v / win.netTop)
                t0: 0.7; t1: 0.85
            }
            LoadTile { dark: win.beside;
                Layout.fillWidth: true
                Layout.fillHeight: true
                label: "Drives"
                value: win.now ? win.speed(win.now.disk.read)[0] : "–"
                unit: win.now ? win.speed(win.now.disk.read)[1] : ""
                detail: win.now ? "Writing " + win.speed(win.now.disk.write).join(" ") : ""
                points: win.hist.read.map(v => v / win.diskTop)
                points2: win.hist.write.map(v => v / win.diskTop)
                t0: 0.85; t1: 1
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: [{ id: "apps", label: "Apps" }, { id: "all", label: "Everything" }]
                delegate: Rectangle {
                    id: tab
                    required property var modelData
                    readonly property bool on: win.show === modelData.id && win.query === ""
                    implicitWidth: tabText.implicitWidth + 40
                    implicitHeight: 36
                    color: "transparent"
                    SlantBox { anchors.fill: parent; metal: false; color: tab.on ? Theme.litTop : tabMouse.containsMouse ? Theme.over(0.13) : Theme.over(0.065); color2: tab.on ? Theme.litBottom : color; edge: tab.on ? "transparent" : Theme.over(0.13) }
                    Text { id: tabText; anchors.centerIn: parent; text: tab.modelData.label; color: tab.on ? Theme.litInk : Theme.text; font.family: Theme.font; font.pixelSize: 15; font.weight: tab.on ? Font.DemiBold : Font.Normal }
                    MouseArea { id: tabMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { search.text = ""; win.show = tab.modelData.id; keys.forceActiveFocus(); } }
                }
            }
            Text { Layout.leftMargin: 8; text: win.now ? win.upFor(win.now.uptime) + " · " + win.now.count + " processes" : "Looking…"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 14 }
            Item { Layout.fillWidth: true }
            Rectangle {
                Layout.preferredWidth: 240
                implicitHeight: 36
                radius: Theme.cornerR(10)
                color: Theme.field
                border.width: 1
                border.color: search.activeFocus ? Theme.acc(0.6) : Theme.edge
                Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; facet: "search"; size: 15; tint: Theme.dim }
                TextInput {
                    id: search
                    x: 36
                    width: parent.width - 48
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 15
                    clip: true
                    selectByMouse: true
                    selectionColor: Theme.accent
                    onTextChanged: win.query = text
                    Keys.onEscapePressed: { text = ""; keys.forceActiveFocus(); }
                    onAccepted: keys.forceActiveFocus()
                    Text { visible: search.text === ""; text: "Find something running"; color: Theme.faint; font: search.font }
                }
            }
        }

        // the list
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.cornerR(14)
            color: Theme.card
            border.width: 1
            border.color: Theme.edge
            clip: true
            RowLayout {
                id: head
                x: 20
                width: parent.width - 40
                height: 38
                spacing: 12
                Repeater {
                    model: [{ id: "name", label: "Name", w: -1 }, { id: "cpu", label: "Processor", w: 110 }, { id: "mem", label: "Memory", w: 110 }]
                    delegate: Text {
                        required property var modelData
                        Layout.fillWidth: modelData.w < 0
                        Layout.preferredWidth: modelData.w < 0 ? -1 : modelData.w
                        horizontalAlignment: modelData.w < 0 ? Text.AlignLeft : Text.AlignRight
                        text: modelData.label + (win.sortBy === modelData.id ? (win.sortDown ? "  ↓" : "  ↑") : "")
                        color: win.sortBy === modelData.id ? Theme.text : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: win.sort(parent.modelData.id) }
                    }
                }
                Item { Layout.preferredWidth: 108 }
            }
            Rectangle { y: 38; width: parent.width; height: 1; color: Theme.edge }
            ListView {
                id: list
                anchors.fill: parent
                anchors.topMargin: 39
                clip: true
                model: rows
                boundsBehavior: Flickable.StopAtBounds
                HoverHandler { id: listHover; onHoveredChanged: if (!hovered) win.arrange(true) }
                move: Transition { NumberAnimation { properties: "y"; duration: Theme.motionNormal; easing.type: Easing.OutCubic } }
                displaced: Transition { NumberAnimation { properties: "y"; duration: Theme.motionNormal; easing.type: Easing.OutCubic } }
                delegate: Item {
                    id: row
                    required property string key
                    readonly property var it: win.items[key] || { name: "", icon: "", kind: "", n: 0, cpu: 0, mem: 0, end: [] }
                    readonly property bool sel: win.picked === key
                    width: ListView.view.width
                    height: 44
                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        anchors.topMargin: 1
                        anchors.bottomMargin: 1
                        radius: Theme.cornerR(9)
                        color: row.sel ? Theme.acc(0.2) : rowMouse.containsMouse || endBtn.containsMouse ? Theme.hover : "transparent"
                        border.width: row.sel ? 1 : 0
                        border.color: Theme.lit(0.4)
                    }
                    MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; onClicked: { win.picked = row.key; keys.forceActiveFocus(); } }
                    RowLayout {
                        x: 20
                        width: parent.width - 40
                        height: parent.height
                        spacing: 12
                        Item {
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            Icon { anchors.fill: parent; visible: row.it.kind === "app"; size: 24; names: [row.it.icon, "application-x-executable"] }
                            Icon { anchors.centerIn: parent; visible: row.it.kind !== "app"; size: 16; facet: row.it.kind === "vertex" ? "desktops" : row.it.kind === "system" ? "chip" : "activity"; tint: Theme.faint }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: row.it.name + (win.ending[row.key] ? "  ·  closing…" : "")
                            textFormat: Text.PlainText
                            color: row.it.kind === "app" ? Theme.text : Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 16
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.preferredWidth: 110
                            horizontalAlignment: Text.AlignRight
                            text: row.it.cpu >= 0.1 ? row.it.cpu.toFixed(row.it.cpu >= 10 ? 0 : 1) + "%" : "–"
                            color: row.it.cpu >= 25 ? Theme.warn : row.it.cpu >= 1 ? Theme.text : Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 15
                        }
                        Text { Layout.preferredWidth: 110; horizontalAlignment: Text.AlignRight; text: win.size(row.it.mem); color: row.it.mem >= 2e9 ? Theme.text : Theme.dim; font.family: Theme.font; font.pixelSize: 15 }
                        Item {
                            Layout.preferredWidth: 108
                            Layout.preferredHeight: 30
                            Rectangle {
                                visible: win.canEnd(row.it) && (row.sel || rowMouse.containsMouse || endBtn.containsMouse || Theme.touch) && !win.ending[row.key]
                                anchors.right: parent.right
                                width: 92
                                height: 30
                                radius: Theme.cornerR(8)
                                color: endBtn.containsMouse ? Qt.rgba(0.97, 0.44, 0.44, 0.22) : Theme.field
                                border.width: 1
                                border.color: endBtn.containsMouse ? Theme.bad : Theme.edge
                                Text { anchors.centerIn: parent; text: "End task"; color: endBtn.containsMouse ? Theme.bad : Theme.text; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold }
                                MouseArea { id: endBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.ask(row.key) }
                            }
                        }
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                visible: rows.count === 0
                text: win.now === null ? "Looking at what's running…" : win.query !== "" ? "Nothing running called “" + win.query + "”" : "No apps are open"
                textFormat: Text.PlainText
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 17
            }
        }
        Text {
            Layout.fillWidth: true
            text: win.toast !== "" ? win.toast : win.show === "all" && win.query === "" ? "Parts of Sunholm and the system can't be ended here." : "The list holds still while you point at it."
            textFormat: Text.PlainText
            color: win.toast !== "" ? Theme.accentLight : Theme.faint
            font.family: Theme.font
            font.pixelSize: 14
        }
    }

    // ── "End it?" and "It isn't closing" ──
    Rectangle {
        anchors.fill: parent
        visible: win.asking !== null || win.stuck !== null
        color: Qt.rgba(0.02, 0.03, 0.08, 0.55)
        MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: { if (win.asking) win.asking = null; else win.unstick(); } }
    }
    VCard {
        visible: win.asking !== null || win.stuck !== null
        anchors.centerIn: parent
        width: 440
        height: dlg.implicitHeight + 40
        strong: true
        radius: Theme.soft(16)
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            id: dlg
            x: 20
            y: 20
            width: parent.width - 40
            spacing: 14
            Text {
                Layout.fillWidth: true
                text: win.stuck ? win.stuck.name + " isn't closing" : win.asking ? "End " + win.asking.name + "?" : ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 18
                font.weight: Font.DemiBold
            }
            Text {
                Layout.fillWidth: true
                text: win.stuck ? "It was asked nicely and didn't answer. You can stop it now, or give it more time." : "Anything in it that isn't saved is lost."
                wrapMode: Text.Wrap
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 16
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }
                FButton { text: win.stuck ? "Wait" : "Cancel"; onClicked: { if (win.asking) win.asking = null; else win.unstick(); } }
                FButton { text: win.stuck ? "Stop it now" : "End task"; primary: true; onClicked: { if (win.stuck) win.forceIt(); else win.endIt(); } }
            }
        }
    }
}
