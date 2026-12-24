import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell
import Quickshell.Io

// BandBox (2.1.0): type chords into the grid, pick a style, and a six-piece band
// plays along. The band's parts are written and turned into sound by
// /usr/libexec/facet/bandbox.py (FluidSynth + the FluidR3 soundfont); this
// window plays the result and follows along bar by bar.
FloatingWindow {
    id: win

    property string startPath: ""
    property var info: null
    property var song: null
    property int rev: 0                   // bumps on every change, so bindings refresh
    property string path: ""
    property bool modified: false
    property string status: ""
    property bool quitting: false
    property var pending: null            // what to do once unsaved changes are saved or thrown away

    // drop-down lists
    property string menu: ""
    property var menuItems: []
    property var menuPick: null
    property real menuX: 0
    property real menuY: 0
    property real menuW: 260

    // playback
    property bool wantPlay: false         // Play is on (the sound may still be on its way)
    property bool rendering: false
    property var barMap: []               // [[seconds, chartBar, label], ...] of the sound playing now
    property bool mapIsLoop: false
    property int curBar: -1               // index into barMap
    property int startBar: -1             // chart bar to start from (▶ on a bar)
    property int serial: 0
    property real pendingPos: -1          // where to start the new sound, once it has loaded
    property bool newLoading: false       // the new sound has started loading (so a seek lands on it)
    property bool loopOn: false
    property int loopA: -1
    property int loopB: -1
    property var bad: ({})                // chart bar -> chord that couldn't be read
    property int barCount: 0
    property real master: 0.9

    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    readonly property var styleInfo: {
        win.rev;
        if (!info || !song) return null;
        for (var i = 0; i < info.styles.length; i++)
            if (info.styles[i].id === song.style) return info.styles[i];
        return info.styles[0];
    }
    readonly property int playIdx: curBar >= 0 && curBar < barMap.length ? barMap[curBar][1] : -1
    readonly property string playLabel: curBar >= 0 && curBar < barMap.length ? barMap[curBar][2] : ""
    readonly property string home: Quickshell.env("HOME") || "/"
    readonly property string fileName: path === "" ? "" : path.substring(path.lastIndexOf("/") + 1)
    readonly property bool selfTest: Quickshell.env("FACET_BANDBOX_TEST") === "1"

    title: (modified ? "• " : "") + (rev >= 0 && song ? song.title : "BandBox") + " — BandBox"
    implicitWidth: 1480
    implicitHeight: 940
    color: Theme.room

    onVisibleChanged: if (!visible) leave()
    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: if (!win.visible) win.leave()
    }

    Component.onCompleted: {
        call(["info"], "", function (r) {
            if (!r || !r.ok) { win.status = "BandBox couldn't start its music engine."; return; }
            win.info = r;
            if (!r.sound) win.status = r.soundMessage + " Restart the PC to finish installing it.";
            if (win.selfTest) { win.setSong(r.demos[0], ""); win.play(); }
            else win.call(["last"], "", function (l) {
                var had = l && l.ok && l.song;
                win.setSong(had ? l.song : r.demos[0], had ? l.path : "");
                win.modified = !!(had && l.modified);
                if (win.startPath !== "") win.openFile(win.startPath);
            });
        });
        keys.forceActiveFocus();
    }

    // ---- talking to the helper ----
    Component {
        id: callComp
        Process {
            id: proc
            property var done: null
            property string input: ""
            stdinEnabled: input !== ""
            onRunningChanged: {
                if (running && input !== "") { write(input); stdinEnabled = false; }
            }
            stdout: StdioCollector {
                onStreamFinished: {
                    var r = null;
                    try { r = JSON.parse(this.text); } catch (e) { r = null; }
                    if (proc.done) proc.done(r);
                    proc.destroy();
                }
            }
        }
    }
    function call(args, input, done) {
        var p = callComp.createObject(win, { command: ["/usr/libexec/facet/bandbox.py"].concat(args), input: input || "", done: done });
        p.running = true;
    }
    Component {
        id: pickComp
        Process {
            id: pick
            property var done: null
            stdout: StdioCollector {
                onStreamFinished: {
                    var f = this.text.trim();
                    if (f !== "" && pick.done) pick.done(f);
                    pick.destroy();
                }
            }
        }
    }
    function pickFile(args, done) {
        var p = pickComp.createObject(win, { command: ["/usr/libexec/facet/pick.py", "--title", "BandBox"].concat(args), done: done });
        p.running = true;
    }

    // ---- the song ----
    // unsaved changes: ask before another song takes their place
    function guard(next) {
        if (!modified) { next(); return; }
        pending = next;
    }
    function goOn() {
        var next = pending;
        pending = null;
        if (next) next();
    }
    // the song as it is, with where it came from, for next time
    function remembered() { return JSON.stringify(Object.assign({}, song, { session: { path: path, modified: modified } })); }
    function copy(o) { return JSON.parse(JSON.stringify(o)); }
    function setSong(s, p) {
        stop();
        song = copy(s);
        path = p || "";
        loopOn = false;
        loopA = loopB = -1;
        bad = ({});
        barCount = song.bars.length;
        rev++;
        modified = false;
    }
    // sound: whether the change alters what the band plays
    function changed(sound) {
        rev++;
        modified = true;
        rememberLater.restart();
        if (sound && wantPlay) rerenderLater.restart();
    }
    function setField(k, v) { song[k] = v; changed(true); }
    function setPart(p, k, v) { song.parts[p][k] = v; changed(true); }
    function setBar(i, t) {
        if (song.bars[i] === t) return;
        song.bars[i] = t;
        if (bad[i] !== undefined) { var b = Object.assign({}, bad); delete b[i]; bad = b; }
        changed(true);
    }
    function setBarCount(n) {
        n = Math.max(1, Math.min(256, n));
        while (song.bars.length < n) song.bars.push("");
        while (song.bars.length > n) song.bars.pop();
        if (loopB >= n) { loopB = n - 1; if (loopA >= n) loopA = n - 1; }
        barCount = n;
        changed(true);
    }
    function pickStyle(id) {
        var st = null;
        for (var i = 0; i < info.styles.length; i++) if (info.styles[i].id === id) st = info.styles[i];
        if (!st) return;
        song.style = id;
        song.tempo = st.tempo;
        for (var p in song.parts) {
            song.parts[p].inst = null;
            song.parts[p].on = st.on[p];
            song.parts[p].solo = false;
            song.parts[p]["default"] = p === "drums" ? st.kit : st.inst[p];
        }
        changed(true);
        status = st.name + " · " + st.tempo + " bpm";
    }
    function instName(p) {
        win.rev;
        if (!info || !song) return "";
        var o = song.parts[p];
        var prog = o.inst !== null && o.inst !== undefined ? o.inst : o["default"];
        var list = info.instruments[p];
        for (var i = 0; i < list.length; i++) if (list[i].prog === prog) return list[i].name;
        return list[0].name;
    }
    function anySolo() {
        win.rev;
        if (!song) return false;
        for (var p in song.parts) if (song.parts[p].solo) return true;
        return false;
    }
    function newSong() { if (song) guard(blankSong); }
    function blankSong() {
        var s = copy(song);
        s.title = "Untitled song";
        s.bars = ["C", "", "", "", "F", "", "C", "", "G7", "F", "C", "G7"];
        s.key = "C";
        s.transpose = 0;
        setSong(s, "");
        status = "New song: type chords into the bars.";
    }
    function newTake() {
        song.seed = Math.floor(Math.random() * 1000000) + 2;
        changed(true);
        status = "A fresh take of the same song";
        if (!wantPlay) play();
    }
    function transposeChart() {
        if (!song || song.transpose === 0) return;
        var n = song.transpose;
        call(["transpose", String(n)], JSON.stringify(song), function (r) {
            if (!r || !r.ok) { win.status = "Couldn't rewrite the chart."; return; }
            win.song.bars = r.song.bars;
            win.barCount = r.song.bars.length;
            win.song.key = r.song.key;
            win.song.transpose = 0;
            win.changed(false);
            win.status = "Chart rewritten in " + r.song.key;
        });
    }

    // ---- files ----
    function openFile(f) { guard(function () { win.loadFile(f); }); }
    function loadFile(f) {
        call(["load", f], "", function (r) {
            if (!r || !r.ok) { win.status = r && r.message ? r.message : "Couldn't open that song."; return; }
            win.setSong(r.song, f);
            win.status = "Opened " + win.fileName;
        });
    }
    function browseOpen() {
        pickFile(["--getopenfilename", path !== "" ? path : home + "/Music", "*.bbox|BandBox songs (*.bbox)"],
                 function (f) { win.openFile(f); });
    }
    function safeName() { return (song.title || "Untitled song").replace(/[\/\\:*?\x22<>|]/g, "").trim() || "Untitled song"; }
    function saveTo(f, then) {
        // the save window only asked about the name you typed, not the one with .bbox added
        var args = /\.bbox$/i.test(f) ? ["save", f] : ["save", f + ".bbox", "new"];
        var sent = JSON.stringify(song);
        call(args, sent, function (r) {
            if (!r || !r.ok) { win.status = r && r.message ? r.message : "Couldn't save."; return; }
            win.path = r.path;
            win.modified = JSON.stringify(win.song) !== sent;
            win.status = "Saved · " + Qt.formatTime(new Date(), Theme.timeFormat);
            rememberLater.restart();
            if (then) then();
        });
    }
    function save(then) { if (!song) return; if (path === "") saveAs(then); else saveTo(path, then); }
    function saveAs(then) {
        if (!song) return;
        pickFile(["--getsavefilename", path !== "" ? path : home + "/Music/" + safeName() + ".bbox", "*.bbox|BandBox song (*.bbox)"],
                 function (f) { win.saveTo(f, then); });
    }
    function exportAs(kind) {
        var ext = kind === "midi" ? ".mid" : ".wav";
        pickFile(["--getsavefilename", home + "/Music/" + safeName() + ext,
                  kind === "midi" ? "*.mid|MIDI file (*.mid)" : "*.wav|WAV audio (*.wav)"], function (f) {
            var args = [kind === "midi" ? "export-midi" : "export-wav", f];
            if (f.slice(-ext.length).toLowerCase() !== ext) args = [args[0], f + ext, "new"];
            win.status = kind === "midi" ? "Saving the MIDI file…" : "Recording the band to a WAV file…";
            win.call(args, JSON.stringify(win.song), function (r) {
                win.status = r && r.ok ? "Saved " + r.path.substring(r.path.lastIndexOf("/") + 1) : (r && r.message ? r.message : "Couldn't save that file.");
            });
        });
    }
    function leave() {
        if (quitting) return;
        quitting = true;
        player.stop();
        if (song) call(["remember"], remembered(), function () { Qt.quit(); });
        else Qt.quit();
    }
    Timer {
        id: rememberLater
        interval: 2500
        onTriggered: if (win.song) win.call(["remember"], win.remembered(), null)
    }

    // ---- playback ----
    function play() {
        if (!song || !info) return;
        if (!info.sound) { status = info.soundMessage; return; }
        wantPlay = true;
        render(false);
    }
    function playFrom(i) {
        startBar = i;
        loopOn = false;
        if (wantPlay) render(false);
        else play();
    }
    function stop() {
        wantPlay = false;
        serial++;
        rendering = false;
        player.stop();
        curBar = -1;
        startBar = -1;
        if (status.indexOf("getting ready") >= 0) status = "";
    }
    function toggle() { if (wantPlay) stop(); else play(); }
    function barSeconds() {
        if (barMap.length > 1) return barMap[1][0] - barMap[0][0];
        return styleInfo ? styleInfo.meter * 60 / song.tempo : 2;
    }
    function render(resume) {
        var s = copy(song);
        if (loopOn) {
            var a = loopA >= 0 ? loopA : 0, b = loopB >= 0 ? loopB : song.bars.length - 1;
            s.loop = [Math.min(a, b), Math.max(a, b)];
        }
        var my = ++serial;
        // where we are now, to carry on from the same spot in the new sound
        var oldBar = curBar, oldFrac = 0, oldIdx = playIdx;
        if (resume && oldBar >= 0 && barMap.length > 0) {
            var bs = barSeconds();
            oldFrac = Math.max(0, Math.min(0.999, (player.position / 1000 - barMap[oldBar][0]) / bs));
        }
        rendering = true;
        if (!playing) status = "The band is getting ready…";
        call(["render"], JSON.stringify(s), function (r) {
            if (my !== win.serial) return;
            win.rendering = false;
            if (!r || !r.ok) { win.status = r && r.message ? r.message : "Couldn't make the sound."; win.wantPlay = false; return; }
            var nb = {};
            for (var i = 0; i < r.bad.length; i++) nb[r.bad[i].bar] = r.bad[i].chord;
            win.bad = nb;
            if (r.bad.length > 0) win.status = "Bar " + (r.bad[0].bar + 1) + ": \"" + r.bad[0].chord + "\" isn't a chord BandBox knows; it keeps the chord before it.";
            else if (win.status.indexOf("getting ready") >= 0 || win.status.indexOf("isn't a chord") >= 0) win.status = "";
            if (!win.wantPlay) return;
            var pos = 0;
            if (resume && oldBar >= 0) {
                if (r.loop) {
                    for (var k = 0; k < r.bars.length; k++) if (r.bars[k][1] === oldIdx) { pos = r.bars[k][0]; break; }
                } else if (!win.mapIsLoop && oldBar < r.bars.length) {
                    pos = r.bars[oldBar][0];
                } else {
                    for (var j = 0; j < r.bars.length; j++) if (r.bars[j][1] === oldIdx) { pos = r.bars[j][0]; break; }
                }
                var bs2 = r.bars.length > 1 ? r.bars[1][0] - r.bars[0][0] : 2;
                pos += oldFrac * bs2;
            } else if (win.startBar >= 0 && !r.loop) {
                for (var m = 0; m < r.bars.length; m++) if (r.bars[m][1] === win.startBar) { pos = r.bars[m][0]; break; }
                win.startBar = -1;
            }
            win.barMap = r.bars;
            win.mapIsLoop = r.loop;
            win.pendingPos = pos * 1000;
            player.loops = r.loop ? MediaPlayer.Infinite : 1;
            var url = "file://" + r.wav;
            if (String(player.source) === url) {
                player.setPosition(win.pendingPos);
                win.pendingPos = -1;
                player.play();
            } else {
                win.newLoading = false;
                player.source = url;
                player.play();
            }
        });
    }
    Timer {
        id: rerenderLater
        interval: 450
        onTriggered: if (win.wantPlay) win.render(true)
    }

    MediaPlayer {
        id: player
        audioOutput: AudioOutput { volume: win.master }
        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.LoadingMedia) win.newLoading = true;
            if ((mediaStatus === MediaPlayer.LoadedMedia || mediaStatus === MediaPlayer.BufferedMedia) && win.pendingPos >= 0 && win.newLoading) {
                if (win.pendingPos > 0) setPosition(win.pendingPos);
                win.pendingPos = -1;
            }
            if (mediaStatus === MediaPlayer.EndOfMedia && !win.mapIsLoop) {
                win.wantPlay = false;
                win.curBar = -1;
            }
        }
        onErrorOccurred: (err, msg) => { win.status = "Couldn't play the sound: " + msg; win.wantPlay = false; }
    }
    // follow the band bar by bar
    Timer {
        interval: 40
        repeat: true
        running: win.playing
        onTriggered: {
            if (win.pendingPos > 0 && win.newLoading && player.seekable) { player.setPosition(win.pendingPos); win.pendingPos = -1; }
            var t = player.position / 1000 + 0.03;
            var m = win.barMap, i = 0;
            while (i + 1 < m.length && m[i + 1][0] <= t) i++;
            if (i !== win.curBar) {
                win.curBar = i;
                if (win.playIdx >= 0) grid.showBar(win.playIdx);
            }
        }
    }

    // Smoke test (CI): the first example song plays; report how far the band got.
    Timer {
        interval: 14000
        running: win.selfTest && win.info !== null
        onTriggered: console.info("FACET-BANDBOX loaded=" + (win.song !== null) + " sound=" + win.info.sound + " playing=" + win.playing
                                  + " bar=" + win.curBar + " bars=" + win.barMap.length + " styles=" + win.info.styles.length
                                  + " demos=" + win.info.demos.length + " error=" + (player.error !== MediaPlayer.NoError ? 1 : 0) + " ")
    }

    // ---- loop ----
    function clickBarNumber(i, shift) {
        if (!loopOn) { loopOn = true; loopA = i; loopB = i; }
        else if (shift || (loopA === loopB && i !== loopA)) { var a = Math.min(loopA, i), b = Math.max(loopB, i); loopA = a; loopB = b; }
        else if (loopA === i && loopB === i) { loopOn = false; loopA = loopB = -1; }
        else { loopA = i; loopB = i; }
        status = loopOn ? (loopA === loopB ? "Looping bar " + (loopA + 1) + " · click another bar number to loop a range"
                                           : "Looping bars " + (loopA + 1) + "–" + (loopB + 1)) : "Loop off";
        if (wantPlay) rerenderLater.restart();
    }
    function inLoop(i) {
        if (!loopOn) return false;
        var a = loopA >= 0 ? loopA : 0, b = loopB >= 0 ? loopB : (song ? song.bars.length - 1 : 0);
        return i >= Math.min(a, b) && i <= Math.max(a, b);
    }

    // ---- drop-down lists ----
    function openMenu(name, from, items, pickFn, width) {
        if (menu === name) { menu = ""; return; }
        var p = from.mapToItem(root, 0, from.height + 6);
        menuW = width || Math.max(from.width, 220);
        menuX = Math.max(10, Math.min(p.x, root.width - menuW - 10));
        menuY = p.y;
        menuItems = items;
        menuPick = pickFn;
        menu = name;
    }
    function styleItems() {
        var out = [], g = "";
        for (var i = 0; i < info.styles.length; i++) {
            var s = info.styles[i];
            if (s.group !== g) { g = s.group; out.push({ header: true, label: g }); }
            out.push({ label: s.name, value: s.id, note: (s.meter === 3 ? "3/4 · " : "") + s.tempo + " bpm", on: s.id === song.style });
        }
        return out;
    }
    function keyItems() {
        var out = [{ header: true, label: "Major" }];
        for (var i = 0; i < info.keys.length; i++) {
            if (i === 12) out.push({ header: true, label: "Minor" });
            out.push({ label: info.keys[i], value: info.keys[i], on: info.keys[i] === song.key });
        }
        return out;
    }
    function demoItems() {
        var out = [];
        for (var i = 0; i < info.demos.length; i++) {
            var d = info.demos[i], name = "";
            for (var j = 0; j < info.styles.length; j++) if (info.styles[j].id === d.style) name = info.styles[j].name;
            out.push({ label: d.title, value: i, note: name });
        }
        return out;
    }
    function instItems(p) {
        var out = [], list = info.instruments[p], cur = instName(p);
        for (var i = 0; i < list.length; i++) out.push({ label: list[i].name, value: list[i].prog, on: list[i].name === cur });
        return out;
    }

    // ---- keys ----
    Shortcut { sequence: "Ctrl+N"; onActivated: win.newSong() }
    Shortcut { sequence: "Ctrl+O"; onActivated: win.browseOpen() }
    Shortcut { sequence: "Ctrl+S"; onActivated: win.save() }
    Shortcut { sequence: "Ctrl+Shift+S"; onActivated: win.saveAs() }
    Shortcut { sequence: "Ctrl+Space"; onActivated: win.toggle() }
    Shortcut { sequence: "F5"; onActivated: win.toggle() }
    Shortcut { sequence: "Ctrl+L"; onActivated: { win.loopOn = !win.loopOn; if (win.wantPlay) win.render(true); } }
    Shortcut { sequence: "Escape"; onActivated: { if (win.menu !== "") win.menu = ""; else if (win.pending) win.pending = null; else keys.forceActiveFocus(); } }

    // ═══════════════════════════════ layout ═══════════════════════════════
    Item {
        id: root
        anchors.fill: parent

        // Space plays and stops whenever you're not typing in a bar
        Item {
            id: keys
            focus: true
            Keys.onSpacePressed: win.toggle()
        }
        MouseArea {
            anchors.fill: parent
            onPressed: mouse => { keys.forceActiveFocus(); mouse.accepted = false; }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 10
            visible: win.song !== null && win.info !== null

            // ── top: title, songs and files ──
            Glass {
                Layout.fillWidth: true
                implicitHeight: 60
                strong: true
                radius: 16

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 12
                    spacing: 10

                    Image {
                        source: "file:///usr/share/icons/hicolor/scalable/apps/facet-bandbox.svg"
                        sourceSize: Qt.size(64, 64)
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                    }
                    Text {
                        text: "BandBox"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 18
                        font.weight: Font.Bold
                    }
                    Rectangle { width: 1; height: 26; color: Theme.edge }
                    TextInput {
                        id: titleInput
                        Layout.fillWidth: true
                        text: { win.rev; return win.song ? win.song.title : ""; }
                        color: Theme.text
                        selectionColor: Theme.accent
                        font.family: Theme.font
                        font.pixelSize: 17
                        font.weight: Font.Medium
                        clip: true
                        maximumLength: 80
                        onTextEdited: { win.song.title = text; win.changed(false); }
                        Keys.onReturnPressed: keys.forceActiveFocus()
                    }
                    FButton { id: songsBtn; text: "Songs ▾"; onClicked: win.openMenu("songs", songsBtn, win.demoItems(), function (v) { win.guard(function () { win.setSong(win.info.demos[v], ""); win.status = "Loaded " + win.info.demos[v].title + ". Press Play."; }); }, 300) }
                    FButton { text: "New"; onClicked: win.newSong() }
                    FButton { text: "Open"; onClicked: win.browseOpen() }
                    FButton { text: "Save"; onClicked: win.save() }
                    FButton {
                        id: exportBtn
                        text: "Export ▾"
                        onClicked: win.openMenu("export", exportBtn, [{ label: "MIDI file (.mid)", value: "midi", note: "for other music apps" },
                                                                      { label: "WAV audio (.wav)", value: "wav", note: "to listen anywhere" }],
                                                function (v) { win.exportAs(v); }, 280)
                    }
                }
            }

            // ── transport and song settings ──
            Glass {
                Layout.fillWidth: true
                implicitHeight: 112
                radius: 16

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        // Play / Stop
                        Rectangle {
                            implicitWidth: 112
                            implicitHeight: 40
                            radius: Theme.cornerR(12, 4)
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: win.wantPlay ? "#ef5a5a" : Theme.accent }
                                GradientStop { position: 1; color: win.wantPlay ? "#d9466e" : Theme.accent2 }
                            }
                            Row {
                                anchors.centerIn: parent
                                spacing: 8
                                Rectangle {
                                    visible: win.wantPlay
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 12; height: 12; radius: 2; color: "white"
                                }
                                Text {
                                    visible: !win.wantPlay
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "▶"; color: "white"; font.pixelSize: 15
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: win.wantPlay ? "Stop" : "Play"
                                    color: "white"
                                    font.family: Theme.font
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.toggle() }
                        }
                        FButton { text: "New take"; onClicked: win.newTake() }

                        // where the band is
                        Rectangle {
                            implicitWidth: 190
                            implicitHeight: 40
                            radius: Theme.cornerR(12, 4)
                            color: Theme.field
                            border.width: 1
                            border.color: Theme.edge
                            Column {
                                anchors.centerIn: parent
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: win.rendering && !win.playing ? "Getting ready…" : (win.playing ? win.playLabel : "Stopped")
                                    color: win.playing ? Theme.text : Theme.dim
                                    font.family: Theme.font
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: win.playing && win.playIdx >= 0 ? "Bar " + (win.playIdx + 1) : (win.playing ? " " : "Space to play")
                                    color: Theme.faint
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                }
                            }
                        }

                        Toggle {
                            text: win.loopOn ? (win.loopA >= 0 && win.loopA !== win.loopB ? "Loop " + (win.loopA + 1) + "–" + (win.loopB + 1) : (win.loopA >= 0 ? "Loop bar " + (win.loopA + 1) : "Loop all")) : "Loop"
                            checked: win.loopOn
                            tip: "Click bar numbers to pick which bars to loop"
                            onToggled: c => { win.loopOn = c; if (!c) { win.loopA = win.loopB = -1; } if (win.wantPlay) win.render(true); }
                        }
                        Toggle { text: "Count-in"; checked: { win.rev; return win.song ? win.song.countIn : false; } onToggled: c => win.setField("countIn", c) }
                        Toggle { text: "Click"; tip: "A woodblock on every beat"; checked: { win.rev; return win.song ? win.song.click : false; } onToggled: c => win.setField("click", c) }
                        Toggle { text: "Intro"; checked: { win.rev; return win.song ? win.song.intro : false; } onToggled: c => win.setField("intro", c) }
                        Toggle { text: "Ending"; checked: { win.rev; return win.song ? win.song.ending : false; } onToggled: c => win.setField("ending", c) }

                        Item { Layout.fillWidth: true }

                        Text { text: "Volume"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 12 }
                        FSlider {
                            Layout.preferredWidth: 130
                            value: win.master
                            onMoved: v => win.master = v
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Pick {
                            id: stylePick
                            Layout.preferredWidth: 230
                            caption: "Style"
                            label: win.styleInfo ? win.styleInfo.name : ""
                            active: win.menu === "style"
                            onClicked: win.openMenu("style", stylePick, win.styleItems(), function (v) { win.pickStyle(v); }, 300)
                        }
                        Pick {
                            id: keyPick
                            Layout.preferredWidth: 110
                            caption: "Key"
                            label: { win.rev; return win.song ? win.song.key : ""; }
                            active: win.menu === "key"
                            onClicked: win.openMenu("key", keyPick, win.keyItems(), function (v) { win.setField("key", v); }, 200)
                        }

                        // tempo
                        Text { text: "Tempo"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 12; Layout.leftMargin: 6 }
                        FButton { text: "−"; implicitWidth: 34; onClicked: win.setField("tempo", Math.max(30, win.song.tempo - 4)) }
                        FSlider {
                            Layout.preferredWidth: 170
                            value: { win.rev; return win.song ? (win.song.tempo - 30) / 290 : 0; }
                            onMoved: v => win.setField("tempo", Math.round(30 + v * 290))
                        }
                        FButton { text: "+"; implicitWidth: 34; onClicked: win.setField("tempo", Math.min(320, win.song.tempo + 4)) }
                        Text {
                            text: { win.rev; return win.song ? win.song.tempo + " bpm" : ""; }
                            color: Theme.text
                            font.family: Theme.mono
                            font.pixelSize: 13
                            Layout.preferredWidth: 70
                        }

                        // choruses
                        Text { text: "Choruses"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 12 }
                        FButton { text: "−"; implicitWidth: 34; onClicked: win.setField("choruses", Math.max(1, win.song.choruses - 1)) }
                        Text {
                            text: { win.rev; return win.song ? win.song.choruses : ""; }
                            color: Theme.text; font.family: Theme.mono; font.pixelSize: 13
                            horizontalAlignment: Text.AlignHCenter
                            Layout.preferredWidth: 22
                        }
                        FButton { text: "+"; implicitWidth: 34; onClicked: win.setField("choruses", Math.min(12, win.song.choruses + 1)) }

                        Item { Layout.fillWidth: true }

                        // transpose
                        Text { text: "Transpose"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 12 }
                        FButton { text: "−"; implicitWidth: 34; onClicked: win.setField("transpose", Math.max(-11, win.song.transpose - 1)) }
                        Text {
                            text: { win.rev; return win.song ? (win.song.transpose > 0 ? "+" : "") + win.song.transpose : ""; }
                            color: win.song && win.song.transpose !== 0 ? Theme.warn : Theme.text
                            font.family: Theme.mono; font.pixelSize: 13
                            horizontalAlignment: Text.AlignHCenter
                            Layout.preferredWidth: 28
                        }
                        FButton { text: "+"; implicitWidth: 34; onClicked: win.setField("transpose", Math.min(11, win.song.transpose + 1)) }
                        FButton {
                            text: "Rewrite chart"
                            enabled2: { win.rev; return win.song ? win.song.transpose !== 0 : false; }
                            onClicked: win.transposeChart()
                        }
                    }
                }
            }

            // ── chart and band ──
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                Glass {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 16

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                text: "Chords"
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "Type chords like C, Am7, F#m7b5, Bb13 or G/B. Two chords in a bar get two beats each, / holds a chord, an empty bar repeats the last one."
                                color: Theme.faint
                                font.family: Theme.font
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                            Text {
                                text: { win.rev; return win.song ? win.song.bars.length + " bars" : ""; }
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 12
                            }
                            FButton { text: "− 4 bars"; enabled2: { win.rev; return win.song ? win.song.bars.length > 4 : false; } onClicked: win.setBarCount(win.song.bars.length - 4) }
                            FButton { text: "+ 4 bars"; onClicked: win.setBarCount(win.song.bars.length + 4) }
                        }

                        Flickable {
                            id: grid
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            contentHeight: cells.implicitHeight + 4
                            boundsBehavior: Flickable.StopAtBounds
                            readonly property int cols: 4
                            readonly property real cellW: (width - (cols - 1) * 8) / cols
                            readonly property real cellH: 74

                            function showBar(i) {
                                var row = Math.floor(i / cols);
                                var top = row * (cellH + 8), bottom = top + cellH;
                                if (top < contentY) contentY = Math.max(0, top - 8);
                                else if (bottom > contentY + height) contentY = Math.min(contentHeight - height, bottom - height + 8);
                            }
                            function focusCell(i) {
                                if (!win.song) return;
                                i = Math.max(0, Math.min(win.song.bars.length - 1, i));
                                var c = cellRepeater.itemAt(i);
                                if (c) { c.focusInput(); showBar(i); }
                            }

                            Grid {
                                id: cells
                                width: grid.width
                                columns: grid.cols
                                spacing: 8
                                Repeater {
                                    id: cellRepeater
                                    model: win.barCount
                                    BarCell {
                                        width: grid.cellW
                                        height: grid.cellH
                                        bar: index
                                        chords: { win.rev; return win.song && index < win.song.bars.length ? win.song.bars[index] : ""; }
                                        current: win.playing && win.playIdx === index
                                        looped: { win.rev; return win.inLoop(index); }
                                        problem: win.bad[index] !== undefined ? win.bad[index] : ""
                                        onEdited: t => win.setBar(index, t)
                                        onNumberClicked: shift => win.clickBarNumber(index, shift)
                                        onPlayFrom: win.playFrom(index)
                                        onGoNext: grid.focusCell(index + 1)
                                        onGoPrev: grid.focusCell(index - 1)
                                        onGoUp: grid.focusCell(index - grid.cols)
                                        onGoDown: grid.focusCell(index + grid.cols)
                                    }
                                }
                            }
                        }
                    }
                }

                // the band
                Glass {
                    Layout.preferredWidth: 400
                    Layout.fillHeight: true
                    radius: 16

                    Flickable {
                        anchors.fill: parent
                        anchors.margins: 14
                        clip: true
                        contentHeight: band.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds

                        ColumnLayout {
                            id: band
                            width: parent.width
                            spacing: 8

                            Text {
                                text: "The band"
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                            }
                            Repeater {
                                model: win.info ? win.info.parts : []
                                Strip {
                                    Layout.fillWidth: true
                                    name: modelData.name
                                    active: { win.rev; return win.song ? win.song.parts[modelData.id].on : false; }
                                    solo: { win.rev; return win.song ? win.song.parts[modelData.id].solo : false; }
                                    vol: { win.rev; return win.song ? win.song.parts[modelData.id].vol : 0; }
                                    instrument: win.instName(modelData.id)
                                    dimmed: win.anySolo() && !solo
                                    onToggled: c => win.setPart(modelData.id, "on", c)
                                    onSoloToggled: c => win.setPart(modelData.id, "solo", c)
                                    onVolMoved: v => win.setPart(modelData.id, "vol", Math.round(v * 100) / 100)
                                    onPickInstrument: from => win.openMenu("inst-" + modelData.id, from, win.instItems(modelData.id), function (v) { win.setPart(modelData.id, "inst", v); }, 240)
                                }
                            }

                            // soloist settings
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: soloCol.implicitHeight + 20
                                radius: Theme.cornerR(12, 4)
                                color: Theme.field
                                border.width: 1
                                border.color: Theme.edge
                                ColumnLayout {
                                    id: soloCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 10
                                    spacing: 8
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Text { text: "Soloist plays"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 12 }
                                        Pick {
                                            id: modePick
                                            Layout.fillWidth: true
                                            implicitHeight: 28
                                            label: {
                                                win.rev;
                                                var m = win.song ? win.song.soloist.mode : "";
                                                return m === "melody" ? "Melody only" : (m === "solo" ? "Solos only" : "Melody, solos, melody");
                                            }
                                            onClicked: win.openMenu("mode", modePick, [
                                                { label: "Melody, solos, melody", value: "head-solo", note: "like a real band" },
                                                { label: "Melody only", value: "melody" },
                                                { label: "Solos only", value: "solo" }], function (v) { win.song.soloist.mode = v; win.changed(true); }, 280)
                                        }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Text { text: "Calm"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 11 }
                                        FSlider {
                                            Layout.fillWidth: true
                                            value: { win.rev; return win.song ? win.song.soloist.intensity : 0.5; }
                                            onMoved: v => { win.song.soloist.intensity = Math.round(v * 100) / 100; win.changed(true); }
                                        }
                                        Text { text: "Fiery"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 11 }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── status line ──
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                spacing: 12
                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: win.status !== "" ? win.status : (win.fileName !== "" ? win.fileName : "Not saved yet")
                    color: win.status.indexOf("isn't") >= 0 || win.status.indexOf("Couldn't") >= 0 ? Theme.warn : Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
                Text {
                    text: "Space or F5: play / stop · Ctrl+L: loop · Ctrl+S: save"
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 11
                }
            }
        }

        // starting up / no engine
        Text {
            anchors.centerIn: parent
            visible: win.song === null || win.info === null
            textFormat: Text.PlainText
            text: win.status !== "" ? win.status : "Getting the band together…"
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 15
        }

        // ── unsaved changes, and another song is about to take their place ──
        MouseArea {
            anchors.fill: parent
            visible: win.pending !== null
            hoverEnabled: true
            z: 15
        }
        Glass {
            visible: win.pending !== null
            revealed: visible
            strong: true
            anchors.centerIn: parent
            width: 460
            height: askCol.implicitHeight + 40
            z: 16
            ColumnLayout {
                id: askCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 22
                spacing: 10
                Text { text: "Save your changes first?"; color: Theme.text; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.DemiBold }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    text: "\"" + (win.song ? win.song.title : "") + "\" has changes that aren't saved yet."
                    color: Theme.dim; font.family: Theme.font; font.pixelSize: 13
                }
                RowLayout {
                    spacing: 8
                    FButton { text: "Save"; primary: true; onClicked: win.save(win.goOn) }
                    FButton { text: "Don't save"; onClicked: win.goOn() }
                    FButton { text: "Cancel"; onClicked: win.pending = null }
                }
            }
        }

        // ── the open drop-down list ──
        MouseArea {
            anchors.fill: parent
            visible: win.menu !== ""
            onClicked: win.menu = ""
            z: 20
        }
        Glass {
            id: menuBox
            visible: win.menu !== ""
            revealed: visible
            revealOrigin: Item.Top
            strong: true
            radius: 14
            x: win.menuX
            y: Math.min(win.menuY, root.height - height - 10)
            width: win.menuW
            height: Math.min(menuList.contentHeight + 16, root.height - 40, 560)
            z: 21

            ListView {
                id: menuList
                anchors.fill: parent
                anchors.margins: 8
                clip: true
                model: win.menuItems
                boundsBehavior: Flickable.StopAtBounds
                delegate: Rectangle {
                    width: menuList.width
                    height: modelData.header ? 28 : 34
                    radius: Theme.cornerR(8, 2)
                    color: modelData.header ? "transparent" : (mm.containsMouse ? Theme.hover : (modelData.on ? Theme.acc(0.18) : "transparent"))
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: modelData.header ? 6 : 12
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: modelData.header ? 3 : 0
                        text: modelData.label
                        color: modelData.header ? Theme.faint : Theme.text
                        font.family: Theme.font
                        font.pixelSize: modelData.header ? 11 : 13
                        font.weight: modelData.header ? Font.DemiBold : (modelData.on ? Font.DemiBold : Font.Normal)
                        font.capitalization: modelData.header ? Font.AllUppercase : Font.MixedCase
                    }
                    Text {
                        visible: !modelData.header && modelData.note !== undefined
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.note !== undefined ? modelData.note : ""
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 11
                    }
                    MouseArea {
                        id: mm
                        anchors.fill: parent
                        enabled: !modelData.header
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var f = win.menuPick;
                            var v = modelData.value;
                            win.menu = "";
                            if (f) f(v);
                        }
                    }
                }
            }
        }
    }
}
