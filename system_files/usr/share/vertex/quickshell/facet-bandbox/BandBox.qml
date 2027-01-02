import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

// BandBox (2.2.0): type chords into the grid, pick a style, and a six-piece band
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

    // 2.2: what's sounding, for the piano and the guitar neck
    property string liveView: "keys"
    property var chordList: []            // [[seconds, name, [pitch classes], root, bass], ...]
    property var soloList: []             // [[from, to, pitch], ...]
    property int chordIdx: -1
    property var soloNow: []
    property int beat: -1
    // practising: a loop that starts slower and speeds up (per cent; 0 = off)
    property int trainer: 0
    property bool mapIsTrain: false
    property var taps: []
    // undo and copied bars
    property var undoList: []
    property var redoList: []
    property string lastJson: ""
    property string lastTag: ""
    property real lastAt: 0
    property var clip: []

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
    implicitHeight: 1080
    color: Theme.glassRoom
    BackgroundEffect.blurRegion: Theme.glass ? windowGlass : null      // 2.3
    Region { id: windowGlass; item: win.contentItem }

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
                if (had && l.view) win.liveView = l.view;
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
    function remembered() { return JSON.stringify(Object.assign({}, song, { session: { path: path, modified: modified, view: liveView } })); }
    function copy(o) { return JSON.parse(JSON.stringify(o)); }
    function setSong(s, p) {
        stop();
        song = copy(s);
        path = p || "";
        loopOn = false;
        loopA = loopB = -1;
        bad = ({});
        barCount = song.bars.length;
        undoList = [];
        redoList = [];
        lastJson = JSON.stringify(song);
        lastTag = "";
        rev++;
        modified = false;
    }
    // sound: whether the change alters what the band plays. tag: quick changes of the same thing undo as one
    function changed(sound, tag) {
        var now = JSON.stringify(song), at = Date.now();
        if (now !== lastJson) {
            if (!tag || tag !== lastTag || at - lastAt > 1500) undoList = undoList.concat([lastJson]).slice(-100);
            redoList = [];
            lastJson = now;
            lastTag = tag || "";
            lastAt = at;
        }
        rev++;
        modified = true;
        rememberLater.restart();
        if (sound && wantPlay) rerenderLater.restart();
    }
    function goBack(json) {
        song = JSON.parse(json);
        lastJson = json;
        lastTag = "";
        bad = ({});
        barCount = song.bars.length;
        fitLoop();
        rev++;
        modified = true;
        rememberLater.restart();
        if (wantPlay) rerenderLater.restart();
    }
    function undo() {
        if (!song || undoList.length === 0) return;
        var to = undoList[undoList.length - 1];
        undoList = undoList.slice(0, -1);
        redoList = redoList.concat([lastJson]);
        goBack(to);
        status = "Undone";
    }
    function redo() {
        if (!song || redoList.length === 0) return;
        var to = redoList[redoList.length - 1];
        redoList = redoList.slice(0, -1);
        undoList = undoList.concat([lastJson]);
        goBack(to);
        status = "Redone";
    }
    function fitLoop() {
        var n = song.bars.length;
        if (loopB >= n) loopB = n - 1;
        if (loopA >= n) loopA = n - 1;
    }
    function setField(k, v) { song[k] = v; changed(true, k); }
    function setPart(p, k, v) { song.parts[p][k] = v; changed(true, p + k); }
    function setBar(i, t) {
        if (song.bars[i] === t) return;
        song.bars[i] = t;
        if (bad[i] !== undefined) { var b = Object.assign({}, bad); delete b[i]; bad = b; }
        changed(true, "bar" + i);
    }

    // ---- parts, and moving bars around ----
    function letterAt(i) {
        var cur = "A";
        for (var k in song.marks) if (Number(k) <= i) cur = song.marks[k];      // the keys are numbers, so they come in order
        return cur;
    }
    function hasParts() { win.rev; return !!song && Object.keys(song.marks).length > 0; }
    function startPart(i, letter) {
        var m = Object.assign({}, song.marks);
        delete m[i];
        song.marks = m;
        if (letterAt(i) !== letter || i === 0) m[i] = letter;
        // a mark that no longer changes anything goes
        var cur = "";
        for (var k in m) { if (m[k] === cur) delete m[k]; else cur = m[k]; }
        if (Object.keys(m).length === 1 && m[0] === "A") m = {};
        song.marks = m;
        changed(true);
        status = "The " + letter + " part starts at bar " + (i + 1) + (letter === "B" ? ": fuller and busier" : ": calmer");
    }
    function noParts() { song.marks = {}; changed(true); status = "One part all the way through"; }
    function insertBar(i) {
        if (song.bars.length >= 256) return;
        song.bars.splice(i, 0, "");
        var m = {};
        for (var k in song.marks) m[Number(k) >= i && Number(k) > 0 ? Number(k) + 1 : k] = song.marks[k];
        song.marks = m;
        afterBars("Added an empty bar");
    }
    function deleteBars(a, b) {
        var n = b - a + 1;
        if (n >= song.bars.length) { status = "A song needs at least one bar."; return; }
        var after = b + 1 < song.bars.length ? letterAt(b + 1) : "", parts = hasParts();
        song.bars.splice(a, n);
        var m = {};
        for (var k in song.marks) { if (Number(k) < a) m[k] = song.marks[k]; else if (Number(k) > b) m[Number(k) - n] = song.marks[k]; }
        song.marks = m;
        if (parts && after !== "" && letterAt(a) !== after) m[a] = after;
        afterBars(n === 1 ? "Deleted bar " + (a + 1) : "Deleted bars " + (a + 1) + "–" + (b + 1));
    }
    function afterBars(what) {
        bad = ({});
        barCount = song.bars.length;
        fitLoop();
        changed(true);
        status = what + " · Ctrl+Z brings it back";
    }
    function copyBars(a, b) {
        clip = song.bars.slice(a, b + 1);
        status = a === b ? "Copied bar " + (a + 1) : "Copied bars " + (a + 1) + "–" + (b + 1);
    }
    function pasteBars(i) {
        for (var k = 0; k < clip.length && i + k < 256; k++) song.bars[i + k] = clip[k];
        afterBars("Pasted " + clip.length + (clip.length === 1 ? " bar" : " bars"));
    }
    // right-click on a bar: works on the whole loop when the bar is inside it
    function barMenu(i, cell, mx, my) {
        var a = i, b = i;
        if (loopOn && loopA >= 0 && inLoop(i)) { a = Math.min(loopA, loopB); b = Math.max(loopA, loopB); }
        var what = a === b ? "bar " + (i + 1) : "bars " + (a + 1) + "–" + (b + 1);
        var items = [{ label: "Play from here", value: "play" },
                     { header: true, label: "Parts" },
                     { label: "A part starts here", value: "A", note: "calmer", on: hasParts() && song.marks[i] === "A" },
                     { label: "B part starts here", value: "B", note: "fuller", on: song.marks[i] === "B" }];
        if (hasParts()) items.push({ label: "No parts", value: "none" });
        items.push({ header: true, label: "Bars" }, { label: "Copy " + what, value: "copy" });
        if (clip.length > 0) items.push({ label: clip.length === 1 ? "Paste the bar here" : "Paste " + clip.length + " bars from here", value: "paste" });
        items.push({ label: "Add a bar before this", value: "insert" }, { label: "Delete " + what, value: "delete" });
        menu = "";
        openMenu("bar", cell, items, function (v) {
            if (v === "play") playFrom(i);
            else if (v === "A" || v === "B") startPart(i, v);
            else if (v === "none") noParts();
            else if (v === "copy") copyBars(a, b);
            else if (v === "paste") pasteBars(i);
            else if (v === "insert") insertBar(i);
            else if (v === "delete") deleteBars(a, b);
        }, 260);
        var p = cell.mapToItem(root, mx, my);
        menuX = Math.max(10, Math.min(p.x, root.width - menuW - 10));
        menuY = p.y;
    }

    // ---- practising ----
    function practiceItems() {
        var out = [{ header: true, label: "Speed up a loop" }, { label: "Off", value: "t0", on: trainer === 0 }];
        [50, 60, 70, 80].forEach(function (p) { out.push({ label: "Start at " + p + "%", value: "t" + p, note: Math.round(song.tempo * p / 100) + " bpm", on: trainer === p }); });
        out.push({ header: true, label: "Key" },
                 { label: "Same key all the way", value: "same", on: song.keys === "same" },
                 { label: "Last chorus a half step up", value: "last", on: song.keys === "last" },
                 { label: "Up a half step every chorus", value: "step", on: song.keys === "step" },
                 { label: "Up a fourth every chorus", value: "fourths", note: "every key in 12", on: song.keys === "fourths" });
        return out;
    }
    function pickPractice(v) {
        if (/^t\d+$/.test(v)) {
            trainer = Number(v.substring(1));
            if (trainer > 0) {
                loopOn = true;
                status = "The loop starts at " + trainer + "% and gets 5% faster each time round.";
            } else status = "The loop stays at full speed";
            if (wantPlay) render(false);
            return;
        }
        setField("keys", v);
        if (v === "fourths" && song.choruses < 12) status = "Set Choruses to 12 to go through every key.";
    }
    function tap() {
        var now = Date.now(), t = taps.length && now - taps[taps.length - 1] < 2200 ? taps.concat([now]).slice(-8) : [now];
        taps = t;
        if (t.length < 3) { status = "Keep tapping the beat…"; return; }
        var bpm = Math.max(30, Math.min(320, Math.round(60000 * (t.length - 1) / (t[t.length - 1] - t[0]))));
        setField("tempo", bpm);
        status = "Tapped: " + bpm + " bpm";
    }
    function compose() {
        if (!song) return;
        var go = function () {
            win.call(["compose"], JSON.stringify(win.song), function (r) {
                if (!r || !r.ok) { win.status = "Couldn't write a song just now."; return; }
                win.loopOn = false;
                win.loopA = win.loopB = -1;
                win.path = "";
                win.song = r.song;
                win.bad = ({});
                win.barCount = r.song.bars.length;
                win.curBar = -1;
                win.barMap = [];
                win.changed(false);
                win.status = "A new song in " + r.song.key + ". Not quite it? Press Write one again, or Ctrl+Z to go back.";
                if (win.wantPlay) win.render(false);
                else win.play();
            });
        };
        if (path !== "") guard(go); else go();
    }
    function setBarCount(n) {
        n = Math.max(1, Math.min(256, n));
        while (song.bars.length < n) song.bars.push("");
        while (song.bars.length > n) song.bars.pop();
        for (var k in song.marks) if (Number(k) >= n) delete song.marks[k];
        fitLoop();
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
        s.marks = {};
        s.keys = "same";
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
        if (kind === "stems") {
            pickFile(["--getexistingdirectory", home + "/Music"], function (dir) {
                win.status = "Recording each player on their own…";
                win.call(["export-stems", dir.replace(/\/$/, "") + "/" + win.safeName() + " - tracks", "new"], JSON.stringify(win.song), function (r) {
                    win.status = r && r.ok ? "Saved " + r.files.length + " tracks in " + r.path.substring(r.path.lastIndexOf("/") + 1) : (r && r.message ? r.message : "Couldn't save the tracks.");
                });
            });
            return;
        }
        var how = { midi: [".mid", "*.mid|MIDI file (*.mid)", "Saving the MIDI file…"],
                    wav: [".wav", "*.wav|WAV audio (*.wav)", "Recording the band to a WAV file…"],
                    mp3: [".mp3", "*.mp3|MP3 audio (*.mp3)", "Recording the band to an MP3…"],
                    pdf: [".pdf", "*.pdf|PDF (*.pdf)", "Writing out the chord chart…"] }[kind];
        var ext = how[0];
        pickFile(["--getsavefilename", home + (kind === "pdf" ? "/Documents/" : "/Music/") + safeName() + ext, how[1]], function (f) {
            var args = ["export-" + kind, f];
            if (f.slice(-ext.length).toLowerCase() !== ext) args = [args[0], f + ext, "new"];
            win.status = how[2];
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
        chordIdx = -1;
        soloNow = [];
        beat = -1;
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
            if (trainer > 0) s.trainer = trainer;
        }
        var my = ++serial;
        // where we are now, to carry on from the same spot in the new sound
        var oldBar = curBar, oldFrac = 0, oldIdx = playIdx;
        if (resume && oldBar >= 0 && oldBar < barMap.length) {
            var bs = oldBar + 1 < barMap.length ? barMap[oldBar + 1][0] - barMap[oldBar][0] : barSeconds();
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
            if (resume && oldBar >= 0 && r.train === win.mapIsTrain) {
                if (r.loop) {
                    for (var k = 0; k < r.bars.length; k++) if (r.bars[k][1] === oldIdx) { pos = r.bars[k][0]; break; }
                } else if (!win.mapIsLoop && oldBar < r.bars.length) {
                    pos = r.bars[oldBar][0];
                } else {
                    for (var j = 0; j < r.bars.length; j++) if (r.bars[j][1] === oldIdx) { pos = r.bars[j][0]; break; }
                }
                var at = 0;
                while (at + 1 < r.bars.length && r.bars[at + 1][0] <= pos) at++;
                if (at + 1 >= r.bars.length) at = Math.max(0, at - 1);
                var bs2 = r.bars.length > 1 ? r.bars[at + 1][0] - r.bars[at][0] : 2;
                pos += oldFrac * bs2;
            } else if (win.startBar >= 0 && !r.loop) {
                for (var m = 0; m < r.bars.length; m++) if (r.bars[m][1] === win.startBar) { pos = r.bars[m][0]; break; }
                win.startBar = -1;
            }
            win.barMap = r.bars;
            win.mapIsLoop = r.loop;
            win.mapIsTrain = r.train;
            win.chordList = r.chords;
            win.soloList = r.solo;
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
            if (mediaStatus === MediaPlayer.EndOfMedia && win.mapIsTrain && win.wantPlay) {
                win.trainer = 0;                      // got there: carry on round the loop at full speed
                win.render(false);
                win.status = "Full speed! The loop carries on from here.";
            } else if (mediaStatus === MediaPlayer.EndOfMedia && !win.mapIsLoop) {
                win.wantPlay = false;
                win.curBar = -1;
                win.chordIdx = -1;
                win.soloNow = [];
                win.beat = -1;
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
            win.follow(t);
        }
    }

    // the chord, the beat and the soloist's notes at a moment in the song
    function follow(t) {
        var c = chordList, k = chordIdx >= 0 && chordIdx < c.length && c[chordIdx][0] <= t ? chordIdx : 0;
        while (k + 1 < c.length && c[k + 1][0] <= t) k++;
        if (c.length === 0 || c[k][0] > t) k = -1;
        if (k !== chordIdx) chordIdx = k;
        var m = barMap, b = -1;
        if (curBar >= 0 && curBar < m.length && styleInfo) {
            var len = curBar + 1 < m.length ? m[curBar + 1][0] - m[curBar][0] : (curBar > 0 ? m[curBar][0] - m[curBar - 1][0] : styleInfo.meter * 60 / song.tempo);
            b = Math.max(0, Math.min(styleInfo.meter - 1, Math.floor((t - m[curBar][0]) / len * styleInfo.meter)));
        }
        if (b !== beat) beat = b;
        var now = [], lo = 0, hi = soloList.length;
        while (lo < hi) { var mid = (lo + hi) >> 1; if (soloList[mid][0] <= t) lo = mid + 1; else hi = mid; }
        for (var i = Math.max(0, lo - 8); i < lo; i++) if (soloList[i][1] > t) now.push(soloList[i][2]);
        if (now.join() !== soloNow.join()) soloNow = now;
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
    Shortcut { sequence: "Ctrl+Z"; onActivated: win.undo() }
    Shortcut { sequences: ["Ctrl+Shift+Z", "Ctrl+Y"]; onActivated: win.redo() }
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
                radius: Theme.soft(16)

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
                        font.pixelSize: 19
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
                        font.pixelSize: 18
                        font.weight: Font.Medium
                        clip: true
                        maximumLength: 80
                        onTextEdited: { win.song.title = text; win.changed(false); }
                        Keys.onReturnPressed: keys.forceActiveFocus()
                    }
                    FButton { id: songsBtn; text: "Songs ▾"; onClicked: win.openMenu("songs", songsBtn, win.demoItems(), function (v) { win.guard(function () { win.setSong(win.info.demos[v], ""); win.status = "Loaded " + win.info.demos[v].title + ". Press Play."; }); }, 300) }
                    FButton { text: "Write one"; onClicked: win.compose() }
                    FButton { text: "New"; onClicked: win.newSong() }
                    FButton { text: "Open"; onClicked: win.browseOpen() }
                    FButton { text: "Save"; onClicked: win.save() }
                    FButton {
                        id: exportBtn
                        text: "Export ▾"
                        onClicked: win.openMenu("export", exportBtn, [{ label: "MIDI file (.mid)", value: "midi", note: "for other music apps" },
                                                                      { label: "WAV audio (.wav)", value: "wav", note: "best quality" }]
                                                .concat(win.info.mp3 ? [{ label: "MP3 audio (.mp3)", value: "mp3", note: "to share" }] : [])
                                                .concat([{ label: "Each player's track", value: "stems", note: "to mix yourself" },
                                                         { label: "Chord chart (.pdf)", value: "pdf", note: "to print" }]),
                                                function (v) { win.exportAs(v); }, 300)
                    }
                    Rectangle { width: 1; height: 26; color: Theme.edge }
                    FButton { text: "Undo"; enabled2: win.undoList.length > 0; onClicked: win.undo() }
                    FButton { text: "Redo"; enabled2: win.redoList.length > 0; onClicked: win.redo() }
                }
            }

            // ── transport and song settings ──
            Glass {
                Layout.fillWidth: true
                implicitHeight: 112
                radius: Theme.soft(16)

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        // Play / Stop
                        SlantBox {
                            implicitWidth: 112
                            implicitHeight: 40
                            color: win.wantPlay ? "#a63a2b" : Theme.accent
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
                                    text: "▶"; color: "white"; font.pixelSize: 17
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: win.wantPlay ? "Stop" : "Play"
                                    color: "white"
                                    font.family: Theme.font
                                    font.pixelSize: 17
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
                            radius: Theme.cornerR(12)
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
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: win.playing && win.playIdx >= 0 ? "Bar " + (win.playIdx + 1) : (win.playing ? " " : "Space to play")
                                    color: Theme.faint
                                    font.family: Theme.font
                                    font.pixelSize: 12
                                }
                            }
                        }

                        Toggle {
                            text: win.loopOn ? (win.loopA >= 0 && win.loopA !== win.loopB ? "Loop " + (win.loopA + 1) + "–" + (win.loopB + 1) : (win.loopA >= 0 ? "Loop bar " + (win.loopA + 1) : "Loop all")) : "Loop"
                            checked: win.loopOn
                            tip: "Click bar numbers to pick which bars to loop"
                            onToggled: c => { win.loopOn = c; if (!c) { win.loopA = win.loopB = -1; } if (win.wantPlay) win.render(true); }
                        }
                        FButton {
                            id: practiceBtn
                            text: (win.trainer > 0 ? "Practice: from " + win.trainer + "%" : "Practice") + " ▾"
                            primary: win.trainer > 0 || (win.rev >= 0 && win.song !== null && win.song.keys !== "same")
                            onClicked: win.openMenu("practice", practiceBtn, win.practiceItems(), win.pickPractice, 300)
                        }
                        Toggle { text: "Count-in"; checked: { win.rev; return win.song ? win.song.countIn : false; } onToggled: c => win.setField("countIn", c) }
                        Toggle { text: "Click"; tip: "A woodblock on every beat"; checked: { win.rev; return win.song ? win.song.click : false; } onToggled: c => win.setField("click", c) }
                        Toggle { text: "Intro"; checked: { win.rev; return win.song ? win.song.intro : false; } onToggled: c => win.setField("intro", c) }
                        Toggle { text: "Ending"; checked: { win.rev; return win.song ? win.song.ending : false; } onToggled: c => win.setField("ending", c) }

                        Item { Layout.fillWidth: true }

                        Text { text: "Volume"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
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
                        Text { text: "Tempo"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14; Layout.leftMargin: 6 }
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
                            font.pixelSize: 15
                            Layout.preferredWidth: 70
                        }
                        FButton { text: "Tap"; onClicked: win.tap() }

                        // choruses
                        Text { text: "Choruses"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
                        FButton { text: "−"; implicitWidth: 34; onClicked: win.setField("choruses", Math.max(1, win.song.choruses - 1)) }
                        Text {
                            text: { win.rev; return win.song ? win.song.choruses : ""; }
                            color: Theme.text; font.family: Theme.mono; font.pixelSize: 15
                            horizontalAlignment: Text.AlignHCenter
                            Layout.preferredWidth: 22
                        }
                        FButton { text: "+"; implicitWidth: 34; onClicked: win.setField("choruses", Math.min(12, win.song.choruses + 1)) }

                        Item { Layout.fillWidth: true }

                        // transpose
                        Text { text: "Transpose"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
                        FButton { text: "−"; implicitWidth: 34; onClicked: win.setField("transpose", Math.max(-11, win.song.transpose - 1)) }
                        Text {
                            text: { win.rev; return win.song ? (win.song.transpose > 0 ? "+" : "") + win.song.transpose : ""; }
                            color: win.song && win.song.transpose !== 0 ? Theme.warn : Theme.text
                            font.family: Theme.mono; font.pixelSize: 15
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
                    radius: Theme.soft(16)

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
                                font.pixelSize: 17
                                font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "Type chords like C, Am7, Bb13 or G/B, one or more to a bar. Right-click a bar for parts, copy, add and delete."
                                color: Theme.faint
                                font.family: Theme.font
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                            Text {
                                text: { win.rev; return win.song ? win.song.bars.length + " bars" : ""; }
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 14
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
                                        id: barCell
                                        width: grid.cellW
                                        height: grid.cellH
                                        bar: index
                                        chords: { win.rev; return win.song && index < win.song.bars.length ? win.song.bars[index] : ""; }
                                        current: win.playing && win.playIdx === index
                                        looped: { win.rev; return win.inLoop(index); }
                                        part: { win.rev; return win.hasParts() ? win.letterAt(index) : ""; }
                                        partStart: { win.rev; return win.hasParts() && (index === 0 || win.song.marks[index] !== undefined); }
                                        onMenuWanted: (mx, my) => win.barMenu(index, barCell, mx, my)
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
                    radius: Theme.soft(16)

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
                                font.pixelSize: 17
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
                                radius: Theme.cornerR(12)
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
                                        Text { text: "Soloist plays"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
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
                                        Text { text: "Calm"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12 }
                                        FSlider {
                                            Layout.fillWidth: true
                                            value: { win.rev; return win.song ? win.song.soloist.intensity : 0.5; }
                                            onMoved: v => { win.song.soloist.intensity = Math.round(v * 100) / 100; win.changed(true); }
                                        }
                                        Text { text: "Fiery"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12 }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Pick {
                                            id: harmonyPick
                                            Layout.fillWidth: true
                                            implicitHeight: 28
                                            caption: "Harmony"
                                            label: {
                                                win.rev;
                                                var h = win.song ? win.song.soloist.harmony : "none";
                                                return h === "thirds" ? "Second voice" : (h === "octave" ? "Octaves" : "Off");
                                            }
                                            onClicked: win.openMenu("harmony", harmonyPick, [
                                                { label: "Off", value: "none", on: win.song.soloist.harmony === "none" },
                                                { label: "Second voice", value: "thirds", note: "under the melody", on: win.song.soloist.harmony === "thirds" },
                                                { label: "Octaves", value: "octave", note: "under the melody", on: win.song.soloist.harmony === "octave" }],
                                                function (v) { win.song.soloist.harmony = v; win.changed(true); }, 280)
                                        }
                                        FButton {
                                            text: "New tune"
                                            onClicked: { win.song.tune = Math.floor(Math.random() * 1000000) + 1; win.changed(true); win.status = "Another melody over the same chords"; }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── what's sounding ──
            Glass {
                Layout.fillWidth: true
                implicitHeight: 150
                visible: win.height >= 800
                radius: Theme.soft(16)
                LivePanel {
                    anchors.fill: parent
                    anchors.margins: 14
                    view: win.liveView
                    chord: win.chordIdx >= 0 && win.chordIdx < win.chordList.length ? win.chordList[win.chordIdx][1] : ""
                    next: win.chordIdx >= 0 && win.chordIdx + 1 < win.chordList.length ? win.chordList[win.chordIdx + 1][1] : ""
                    tones: win.chordIdx >= 0 && win.chordIdx < win.chordList.length ? win.chordList[win.chordIdx][2] : []
                    root: win.chordIdx >= 0 && win.chordIdx < win.chordList.length && win.chordList[win.chordIdx][2].length > 0 ? win.chordList[win.chordIdx][3] : -1
                    solo: win.soloNow
                    beat: win.beat
                    beats: win.styleInfo ? win.styleInfo.meter : 4
                    onViewPicked: v => { win.liveView = v; rememberLater.restart(); }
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
                    font.pixelSize: 14
                    elide: Text.ElideRight
                }
                Text {
                    text: "Space: play / stop · Ctrl+L: loop · Ctrl+Z: undo"
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 12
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
            font.pixelSize: 17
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
                Text { text: "Save your changes first?"; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    text: "\"" + (win.song ? win.song.title : "") + "\" has changes that aren't saved yet."
                    color: Theme.dim; font.family: Theme.font; font.pixelSize: 15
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
            radius: Theme.soft(14)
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
                    radius: Theme.cornerR(8)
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
                        font.pixelSize: 12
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
