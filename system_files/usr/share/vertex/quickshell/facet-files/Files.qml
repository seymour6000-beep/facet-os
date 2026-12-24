import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io

// Vertex Files (4.0): the file manager in Vertex's glass look. Your places
// (Desktop, Documents, Downloads, Pictures, Music, Videos) and drives on the
// left; big icons or a detailed list; search; copy, cut, paste, rename and
// Move to Trash (nothing is ever deleted for good here), from the right-click
// menu or the usual keys. Folders open here; files open in their own app.
// Dolphin stays installed: "Open in Dolphin" in the menu.
FloatingWindow {
    id: win

    property string startPath: ""
    readonly property string home: Quickshell.env("HOME") || "/"
    readonly property string helper: "/usr/libexec/facet/files.py"
    property string path: home
    property var backStack: []
    property var fwdStack: []
    property bool grid: true
    property bool showHidden: false
    onShowHiddenChanged: { selected = {}; anchorIndex = -1; }      // never act on files you can't see
    property string sortBy: "name"           // name / modified / size / kind
    property var selected: ({})              // path -> true
    property int anchorIndex: -1
    // 4.2: what you copied or cut is shared by every Files window (a small file only
    // you can read, gone when you sign out; facet-files makes it before we start)
    property var clip: ({ paths: [], cut: false, id: "" })
    readonly property string clipPath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/facet/files-clip.json"
    FileView {
        id: clipFile
        path: win.clipPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            var c = null;
            try { c = JSON.parse(text()); } catch (e) { return; }          // half written: the next change says it all
            if (!c || !Array.isArray(c.paths)) c = {};
            win.clip = { paths: (c.paths || []).filter(p => typeof p === "string" && p.charAt(0) === "/"), cut: c.cut === true, id: String(c.id || "") };
        }
    }
    function setClip(paths, cut) {
        clip = { paths: paths, cut: cut, id: String(Date.now()) + "-" + Math.floor(Math.random() * 1e6) };
        clipFile.setText(JSON.stringify(clip));
    }
    // 4.2: dragging
    property bool dragging: false            // something from this window is being dragged
    property string dropOn: ""               // the folder that's lit under the pointer
    property var dropAsk: null               // dropped: { x, y, dest, name, paths }: move or copy?
    property string ejecting: ""
    property var drives: []
    property string query: ""
    property var results: null               // search results, or null
    property bool searching: false
    property int searchRun: 0
    property string toast: ""
    property var menuFor: null               // right-click: { x, y, path (or "") }
    property string dialog: ""               // "", "rename", "newfolder", "info"
    property string dialogPath: ""
    property var infoData: null
    property bool busy: false

    readonly property string folderName: path === home ? "Home" : (path === "/" ? "This PC" : path.substring(path.lastIndexOf("/") + 1))
    readonly property int selCount: Object.keys(selected).length
    readonly property var places: [
        { name: "Home", path: home, icons: ["user-home", "folder-home", "folder"] },
        { name: "Desktop", path: home + "/Desktop", icons: ["user-desktop", "folder-desktop", "folder"] },
        { name: "Documents", path: home + "/Documents", icons: ["folder-documents", "folder"] },
        { name: "Downloads", path: home + "/Downloads", icons: ["folder-download", "folder-downloads", "folder"] },
        { name: "Pictures", path: home + "/Pictures", icons: ["folder-pictures", "folder-images", "folder"] },
        { name: "Music", path: home + "/Music", icons: ["folder-music", "folder-sound", "folder"] },
        { name: "Videos", path: home + "/Videos", icons: ["folder-videos", "folder-video", "folder"] },
        { name: "Trash", path: trash, icons: ["user-trash", "trash-empty", "folder"] }
    ]

    title: folderName + " — Vertex Files"
    implicitWidth: 1440
    implicitHeight: 900
    color: Theme.win2

    // Closing the window ends the program (each window is its own), once anything
    // still being copied or moved is done.
    onVisibleChanged: if (!visible && !busy) Qt.quit()
    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: if (!win.visible && !win.busy) Qt.quit()
    }
    // a USB stick plugged in or pulled out
    Timer { interval: 4000; running: win.visible; repeat: true; onTriggered: win.loadDrives() }

    readonly property string trash: home + "/.local/share/Trash/files"
    readonly property bool inTrash: path === trash || path.indexOf(trash + "/") === 0
    function fileUrl(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/"); }

    Component.onCompleted: {
        var p = startPath !== "" ? startPath : home;
        go(p, false);
        loadDrives();
        keys.forceActiveFocus();
    }

    // ---- navigation ----
    function go(p, remember) {
        if (!p) return;
        p = p.length > 1 && p.charAt(p.length - 1) === "/" ? p.substring(0, p.length - 1) : p;
        if (remember !== false && p !== path) { backStack = backStack.concat([path]); fwdStack = []; }
        path = p;
        selected = {};
        anchorIndex = -1;
        searchRun++;                 // a search still running was for the folder you left
        searching = false;
        results = null;
        query = "";
        searchField.text = "";
        menuFor = null;
        dropAsk = null;
    }
    function back() {
        if (backStack.length === 0) return;
        var b = backStack.slice(); var p = b.pop();
        fwdStack = fwdStack.concat([path]); backStack = b; go(p, false);
    }
    function forward() {
        if (fwdStack.length === 0) return;
        var f = fwdStack.slice(); var p = f.pop();
        backStack = backStack.concat([path]); fwdStack = f; go(p, false);
    }
    function up() { if (path !== "/") go(path.substring(0, path.lastIndexOf("/")) || "/"); }
    function open(p, isDir) {
        if (isDir) go(p);
        else Quickshell.execDetached(["xdg-open", p]);
    }

    // ---- selection ----
    function isSel(p) { return selected[p] === true; }
    function pick(index, p, mods) {
        var s = {};
        if (mods & Qt.ControlModifier) {
            s = Object.assign({}, selected);
            if (s[p]) delete s[p]; else s[p] = true;
            anchorIndex = index;
        } else if ((mods & Qt.ShiftModifier) && anchorIndex >= 0 && anchorIndex < count()) {
            var a = Math.min(anchorIndex, index), b = Math.max(anchorIndex, index);
            for (var i = a; i <= b; i++) s[pathAt(i)] = true;
        } else {
            s[p] = true;
            anchorIndex = index;
        }
        selected = s;
    }
    function pathAt(i) { return results ? results[i].path : folder.get(i, "filePath"); }
    function count() { return results ? results.length : folder.count; }
    function selectAll() { var s = {}; for (var i = 0; i < count(); i++) s[pathAt(i)] = true; selected = s; }
    function isDirAt(i) { return results ? results[i].dir === true : folder.get(i, "fileIsDir") === true; }
    function nameAt(i) { return results ? results[i].name : folder.get(i, "fileName"); }
    // arrow keys, Home and End (Shift adds to the selection), and typing a name's first letter
    function step(to, mods) {
        var n = count();
        if (n === 0) return;
        to = Math.max(0, Math.min(n - 1, to));
        var from = Math.min(anchorIndex, n - 1);
        if ((mods & Qt.ShiftModifier) && from >= 0) {
            var s = Object.assign({}, selected);
            for (var i = Math.min(from, to); i <= Math.max(from, to); i++) s[pathAt(i)] = true;
            selected = s;
            anchorIndex = to;
        } else pick(to, pathAt(to), 0);
        (grid ? gridView : listView).positionViewAtIndex(to, grid ? GridView.Contain : ListView.Contain);
    }
    function jump(letter) {
        var n = count();
        for (var k = 1; k <= n; k++) {
            var i = (anchorIndex + k + n) % n;
            if (nameAt(i).toLowerCase().indexOf(letter) === 0) { step(i, 0); return true; }
        }
        return false;
    }
    function openSel() {
        for (var i = 0; i < count(); i++) if (isSel(pathAt(i))) { open(pathAt(i), isDirAt(i)); return; }
    }
    function selPaths() { return Object.keys(selected); }

    // ---- actions (through the helper) ----
    Component {
        id: callComp
        Process {
            id: proc
            property var done: null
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
    function call(args, done) {
        var p = callComp.createObject(win, { command: [win.helper].concat(args), done: done || null });
        p.running = true;
    }
    property bool toastUndo: false           // 4.5: the message has an Undo button
    function say(t, canUndo) { toast = t; toastUndo = canUndo === true; toastTimer.interval = toastUndo ? 8000 : 3500; toastTimer.restart(); }
    Timer { id: toastTimer; onTriggered: { win.toast = ""; win.toastUndo = false; } }

    // ---- undo (4.5): what this window did, newest last ----
    property var undos: []
    readonly property string undoLabel: undos.length === 0 ? "" : ({ move: "Undo move", copy: "Undo copy", rename: "Undo rename", mkdir: "Undo new folder", trash: "Undo delete" })[undos[undos.length - 1].kind]
    function noteUndo(r) {
        if (!r || !r.undo || !r.undo.pairs || r.undo.pairs.length === 0) return false;
        undos = undos.concat([r.undo]).slice(-20);
        return true;
    }
    function undoLast() {
        if (busy) { say("Still working on the last one. Try again in a moment."); return; }
        if (undos.length === 0) { say("Nothing to undo"); return; }
        var u = undos[undos.length - 1];
        undos = undos.slice(0, -1);
        busy = true;
        call(["undo", u.kind].concat(u.pairs.reduce((l, p) => l.concat(p), [])), function (r) {
            win.busy = false;
            win.selected = {};
            win.anchorIndex = -1;
            if (r && r.ok) win.say(({ move: "Moved back", copy: "The copies are in the Trash", rename: "The old name is back", mkdir: "Folder removed", trash: "Back from the Trash" })[u.kind]);
            else if (r && r.failed && r.failed.length) win.say("Couldn't undo " + r.failed.join(", ") + (u.kind === "mkdir" ? ": it isn't empty" : ": it was moved or changed since"));
            else win.say("Couldn't undo that");
            if (win.results) win.runSearch();
            win.loadDrives();
        });
    }

    function loadDrives() {
        call(["drives"], function (r) {
            // left alone for tiny changes in free space, and while something is being dragged
            // over the list: a rebuilt row would lose the click or the drop
            if (!Array.isArray(r) || win.dragging || win.dropOn !== "") return;
            var key = l => JSON.stringify(l.map(d => Object.assign({}, d, { free: Math.round(d.free / 1e8) })));
            if (key(r) !== key(win.drives)) win.drives = r;
        });
    }
    function copySel(cut) {
        var ps = selPaths();
        if (ps.length === 0) return;
        setClip(ps, cut);
        say((cut ? "Cut " : "Copied ") + (ps.length === 1 ? "1 item" : ps.length + " items"));
    }
    function paste(into) {
        if (clip.paths.length === 0 || busy) return;
        var job = clip;
        // cut things can only be pasted once: taken off the list first, so another
        // window can't start moving the same files while this one is at it
        if (job.cut) setClip([], false);
        transfer(job.cut, job.paths, into || path);
    }
    // move or copy, from paste or a drop
    function transfer(move, paths, dest) {
        if (busy || paths.length === 0) return;
        busy = true;
        call([move ? "move" : "copy", dest].concat(paths), function (r) {
            win.busy = false;
            var u = win.noteUndo(r);
            if (r && r.failed && r.failed.length) win.say("Couldn't " + (move ? "move " : "copy ") + r.failed.join(", "));
            else if (r && r.done && r.done.length) win.say((move ? "Moved " : "Copied ") + (r.done.length === 1 ? "1 item" : r.done.length + " items"), u);
            else if (r && r.done) win.say("Already in this folder");
            else win.say(r && r.error ? r.error : "Couldn't " + (move ? "move" : "copy") + " that");
            if (move && win.results) win.runSearch();
            win.loadDrives();
        });
    }

    // ---- dropping files (from this window, another Files window or another app) ----
    function localPaths(urls) {
        var out = [];
        for (var i = 0; i < urls.length; i++) {
            var m = String(urls[i]).match(/^file:\/\/(?:localhost)?(\/.*)$/);
            if (!m) continue;
            var p = "";
            try { p = decodeURIComponent(m[1]); } catch (e) { p = ""; }
            if (p.length > 1 && p.charAt(p.length - 1) === "/") p = p.substring(0, p.length - 1);
            if (p !== "" && out.indexOf(p) < 0) out.push(p);
        }
        return out;
    }
    function dropped(urls, dest, name, x, y) {
        dropOn = "";
        var ps = localPaths(urls);
        if (ps.length === 0) { say("Only files from this PC can be dropped here"); return; }
        if (busy) { say("Still working on the last one. Try again in a moment."); return; }
        if (dest === trash) { trashPaths(ps); return; }
        // ask only about things that would really go somewhere
        call(["drop", dest].concat(ps), function (r) {
            if (!r || !r.ok) { win.say(r && r.error ? r.error : "Couldn't drop that here"); return; }
            if (r.items.length === 0) return;
            if (!r.writable) { win.say("You can't put files in " + name); return; }
            win.menuFor = null;
            win.dropAsk = { x: x, y: y, dest: dest, name: name, paths: r.items };
        });
    }

    // ---- USB sticks ----
    function openDrive(d) {
        if (d.path) { go(d.path); return; }
        call(["mount", d.dev], function (r) {
            if (r && r.ok) { win.loadDrives(); win.go(r.path); }
            else win.say(r && r.error ? r.error : "Couldn't open that drive");
        });
    }
    function eject(d) {
        if (ejecting !== "") return;
        if (busy) { say("Wait until the copying is done, then eject it."); return; }
        ejecting = d.path;
        if (path === d.path || path.indexOf(d.path + "/") === 0) go(home, false);
        call(["eject", d.path], function (r) {
            win.ejecting = "";
            win.say(r && r.ok ? d.name + " is safe to unplug" : r && r.error ? r.error : "Couldn't eject " + d.name);
            win.loadDrives();
        });
    }

    function trashSel() {
        trashPaths(selPaths());
    }
    function trashPaths(ps) {
        if (ps.length === 0 || busy) return;
        busy = true;
        call(["trash"].concat(ps), function (r) {
            win.busy = false;
            win.selected = {};
            win.anchorIndex = -1;
            var u = win.noteUndo(r);
            if (r && r.failed && r.failed.length) win.say("Couldn't move " + r.failed.join(", ") + " to the Trash");
            else win.say((ps.length === 1 ? "1 item" : ps.length + " items") + " moved to the Trash", u);
            if (win.results) win.runSearch();
        });
    }
    function rename(p, name) {
        call(["rename", p, name], function (r) {
            win.noteUndo(r);
            if (r && r.ok) { var s = {}; s[r.path] = true; win.selected = s; if (win.results) win.runSearch(); }
            else win.say(r && r.error ? r.error : "Couldn't rename it");
        });
    }
    function newFolder(name) {
        call(["mkdir", path, name || "New folder"], function (r) {
            win.noteUndo(r);
            if (r && r.ok) { var s = {}; s[r.path] = true; win.selected = s; }
            else win.say(r && r.error ? r.error : "Couldn't make a folder here");
        });
    }
    function runSearch() {
        if (query.trim() === "") { results = null; return; }
        searching = true;
        var run = ++searchRun;
        call(["search", path, query], function (r) {
            if (run !== win.searchRun) return;
            win.searching = false;
            win.results = Array.isArray(r) ? r : [];
            win.selected = {};
            win.anchorIndex = -1;
        });
    }
    function showInfo(p) {
        dialog = "info"; dialogPath = p; infoData = null;
        call(["info", p], function (r) { win.infoData = r; });
    }

    // ---- what a file is ----
    function kindOf(name, isDir) {
        if (isDir) return "Folder";
        var e = ext(name);
        var k = { jpg: "Picture", jpeg: "Picture", png: "Picture", webp: "Picture", gif: "Picture", bmp: "Picture", svg: "Picture", heic: "Picture", avif: "Picture",
                  mp4: "Video", mkv: "Video", webm: "Video", mov: "Video", avi: "Video",
                  mp3: "Music", flac: "Music", ogg: "Music", wav: "Music", m4a: "Music", opus: "Music",
                  pdf: "PDF document", doc: "Word document", docx: "Word document", odt: "Document", rtf: "Document", txt: "Text",
                  xls: "Spreadsheet", xlsx: "Spreadsheet", ods: "Spreadsheet", csv: "Spreadsheet", ppt: "Presentation", pptx: "Presentation",
                  zip: "Archive", tar: "Archive", gz: "Archive", xz: "Archive", "7z": "Archive", rar: "Archive",
                  sh: "Script", py: "Script", desktop: "App shortcut", exe: "Windows program", iso: "Disc image", bbox: "BandBox song" }[e];
        return k || (e ? e.toUpperCase() + " file" : "File");
    }
    function ext(name) { var i = name.lastIndexOf("."); return i > 0 ? name.substring(i + 1).toLowerCase() : ""; }
    function iconsFor(name, isDir, p) {
        if (isDir) {
            for (var i = 0; i < places.length; i++) if (places[i].path === p) return places[i].icons;
            return ["folder"];
        }
        var k = kindOf(name, false);
        var m = { "Picture": ["image-x-generic"], "Video": ["video-x-generic"], "Music": ["audio-x-generic"],
                  "PDF document": ["application-pdf", "x-office-document"], "Word document": ["x-office-document"], "Document": ["x-office-document"],
                  "Text": ["text-x-generic"], "Spreadsheet": ["x-office-spreadsheet"], "Presentation": ["x-office-presentation"],
                  "Archive": ["package-x-generic", "application-x-archive"], "Script": ["text-x-script", "text-x-generic"],
                  "Disc image": ["media-optical", "application-x-cd-image"], "BandBox song": ["application-x-bandbox", "audio-x-generic"] }[k];
        return (m || []).concat(["text-x-generic", "unknown"]);
    }
    function isPicture(name) { return kindOf(name, false) === "Picture" && ext(name) !== "heic"; }
    function human(n) {
        if (n < 1024) return n + " B";
        var u = ["KB", "MB", "GB", "TB"], i = -1;
        do { n /= 1024; i++; } while (n >= 1024 && i < u.length - 1);
        return (n >= 100 ? Math.round(n) : n.toFixed(1)) + " " + u[i];
    }
    function when(d) {
        var t = d instanceof Date ? d : new Date(d * 1000);
        var now = new Date();
        if (t.toDateString() === now.toDateString()) return "Today " + Qt.formatTime(t, Theme.timeFormat);
        return Qt.formatDate(t, t.getFullYear() === now.getFullYear() ? "MMM d" : "MMM d, yyyy");
    }

    FolderListModel {
        id: folder
        folder: win.fileUrl(win.path)
        showDirsFirst: true
        showDotAndDotDot: false
        showHidden: win.showHidden
        sortCaseSensitive: false
        sortField: win.sortBy === "modified" ? FolderListModel.Time : win.sortBy === "size" ? FolderListModel.Size
                 : win.sortBy === "kind" ? FolderListModel.Type : FolderListModel.Name
        sortReversed: win.sortBy === "modified" || win.sortBy === "size"
    }

    // ── the window ──
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            var ctrl = event.modifiers & Qt.ControlModifier;
            if (win.dialog !== "") { if (event.key === Qt.Key_Escape) { win.dialog = ""; event.accepted = true; } return; }
            if (event.key === Qt.Key_Escape) { if (win.dropAsk) win.dropAsk = null; else if (win.menuFor) win.menuFor = null; else if (win.results) win.go(win.path, false); else win.selected = {}; }
            else if (ctrl && event.key === Qt.Key_C) win.copySel(false);
            else if (ctrl && event.key === Qt.Key_X) win.copySel(true);
            else if (ctrl && event.key === Qt.Key_V) win.paste("");
            else if (ctrl && event.key === Qt.Key_Z && !(event.modifiers & Qt.ShiftModifier)) win.undoLast();
            else if (ctrl && event.key === Qt.Key_A) win.selectAll();
            else if (ctrl && event.key === Qt.Key_H) win.showHidden = !win.showHidden;
            else if (ctrl && event.key === Qt.Key_F) searchField.forceActiveFocus();
            else if (ctrl && event.modifiers & Qt.ShiftModifier && event.key === Qt.Key_N) win.dialog = "newfolder";
            else if (event.key === Qt.Key_Delete) { if (!win.inTrash) win.trashSel(); }
            else if (event.key === Qt.Key_F2 && win.selCount === 1) { win.dialogPath = win.selPaths()[0]; win.dialog = "rename"; }
            else if (event.key === Qt.Key_Backspace || (event.modifiers & Qt.AltModifier && event.key === Qt.Key_Left)) win.back();
            else if (event.modifiers & Qt.AltModifier && event.key === Qt.Key_Right) win.forward();
            else if (event.modifiers & Qt.AltModifier && event.key === Qt.Key_Up) win.up();
            else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && win.selCount === 1) win.openSel();
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_Left) {
                if (win.grid) win.step(win.anchorIndex + (event.key === Qt.Key_Right ? 1 : -1), event.modifiers);
            }
            else if (event.key === Qt.Key_Down) win.step(win.anchorIndex < 0 ? 0 : win.anchorIndex + (win.grid ? gridView.perRow : 1), event.modifiers);
            else if (event.key === Qt.Key_Up) win.step(win.anchorIndex - (win.grid ? gridView.perRow : 1), event.modifiers);
            else if (event.key === Qt.Key_Home) win.step(0, event.modifiers);
            else if (event.key === Qt.Key_End) win.step(win.count() - 1, event.modifiers);
            else if (!ctrl && !(event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) && event.text.trim() !== "" && win.jump(event.text.toLowerCase())) {
            } else return;
            event.accepted = true;
        }
    }

    // soft Vertex glow behind everything
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.win }
            GradientStop { position: 1.0; color: Theme.win2 }
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ── sidebar ──
        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 232
            color: Theme.over(0.025)
            Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.edge }
            Flickable {
                anchors.fill: parent
                anchors.margins: 12
                contentHeight: side.implicitHeight
                clip: true
                ColumnLayout {
                    id: side
                    width: parent.width
                    spacing: 2
                    Row {
                        Layout.bottomMargin: 14
                        Layout.topMargin: 6
                        Layout.leftMargin: 6
                        spacing: 10
                        Icon { names: ["system-file-manager", "folder"]; size: 26; anchors.verticalCenter: parent.verticalCenter }
                        Text { text: "Files"; color: Theme.text; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                    }
                    Text { text: "Places"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold; Layout.leftMargin: 8; Layout.bottomMargin: 4 }
                    Repeater {
                        model: win.places
                        delegate: SideRow {
                            required property var modelData
                            label: modelData.name
                            icons: modelData.icons
                            on: win.path === modelData.path && !win.results
                            onHit: win.go(modelData.path)
                            files: win
                            dropPath: modelData.path
                        }
                    }
                    Text { text: "Drives"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold; Layout.leftMargin: 8; Layout.topMargin: 14; Layout.bottomMargin: 4 }
                    Repeater {
                        model: win.drives
                        delegate: SideRow {
                            required property var modelData
                            label: modelData.name
                            icons: [modelData.icon, "drive-harddisk"]
                            on: modelData.path !== "" && win.path === modelData.path && modelData.path !== win.home && !win.results      // (Home lights up under Places)
                            meter: modelData.path !== "" && modelData.size > 0 ? 1 - modelData.free / modelData.size : -1
                            detail: modelData.path === "" ? win.human(modelData.size) + " · click to open" : win.ejecting === modelData.path ? "Ejecting…" : modelData.size > 0 ? win.human(modelData.free) + " free of " + win.human(modelData.size) + (modelData.readonly ? " · read-only" : "") : ""
                            onHit: win.openDrive(modelData)
                            files: win
                            dropPath: modelData.path
                            canEject: modelData.eject === true && win.ejecting === ""
                            onEjected: win.eject(modelData)
                        }
                    }
                }
            }
        }

        // ── main ──
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // toolbar
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 60
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 6
                    IconButton { implicitWidth: 36; implicitHeight: 36; facet: "back"; iconSize: 17; tint: Theme.text; opacity: win.backStack.length ? 1 : 0.35; onClicked: win.back() }
                    IconButton { implicitWidth: 36; implicitHeight: 36; facet: "next"; iconSize: 17; tint: Theme.text; opacity: win.fwdStack.length ? 1 : 0.35; onClicked: win.forward() }
                    IconButton { implicitWidth: 36; implicitHeight: 36; facet: "up"; iconSize: 17; tint: Theme.text; opacity: win.path !== "/" ? 1 : 0.35; onClicked: win.up() }
                    // where you are: click a part to go there
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        Layout.leftMargin: 6
                        radius: Theme.cornerR(10, 2)
                        color: Theme.field
                        border.width: 1
                        border.color: Theme.edge
                        clip: true
                        Row {
                            id: crumbs
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.min(10, parent.width - width - 10)
                            spacing: 2
                            Repeater {
                                model: {
                                    if (win.results) return [{ label: "Search results for “" + win.query + "” in " + win.folderName, path: "" }];
                                    var out = [], p = win.path, h = win.home;
                                    var start = p === h || p.indexOf(h + "/") === 0 ? h : "";
                                    out.push(start === h ? { label: "Home", path: h } : { label: "This PC", path: "/" });
                                    var rest = p.substring(start.length).split("/").filter(s => s !== "");
                                    var acc = start;
                                    for (var i = 0; i < rest.length; i++) { acc += "/" + rest[i]; out.push({ label: rest[i], path: acc }); }
                                    return out;
                                }
                                delegate: Row {
                                    id: crumb
                                    required property var modelData
                                    required property int index
                                    spacing: 2
                                    Icon { visible: crumb.index > 0; facet: "chevron-right"; size: 12; tint: Theme.faint; anchors.verticalCenter: parent.verticalCenter }
                                    Rectangle {
                                        width: ct.implicitWidth + 14
                                        height: 28
                                        radius: Theme.cornerR(8, 2)
                                        color: cm.containsMouse && crumb.modelData.path !== "" ? Theme.hover : "transparent"
                                        Text {
                                            id: ct
                                            anchors.centerIn: parent
                                            text: crumb.modelData.label
                                            textFormat: Text.PlainText
                                            color: crumb.modelData.path === win.path ? Theme.text : Theme.dim
                                            font.family: Theme.font
                                            font.pixelSize: 13
                                            font.weight: crumb.modelData.path === win.path ? Font.DemiBold : Font.Normal
                                        }
                                        MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; onClicked: if (crumb.modelData.path !== "") win.go(crumb.modelData.path) }
                                    }
                                }
                            }
                        }
                    }
                    // search
                    Rectangle {
                        Layout.preferredWidth: 280
                        Layout.preferredHeight: 38
                        radius: Theme.cornerR(10, 2)
                        color: Theme.field
                        border.width: 1
                        border.color: searchField.activeFocus ? Theme.acc(0.6) : Theme.edge
                        Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; facet: "search"; size: 15; tint: Theme.dim }
                        TextInput {
                            id: searchField
                            x: 36
                            width: parent.width - 48
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 13
                            clip: true
                            selectByMouse: true
                            selectionColor: Theme.accent
                            onAccepted: { win.query = text; win.runSearch(); keys.forceActiveFocus(); }
                            Keys.onEscapePressed: { text = ""; win.go(win.path, false); keys.forceActiveFocus(); }
                            Text {
                                visible: searchField.text === ""
                                textFormat: Text.PlainText
                                text: "Search " + win.folderName
                                color: Theme.faint
                                font: searchField.font
                            }
                        }
                    }
                    IconButton {
                        implicitWidth: 36; implicitHeight: 36
                        facet: win.grid ? "list" : "grid"
                        iconSize: 17; tint: Theme.text
                        onClicked: win.grid = !win.grid
                    }
                    IconButton { implicitWidth: 36; implicitHeight: 36; facet: "newfolder"; iconSize: 17; tint: Theme.text; onClicked: win.dialog = "newfolder" }
                    IconButton {
                        implicitWidth: 36; implicitHeight: 36; facet: "more"; iconSize: 17; tint: Theme.text
                        onClicked: { var p = mapToItem(win.contentItem, width / 2, height); win.menuFor = { x: p.x - 200, y: p.y + 4, path: "" }; }
                    }
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.edge }
            }

            // list header (list view)
            Item {
                visible: !win.grid
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 26
                    anchors.rightMargin: 26
                    spacing: 12
                    Repeater {
                        model: [{ id: "name", label: "Name", w: -1 }, { id: "modified", label: "Modified", w: 170 }, { id: "kind", label: "Kind", w: 160 }, { id: "size", label: "Size", w: 100 }]
                        delegate: Text {
                            required property var modelData
                            Layout.fillWidth: modelData.w < 0
                            Layout.preferredWidth: modelData.w < 0 ? -1 : modelData.w
                            text: modelData.label + (win.sortBy === modelData.id ? (modelData.id === "name" || modelData.id === "kind" ? "  ↑" : "  ↓") : "")
                            color: win.sortBy === modelData.id ? Theme.text : Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.sortBy = parent.modelData.id }
                        }
                    }
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.edge; opacity: 0.6 }
            }

            // the files
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                MouseArea {    // empty space: clear selection, right-click for the folder menu
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        keys.forceActiveFocus();
                        win.selected = {};
                        if (mouse.button === Qt.RightButton) { var p = mapToItem(win.contentItem, mouse.x, mouse.y); win.menuFor = { x: p.x, y: p.y, path: "" }; }
                        else win.menuFor = null;
                    }
                }

                GridView {
                    id: gridView
                    visible: win.grid
                    anchors.fill: parent
                    anchors.margins: 14
                    readonly property int perRow: Math.max(1, Math.floor(width / 132))
                    cellWidth: Math.floor(width / perRow)
                    cellHeight: 138
                    model: win.results ? win.results : folder
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: FileTile {
                        width: gridView.cellWidth
                        height: gridView.cellHeight
                        files: win
                        gridMode: true
                    }
                }
                ListView {
                    id: listView
                    visible: !win.grid
                    anchors.fill: parent
                    anchors.margins: 12
                    model: win.results ? win.results : folder
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: FileTile {
                        width: listView.width
                        height: 40
                        files: win
                        gridMode: false
                    }
                }

                // dropped between the files: into the folder you're looking at. (Folders and
                // the sidebar have their own; the one on top gets it.)
                DropArea {
                    z: -1
                    anchors.fill: parent
                    enabled: !win.inTrash && !win.results
                    keys: ["text/uri-list"]
                    onEntered: drag => { win.dropOn = win.path; drag.accept(Qt.CopyAction); }
                    onExited: if (win.dropOn === win.path) win.dropOn = ""
                    onDropped: drop => {
                        var p = mapToItem(win.contentItem, drop.x, drop.y);
                        drop.accept(Qt.CopyAction);
                        win.dropped(drop.urls, win.path, win.folderName, p.x, p.y);
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 6
                    visible: win.dropOn === win.path && !win.dragging
                    radius: Theme.cornerR(12, 3)
                    color: Theme.acc(0.07)
                    border.width: 1
                    border.color: Theme.acc(0.6)
                }

                Text {
                    anchors.centerIn: parent
                    visible: win.count() === 0
                    textFormat: Text.PlainText
                    text: win.searching ? "Searching…" : win.results ? "Nothing called “" + win.query + "” in " + win.folderName : "This folder is empty"
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 15
                }
            }

            // status bar
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: Theme.edge }
                Text {
                    x: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: (win.count() === 1 ? "1 item" : win.count() + " items") + (win.selCount ? " · " + win.selCount + " selected" : "")
                          + (win.busy ? " · working…" : "") + (win.clip.paths.length ? " · " + win.clip.paths.length + (win.clip.cut ? " to move" : " to paste") : "")
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 12
                }
                Text {
                    id: undoLink
                    visible: win.toastUndo && win.undos.length > 0
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Undo"
                    color: undoMouse.containsMouse ? Theme.text : Theme.accentLight
                    font.family: Theme.font
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.underline: undoMouse.containsMouse
                    MouseArea { id: undoMouse; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { win.undoLast(); keys.forceActiveFocus(); } }
                }
                Text {
                    anchors.right: undoLink.visible ? undoLink.left : parent.right
                    anchors.rightMargin: undoLink.visible ? 12 : 18
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: win.toast
                    color: Theme.accentLight
                    font.family: Theme.font
                    font.pixelSize: 12
                }
            }
        }
    }

    // the mouse's back and forward buttons, anywhere in the window
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.BackButton | Qt.ForwardButton
        onClicked: mouse => { if (mouse.button === Qt.BackButton) win.back(); else win.forward(); }
    }

    // ── right-click menu ──
    MouseArea {
        anchors.fill: parent
        visible: win.menuFor !== null
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: win.menuFor = null
    }
    VCard {
        id: menu
        visible: win.menuFor !== null
        strong: true
        cut: Theme.cutFor(Theme.cornerStyle, true) > 0 ? 9 : 0
        radius: 12
        width: 230
        height: menuCol.implicitHeight + 12
        x: win.menuFor ? Math.min(win.menuFor.x, win.width - width - 8) : 0
        y: win.menuFor ? Math.min(win.menuFor.y, win.height - height - 8) : 0
        readonly property bool forItem: win.menuFor !== null && win.menuFor.path !== ""
        readonly property var rows: forItem ? [
            { label: "Open", act: m => { if (win.selCount === 1) win.open(m.path, m.dir === true); else { var ps = win.selPaths(); for (var i = 0; i < ps.length; i++) win.open(ps[i], false); } } },
            { sep: true },
            { label: "Cut", key: "Ctrl+X", act: () => win.copySel(true) },
            { label: "Copy", key: "Ctrl+C", act: () => win.copySel(false) },
            { label: "Paste into folder", key: "", act: m => win.paste(m.path), hide: !win.menuFor.dir || win.clip.paths.length === 0 },
            { label: "Rename", key: "F2", act: m => { win.dialogPath = m.path; win.dialog = "rename"; }, hide: win.selCount !== 1 },
            { label: "Copy path", act: () => Quickshell.execDetached(["wl-copy", win.selPaths().join("\n")]) },
            { label: "Properties", act: m => win.showInfo(m.path), hide: win.selCount !== 1 },
            { sep: true },
            { label: "Restore or empty in Dolphin…", act: () => Quickshell.execDetached(["dolphin", "--new-window", "trash:/"]), hide: !win.inTrash },
            { label: "Move to Trash", key: "Delete", act: () => win.trashSel(), danger: true, hide: win.inTrash }
        ] : [
            { label: "Restore or empty in Dolphin…", act: () => Quickshell.execDetached(["dolphin", "--new-window", "trash:/"]), hide: !win.inTrash },
            { label: "New folder", key: "Ctrl+Shift+N", act: () => win.dialog = "newfolder", hide: win.inTrash },
            { label: "Paste", key: "Ctrl+V", act: () => win.paste(""), hide: win.clip.paths.length === 0 },
            { label: win.undoLabel, key: "Ctrl+Z", act: () => win.undoLast(), hide: win.undoLabel === "" },
            { label: "Select all", key: "Ctrl+A", act: () => win.selectAll() },
            { sep: true },
            { label: win.showHidden ? "Hide hidden files" : "Show hidden files", key: "Ctrl+H", act: () => win.showHidden = !win.showHidden },
            { label: "Sort by name", act: () => win.sortBy = "name", hide: win.sortBy === "name" },
            { label: "Sort by date", act: () => win.sortBy = "modified", hide: win.sortBy === "modified" },
            { label: "Sort by size", act: () => win.sortBy = "size", hide: win.sortBy === "size" },
            { sep: true },
            { label: "Open terminal here", act: () => Quickshell.execDetached(["ptyxis", "--new-window", "--working-directory", win.path]) },
            { label: "Open in Dolphin", act: () => Quickshell.execDetached(["dolphin", "--new-window", win.path]) },
            { label: "Properties", act: () => win.showInfo(win.path) }
        ]
        Column {
            id: menuCol
            x: 6
            y: 6
            width: parent.width - 12
            Repeater {
                model: menu.rows.filter(r => !r.hide)
                delegate: Item {
                    id: mi
                    required property var modelData
                    width: menuCol.width
                    height: modelData.sep ? 9 : 34
                    Rectangle { visible: mi.modelData.sep === true; anchors.centerIn: parent; width: parent.width - 16; height: 1; color: Theme.edge }
                    Rectangle {
                        visible: !mi.modelData.sep
                        anchors.fill: parent
                        radius: Theme.cornerR(8, 2)
                        color: mm.containsMouse ? (mi.modelData.danger ? Qt.rgba(0.97, 0.44, 0.44, 0.18) : Theme.acc(0.18)) : "transparent"
                        Text {
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: mi.modelData.label || ""
                            color: mi.modelData.danger ? Theme.bad : Theme.text
                            font.family: Theme.font
                            font.pixelSize: 13
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: mi.modelData.key || ""
                            color: Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 11
                        }
                        MouseArea {
                            id: mm
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: { var a = mi.modelData.act, m = win.menuFor; win.menuFor = null; keys.forceActiveFocus(); if (a) a(m); }
                        }
                    }
                }
            }
        }
    }

    // ── dropped: move or copy? ──
    MouseArea {
        anchors.fill: parent
        visible: win.dropAsk !== null
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: win.dropAsk = null
    }
    VCard {
        id: asker
        visible: win.dropAsk !== null
        strong: true
        cut: Theme.cutFor(Theme.cornerStyle, true) > 0 ? 9 : 0
        radius: 12
        width: 250
        height: askCol.implicitHeight + 12
        x: win.dropAsk ? Math.max(8, Math.min(win.dropAsk.x, win.width - width - 8)) : 0
        y: win.dropAsk ? Math.max(8, Math.min(win.dropAsk.y, win.height - height - 8)) : 0
        Column {
            id: askCol
            x: 6
            y: 6
            width: parent.width - 12
            Text {
                leftPadding: 12
                rightPadding: 12
                topPadding: 8
                bottomPadding: 6
                width: parent.width
                text: !win.dropAsk ? "" : (win.dropAsk.paths.length === 1 ? "“" + win.dropAsk.paths[0].substring(win.dropAsk.paths[0].lastIndexOf("/") + 1) + "”" : win.dropAsk.paths.length + " items") + " to " + win.dropAsk.name
                textFormat: Text.PlainText
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 12
                elide: Text.ElideMiddle
            }
            Repeater {
                model: [{ label: "Move here", act: "move" }, { label: "Copy here", act: "copy" }, { label: "Cancel", act: "" }]
                delegate: Rectangle {
                    id: askRow
                    required property var modelData
                    width: askCol.width
                    height: 34
                    radius: Theme.cornerR(8, 2)
                    color: askMouse.containsMouse ? Theme.acc(0.18) : "transparent"
                    Text {
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: askRow.modelData.label
                        color: askRow.modelData.act === "" ? Theme.dim : Theme.text
                        font.family: Theme.font
                        font.pixelSize: 13
                    }
                    MouseArea {
                        id: askMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            var a = win.dropAsk;
                            win.dropAsk = null;
                            keys.forceActiveFocus();
                            if (a && askRow.modelData.act !== "") win.transfer(askRow.modelData.act === "move", a.paths, a.dest);
                        }
                    }
                }
            }
        }
    }

    // ── small dialogs: rename, new folder, properties ──
    Rectangle {
        anchors.fill: parent
        visible: win.dialog !== ""
        color: Qt.rgba(0.02, 0.03, 0.08, 0.55)
        MouseArea { anchors.fill: parent; onClicked: { win.dialog = ""; keys.forceActiveFocus(); } }
    }
    VCard {
        id: dlg
        visible: win.dialog !== ""
        anchors.centerIn: parent
        width: 440
        height: dlgCol.implicitHeight + 40
        strong: true
        facets: true
        cut: Theme.cutFor(Theme.cornerStyle, false) > 0 ? 14 : 0
        radius: 16
        onVisibleChanged: if (visible && win.dialog !== "info") {
            nameField.text = win.dialog === "rename" ? win.dialogPath.substring(win.dialogPath.lastIndexOf("/") + 1) : "New folder";
            nameField.forceActiveFocus();
            var dot = nameField.text.lastIndexOf(".");
            nameField.select(0, win.dialog === "rename" && dot > 0 ? dot : nameField.text.length);
        }
        ColumnLayout {
            id: dlgCol
            x: 20
            y: 20
            width: parent.width - 40
            spacing: 14
            Text {
                text: win.dialog === "rename" ? "Rename" : win.dialog === "newfolder" ? "New folder" : "Properties"
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 17
                font.weight: Font.DemiBold
            }
            Rectangle {
                visible: win.dialog !== "info"
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                radius: Theme.cornerR(10, 2)
                color: Theme.field
                border.width: 1
                border.color: Theme.acc(0.6)
                TextInput {
                    id: nameField
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 14
                    selectByMouse: true; selectionColor: Theme.accent
                    clip: true
                    onAccepted: dlg.ok()
                    Keys.onEscapePressed: { win.dialog = ""; keys.forceActiveFocus(); }
                }
            }
            Column {
                visible: win.dialog === "info"
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: win.dialog !== "info" ? [] : [
                        ["Name", win.dialogPath.substring(win.dialogPath.lastIndexOf("/") + 1) || "/"],
                        ["Where", win.dialogPath.substring(0, win.dialogPath.lastIndexOf("/")) || "/"],
                        ["Size", win.infoData && win.infoData.ok === false ? "Couldn't read it" : win.infoData ? win.human(win.infoData.size) + (win.infoData.dir ? " · " + win.infoData.items + " items" : "") : "Working it out…"],
                        ["Modified", win.infoData && win.infoData.ok !== false ? Qt.formatDateTime(new Date(win.infoData.mtime * 1000), "dddd, MMMM d, yyyy · " + Theme.timeFormat) : ""]
                    ]
                    delegate: Row {
                        required property var modelData
                        spacing: 12
                        Text { width: 80; text: modelData[0]; color: Theme.dim; font.family: Theme.font; font.pixelSize: 13 }
                        Text { width: 300; text: modelData[1]; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 13; wrapMode: Text.WrapAnywhere }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }
                FButton { text: win.dialog === "info" ? "Close" : "Cancel"; onClicked: { win.dialog = ""; keys.forceActiveFocus(); } }
                FButton { visible: win.dialog !== "info"; text: win.dialog === "rename" ? "Rename" : "Create"; primary: true; onClicked: dlg.ok() }
            }
        }
        function ok() {
            var n = nameField.text.trim();
            if (n !== "") {
                if (win.dialog === "rename") win.rename(win.dialogPath, n);
                else if (win.dialog === "newfolder") win.newFolder(n);
            }
            win.dialog = "";
            keys.forceActiveFocus();
        }
    }
}
