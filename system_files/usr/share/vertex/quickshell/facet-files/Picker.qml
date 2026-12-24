import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io

// 5.1: Vertex's Open and Save windows, for every app that asks the desktop for one
// (Chrome, Flatpak and KDE apps) and Vertex's own. Vertex Files' look: places and
// drives on the left, big icons or a list, search, and a line of light along the
// bottom with the name, the kind of file and the buttons.
// pick.py says what's asked (ask.json) and passes on what you picked (answer.json).
FloatingWindow {
    id: win

    property string box: ""
    property var ask: ({ mode: "open", title: "", accept: "", folder: "", name: "", multiple: false, filters: [], filter: -1, choices: [], app: "", files: [] })
    readonly property string mode: ask.mode          // open / folder / save / files (a folder for several files)
    readonly property bool saving: mode === "save"
    readonly property bool wantFolder: mode === "folder" || mode === "files"
    property bool ready: false
    property bool answered: false
    readonly property string helper: "/usr/libexec/facet/files.py"

    property string path: FileInfo.home
    property var backStack: []
    property bool grid: true
    property bool showHidden: false
    onShowHiddenChanged: clearSel()
    property string sortBy: "name"
    property var selected: ({})
    property int anchorIndex: -1
    property string query: ""
    property var results: null
    property bool searching: false
    property int searchRun: 0
    property var drives: []
    property int filterIndex: -1
    property bool filterOpen: false
    property var chosen: ({})                         // the app's own extra options: id -> value
    property string note: ""
    property string replacing: ""                     // "Replace it?" for this path
    property real askedAt: 0
    onReplacingChanged: askedAt = Date.now()
    property bool naming: false                       // "New folder"
    property bool checking: false

    // what FileTile asks its window (nothing is dragged or cut here)
    readonly property bool inTrash: true
    property bool dragging: false
    property string dropOn: ""
    readonly property var clip: ({ paths: [], cut: false })
    property var menuFor: null

    readonly property string folderName: path === FileInfo.home ? "Home" : path === "/" ? "This PC" : path.substring(path.lastIndexOf("/") + 1)
    readonly property int selCount: Object.keys(selected).length
    readonly property string heading: ask.title !== "" ? ask.title : saving ? "Save as" : wantFolder ? "Choose a folder" : ask.multiple ? "Open files" : "Open a file"
    readonly property string okLabel: {
        if (wantFolder && selCount === 0 && nameField.text === "") return mode === "files" ? "Save here" : "Choose this folder";
        return ask.accept !== "" ? ask.accept : saving || mode === "files" ? "Save" : wantFolder ? "Choose" : "Open";
    }

    title: heading
    implicitWidth: 1180
    implicitHeight: 760
    minimumSize: Qt.size(760, 480)
    color: Theme.win2

    FileView {
        id: askFile
        path: win.box === "" ? "" : win.box + "/ask.json"
        printErrors: false
        onLoaded: win.begin(text())
        onLoadFailed: Qt.quit()                       // no question: pick.py uses KDE's window
    }
    FileView {
        id: answerFile
        path: win.box === "" ? "" : win.box + "/answer.json"
        printErrors: false
        onSaved: Qt.quit()
        onSaveFailed: Qt.quit()
    }
    function begin(t) {
        if (ready) return;
        var a = null;
        try { a = JSON.parse(t); } catch (e) { a = null; }
        if (!a || !a.mode) { Qt.quit(); return; }
        ask = Object.assign({}, ask, a);
        filterIndex = ask.filter;
        var c = {};
        for (var i = 0; i < ask.choices.length; i++) c[ask.choices[i].id] = ask.choices[i].value;
        chosen = c;
        go(ask.folder || FileInfo.home, false);
        ready = true;
        loadDrives();
        if (saving) {
            nameField.text = ask.name;
            nameField.forceActiveFocus();
            var dot = ask.name.lastIndexOf(".");
            nameField.select(0, dot > 0 ? dot : ask.name.length);
        } else keys.forceActiveFocus();
    }
    function answer(a) {
        if (answered) return;
        answered = true;
        answerFile.setText(JSON.stringify(a));
        quitSoon.start();
    }
    function cancel() { answer({ ok: false }); }
    function finish(paths) { answer({ ok: true, paths: paths, filter: filterIndex, choices: chosen }); }
    Timer { id: quitSoon; interval: 1500; onTriggered: Qt.quit() }
    // closing the window is Cancel
    onVisibleChanged: if (!visible && ready) cancel()

    // ---- the helper ----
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
    function loadDrives() { call(["drives"], r => { if (Array.isArray(r)) win.drives = r; }); }
    function openDrive(d) {
        if (d.path) { go(d.path); return; }
        call(["mount", d.dev], function (r) {
            if (r && r.ok) { win.loadDrives(); win.go(r.path); }
            else win.say(r && r.error ? r.error : "Couldn't open that drive");
        });
    }
    function say(t) { note = t; noteTimer.restart(); }
    Timer { id: noteTimer; interval: 5000; onTriggered: win.note = "" }

    // ---- where you are ----
    function clearSel() { selected = {}; anchorIndex = -1; }
    function go(p, remember) {
        if (!p) return;
        p = p.length > 1 && p.charAt(p.length - 1) === "/" ? p.substring(0, p.length - 1) : p;
        if (remember !== false && p !== path) backStack = backStack.concat([path]);
        path = p;
        clearSel();
        if (!saving) nameField.text = "";
        searchRun++;
        searching = false;
        results = null;
        query = "";
        searchField.text = "";
        filterOpen = false;
        note = "";
    }
    function back() {
        if (backStack.length === 0) return;
        var b = backStack.slice(), p = b.pop();
        backStack = b;
        go(p, false);
    }
    function up() { if (path !== "/") go(path.substring(0, path.lastIndexOf("/")) || "/"); }
    function runSearch() {
        if (query.trim() === "") { go(path, false); return; }
        searching = true;
        var run = ++searchRun;
        call(["search", path, query], function (r) {
            if (run !== win.searchRun) return;
            win.searching = false;
            win.results = (Array.isArray(r) ? r : []).filter(x => x.dir || (!win.wantFolder && win.fits(x.name)));
            win.clearSel();
        });
    }

    // ---- kinds of file ----
    readonly property var globs: filterIndex >= 0 && filterIndex < ask.filters.length ? ask.filters[filterIndex].globs : ["*"]
    onGlobsChanged: { clearSel(); if (results) runSearch(); }
    function fits(name) {
        for (var i = 0; i < globs.length; i++) {
            if (globs[i] === "*") return true;
            var re = globs[i].replace(/[.+^${}()|\\]/g, "\\$&").replace(/\*/g, ".*").replace(/\?/g, ".");
            try { if (new RegExp("^" + re + "$", "i").test(name)) return true; } catch (e) {}
        }
        return false;
    }
    // the ending a kind of file gets when you don't type one (pick.py knows; "" = none)
    function ending(f) { return f && f.ext ? f.ext : ""; }
    function pickFilter(i) {
        filterOpen = false;
        if (saving && i !== filterIndex) {            // Saving as something else: the name's ending follows
            var want = ending(ask.filters[i]), n = nameField.text, dot = n.lastIndexOf(".");
            if (want !== "" && n !== "") {
                var now = dot > 0 ? n.substring(dot).toLowerCase() : "";
                var known = ask.filters.some(f => f.globs.some(g => g.toLowerCase() === "*" + now));
                if (now !== "" && known) nameField.text = n.substring(0, dot) + want;
                else if (now === "") nameField.text = n + want;
            }
        }
        filterIndex = i;
    }

    // ---- choosing (FileTile calls isSel, pick and open) ----
    function isSel(p) { return selected[p] === true; }
    function selPaths() { return Object.keys(selected); }
    function count() { return results ? results.length : folder.count; }
    function pathAt(i) { return results ? results[i].path : folder.get(i, "filePath"); }
    function isDirAt(i) { return results ? results[i].dir === true : folder.get(i, "fileIsDir") === true; }
    function nameAt(i) { return results ? results[i].name : folder.get(i, "fileName"); }
    function pick(index, p, mods) {
        var s = {};
        if (ask.multiple && (mods & Qt.ControlModifier)) {
            s = Object.assign({}, selected);
            if (s[p]) delete s[p]; else s[p] = true;
            anchorIndex = index;
        } else if (ask.multiple && (mods & Qt.ShiftModifier) && anchorIndex >= 0 && anchorIndex < count()) {
            for (var i = Math.min(anchorIndex, index); i <= Math.max(anchorIndex, index); i++) s[pathAt(i)] = true;
        } else {
            s[p] = true;
            anchorIndex = index;
        }
        selected = s;
        showName();
    }
    // the name line follows what's selected (when saving: a file's name, to save over or change)
    function showName() {
        var names = [], files = 0;
        for (var i = 0; i < count(); i++) if (isSel(pathAt(i)) && (wantFolder || !isDirAt(i))) { names.push(nameAt(i)); files++; }
        if (saving) { if (files === 1) nameField.text = names[0]; }
        else nameField.text = names.length === 1 ? names[0] : "";
    }
    function step(to, mods) {
        var n = count();
        if (n === 0) return;
        to = Math.max(0, Math.min(n - 1, to));
        pick(to, pathAt(to), 0);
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
    function open(p, isDir) {
        if (isDir) { go(p); return; }
        if (saving) { nameField.text = p.substring(p.lastIndexOf("/") + 1); if (results) path = p.substring(0, p.lastIndexOf("/")) || "/"; accept(); }
        else if (!wantFolder) finish([p]);
    }

    // ---- the button ----
    function full(t) {
        if (t === "~") return FileInfo.home;
        if (t.indexOf("~/") === 0) return FileInfo.home + t.substring(1);
        return t.charAt(0) === "/" ? t : (path === "/" ? "" : path) + "/" + t;
    }
    function accept() {
        if (answered || checking || !ready) return;
        var typed = nameField.text.trim();
        var sel = selPaths();
        if (saving) {
            for (var i = 0; i < count(); i++) {
                if (sel.length !== 1 || pathAt(i) !== sel[0]) continue;
                if (isDirAt(i)) { go(sel[0]); return; }                     // a folder is picked: into it, not past it
                if (nameField.text === nameAt(i)) { look(sel[0], (p3, w3) => win.saveAt(p3, w3)); return; }      // this very file, wherever the search found it
            }
            if (typed === "") { say("Give it a name first"); nameField.forceActiveFocus(); return; }
            var want = ending(ask.filters[filterIndex]);
            var base = typed.substring(typed.lastIndexOf("/") + 1);
            look(typed, function (p, w) {
                if (w.dir) { nameField.text = ask.name; go(p); return; }
                if (want !== "" && base.indexOf(".") < 0) { look(typed + want, (p2, w2) => win.saveAt(p2, w2)); return; }
                win.saveAt(p, w);
            });
            return;
        }
        if (wantFolder) {
            if (typed === "" || sel.length > 0) { finish(sel.length > 0 ? sel : [path]); return; }
            look(typed, function (p, w) { if (w.dir) win.finish([p]); else win.say("There's no folder called “" + typed + "” here"); });
            return;
        }
        if (sel.length > 0) {
            var files = [];
            var dirs = [];
            for (var j = 0; j < count(); j++) if (isSel(pathAt(j))) (isDirAt(j) ? dirs : files).push(pathAt(j));
            if (files.length > 0 && (sel.length > 1 || typed === "" || files[0].endsWith("/" + nameField.text) || results)) { finish(files); return; }
            if (files.length === 0 && dirs.length === 1 && typed === "") { go(dirs[0]); return; }
        }
        if (typed === "") { say("Pick a file first"); return; }
        look(typed, function (p, w) {
            if (w.dir) win.go(p);
            else if (w.exists) win.finish([p]);
            else win.say("There's no file called “" + typed + "” here");
        });
    }
    function look(t, then) {
        var p = full(t);
        checking = true;
        call(["what", p], function (r) {
            win.checking = false;
            if (r && r.ok) then(r.path, r);
            else win.say(r && r.error ? r.error : "That name can't be used.");
        });
    }
    function saveAt(p, w) {
        if (!w.parent) { say("That folder doesn't exist"); return; }
        if (!w.writable) { say(w.exists ? "That file can't be changed. Use another name." : "You can't save in this folder. Pick another one."); return; }
        if (w.exists) { replacing = p; return; }
        finish([p]);
    }

    // ---- also asked by FileTile ----
    function iconsFor(name, isDir, p) { return FileInfo.iconsFor(name, isDir, p); }
    function kindOf(name, isDir) { return FileInfo.kindOf(name, isDir); }
    function isPicture(name) { return FileInfo.isPicture(name); }
    function human(n) { return FileInfo.human(n); }
    function when(d) { return FileInfo.when(d); }
    function fileUrl(p) { return FileInfo.fileUrl(p); }
    function dropped() {}

    FolderListModel {
        id: folder
        folder: FileInfo.fileUrl(win.path)
        showDirsFirst: true
        showDotAndDotDot: false
        showFiles: !win.wantFolder
        showHidden: win.showHidden
        nameFilters: win.globs
        caseSensitive: false
        sortCaseSensitive: false
        sortField: win.sortBy === "modified" ? FolderListModel.Time : win.sortBy === "size" ? FolderListModel.Size
                 : win.sortBy === "kind" ? FolderListModel.Type : FolderListModel.Name
        sortReversed: win.sortBy === "modified" || win.sortBy === "size"
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            var ctrl = event.modifiers & Qt.ControlModifier, alt = event.modifiers & Qt.AltModifier;
            if (win.replacing !== "" || win.naming) {
                if (event.key === Qt.Key_Escape) { win.replacing = ""; win.naming = false; }
                else if (win.replacing !== "" && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                    // never by the same press that asked, held down or doubled
                    if (!event.isAutoRepeat && Date.now() - win.askedAt > 700) win.finish([win.replacing]);
                }
                else return;
            }
            else if (event.key === Qt.Key_Escape) { if (win.filterOpen) win.filterOpen = false; else if (win.results) win.go(win.path, false); else win.cancel(); }
            else if (ctrl && event.key === Qt.Key_H) win.showHidden = !win.showHidden;
            else if (ctrl && event.key === Qt.Key_F) searchField.forceActiveFocus();
            else if (ctrl && event.key === Qt.Key_L) { nameField.forceActiveFocus(); nameField.selectAll(); }
            else if (ctrl && event.key === Qt.Key_A && win.ask.multiple) { var s = {}; for (var i = 0; i < win.count(); i++) if (win.wantFolder || !win.isDirAt(i)) s[win.pathAt(i)] = true; win.selected = s; win.showName(); }
            else if (event.key === Qt.Key_Tab) { nameField.forceActiveFocus(); nameField.selectAll(); }
            else if (event.key === Qt.Key_Backspace || (alt && event.key === Qt.Key_Left)) win.back();
            else if (alt && event.key === Qt.Key_Up) win.up();
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                var dir = win.anchorIndex >= 0 && win.anchorIndex < win.count() && win.selCount === 1 && win.isDirAt(win.anchorIndex);
                if (dir) win.go(win.pathAt(win.anchorIndex)); else win.accept();
            }
            else if ((event.key === Qt.Key_Right || event.key === Qt.Key_Left) && win.grid) win.step(win.anchorIndex + (event.key === Qt.Key_Right ? 1 : -1), 0);
            else if (event.key === Qt.Key_Down) win.step(win.anchorIndex < 0 ? 0 : win.anchorIndex + (win.grid ? gridView.perRow : 1), 0);
            else if (event.key === Qt.Key_Up) win.step(win.anchorIndex - (win.grid ? gridView.perRow : 1), 0);
            else if (event.key === Qt.Key_Home) win.step(0, 0);
            else if (event.key === Qt.Key_End) win.step(win.count() - 1, 0);
            else if (event.text === "/" || event.text === "~") { nameField.text = event.text; nameField.forceActiveFocus(); }     // typing a path
            else if (!ctrl && !alt && event.text.trim() !== "" && win.jump(event.text.toLowerCase())) {
            } else return;
            event.accepted = true;
        }
    }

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

        // ── places and drives ──
        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 212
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
                    Text { text: "Places"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold; Layout.leftMargin: 8; Layout.topMargin: 4; Layout.bottomMargin: 4 }
                    Repeater {
                        model: FileInfo.places.filter(p => p.name !== "Trash")
                        delegate: SideRow {
                            required property var modelData
                            label: modelData.name
                            icons: modelData.icons
                            on: win.path === modelData.path && !win.results
                            onHit: win.go(modelData.path)
                        }
                    }
                    Text { visible: win.drives.length > 0; text: "Drives"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold; Layout.leftMargin: 8; Layout.topMargin: 12; Layout.bottomMargin: 4 }
                    Repeater {
                        model: win.drives
                        delegate: SideRow {
                            required property var modelData
                            label: modelData.name
                            icons: [modelData.icon, "drive-harddisk"]
                            on: modelData.path !== "" && win.path === modelData.path && modelData.path !== FileInfo.home && !win.results
                            meter: modelData.path !== "" && modelData.size > 0 ? 1 - modelData.free / modelData.size : -1
                            detail: modelData.path === "" ? win.human(modelData.size) + " · click to open" : modelData.size > 0 ? win.human(modelData.free) + " free" : ""
                            onHit: win.openDrive(modelData)
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // what's asked, and by whom
            Row {
                Layout.topMargin: 16
                Layout.leftMargin: 20
                spacing: 10
                Text { text: win.heading; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.DemiBold; elide: Text.ElideRight; width: Math.min(implicitWidth, win.width - 420) }
                Text { visible: win.ask.app !== ""; text: "for " + win.ask.app; textFormat: Text.PlainText; color: Theme.faint; font.family: Theme.font; font.pixelSize: 13; anchors.baseline: parent.children[0].baseline }
            }

            // toolbar
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 58
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 6
                    IconButton { implicitWidth: 36; implicitHeight: 36; facet: "back"; iconSize: 17; tint: Theme.text; opacity: win.backStack.length ? 1 : 0.35; onClicked: win.back() }
                    IconButton { implicitWidth: 36; implicitHeight: 36; facet: "up"; iconSize: 17; tint: Theme.text; opacity: win.path !== "/" ? 1 : 0.35; onClicked: win.up() }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        Layout.leftMargin: 4
                        radius: Theme.cornerR(10, 2)
                        color: Theme.field
                        border.width: 1
                        border.color: Theme.edge
                        clip: true
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.min(10, parent.width - width - 10)
                            spacing: 2
                            Repeater {
                                model: win.results ? [{ label: "Search results in " + win.folderName, path: "" }] : FileInfo.crumbs(win.path)
                                delegate: Row {
                                    id: crumb
                                    required property var modelData
                                    required property int index
                                    readonly property bool here: modelData.path === win.path
                                    spacing: 2
                                    Icon { visible: crumb.index > 0; facet: "chevron-right"; size: 12; tint: Theme.faint; anchors.verticalCenter: parent.verticalCenter }
                                    Rectangle {
                                        width: ct.implicitWidth + 14
                                        height: 28
                                        radius: Theme.cornerR(8, 2)
                                        color: cm.containsMouse && crumb.modelData.path !== "" ? Theme.hover : "transparent"
                                        Text { id: ct; anchors.centerIn: parent; text: crumb.modelData.label; textFormat: Text.PlainText; color: crumb.here ? Theme.text : Theme.dim; font.family: Theme.font; font.pixelSize: 13; font.weight: crumb.here ? Font.DemiBold : Font.Normal }
                                        MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; onClicked: if (crumb.modelData.path !== "") win.go(crumb.modelData.path) }
                                    }
                                }
                            }
                        }
                    }
                    Rectangle {
                        Layout.preferredWidth: 210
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
                            Keys.onEscapePressed: { win.go(win.path, false); keys.forceActiveFocus(); }
                            Text { visible: searchField.text === ""; textFormat: Text.PlainText; text: "Search " + win.folderName; color: Theme.faint; font: searchField.font; width: parent.width; elide: Text.ElideRight }
                        }
                    }
                    IconButton { implicitWidth: 36; implicitHeight: 36; facet: win.grid ? "list" : "grid"; iconSize: 17; tint: Theme.text; onClicked: win.grid = !win.grid }
                    IconButton {
                        visible: win.saving || win.wantFolder
                        implicitWidth: 36; implicitHeight: 36; facet: "newfolder"; iconSize: 17; tint: Theme.text
                        onClicked: win.naming = true
                    }
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.edge }
            }

            // list header (list view)
            Item {
                visible: !win.grid
                Layout.fillWidth: true
                Layout.preferredHeight: 32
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
            }

            // the files
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                MouseArea { anchors.fill: parent; onClicked: { keys.forceActiveFocus(); win.clearSel(); win.filterOpen = false; if (!win.saving) nameField.text = ""; } }
                GridView {
                    id: gridView
                    visible: win.grid
                    anchors.fill: parent
                    anchors.margins: 12
                    readonly property int perRow: Math.max(1, Math.floor(width / 128))
                    cellWidth: Math.floor(width / perRow)
                    cellHeight: 134
                    model: win.results ? win.results : folder
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: FileTile { width: gridView.cellWidth; height: gridView.cellHeight; files: win; gridMode: true }
                }
                ListView {
                    id: listView
                    visible: !win.grid
                    anchors.fill: parent
                    anchors.margins: 12
                    model: win.results ? win.results : folder
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: FileTile { width: listView.width; height: 40; files: win; gridMode: false }
                }
                Text {
                    anchors.centerIn: parent
                    visible: win.count() === 0
                    textFormat: Text.PlainText
                    text: win.searching ? "Searching…" : win.results ? "Nothing called “" + win.query + "” in " + win.folderName
                        : win.wantFolder ? "No folders in here" : win.globs[0] === "*" ? "This folder is empty" : "Nothing here that fits “" + win.ask.filters[win.filterIndex].name + "”"
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 15
                }
            }

            // the app's own extra options
            Flow {
                visible: win.ask.choices.length > 0
                Layout.fillWidth: true
                Layout.leftMargin: 20
                Layout.rightMargin: 20
                Layout.bottomMargin: 10
                spacing: 18
                Repeater {
                    model: win.ask.choices
                    delegate: Row {
                        id: opt
                        required property var modelData
                        readonly property bool tick: modelData.options.length === 0       // no list: yes or no
                        readonly property string value: win.chosen[modelData.id] || ""
                        function set(v) { var c = Object.assign({}, win.chosen); c[modelData.id] = v; win.chosen = c; }
                        spacing: 8
                        Rectangle {
                            visible: opt.tick
                            width: 20; height: 20
                            radius: Theme.cornerR(6, 2)
                            anchors.verticalCenter: parent.verticalCenter
                            color: opt.value === "true" ? Theme.accent : Theme.field
                            border.width: 1
                            border.color: opt.value === "true" ? Theme.accentLight : Theme.edge
                            Icon { visible: opt.value === "true"; anchors.centerIn: parent; facet: "check"; size: 13; tint: "#ffffff" }
                            MouseArea { anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor; onClicked: opt.set(opt.value === "true" ? "false" : "true") }
                        }
                        Text { text: opt.modelData.label; textFormat: Text.PlainText; color: Theme.dim; font.family: Theme.font; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                        Repeater {
                            model: opt.modelData.options
                            delegate: Rectangle {
                                id: way
                                required property var modelData
                                readonly property bool on: opt.value === modelData[0]
                                width: wt.implicitWidth + 22
                                height: 30
                                radius: Theme.cornerR(9, 2)
                                color: on ? Theme.acc(0.3) : wm.containsMouse ? Theme.hover : Theme.field
                                border.width: 1
                                border.color: on ? Theme.lit(0.5) : Theme.edge
                                Text { id: wt; anchors.centerIn: parent; text: way.modelData[1]; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 12 }
                                MouseArea { id: wm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: opt.set(way.modelData[0]) }
                            }
                        }
                    }
                }
            }

            // ── the line of light, the name and the buttons ──
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 74
                Rectangle { anchors.fill: parent; color: Theme.over(0.03) }
                HaloLine { visible: Theme.halo; width: parent.width; y: -1 }
                Rectangle { visible: !Theme.halo; width: parent.width; height: 1; color: Theme.edge }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 20
                    spacing: 10
                    Text { text: win.wantFolder ? "Folder" : "Name"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 13 }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        radius: Theme.cornerR(10, 2)
                        color: Theme.field
                        border.width: 1
                        border.color: nameField.activeFocus ? Theme.acc(0.7) : Theme.edge
                        TextInput {
                            id: nameField
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 14
                            selectByMouse: true
                            selectionColor: Theme.accent
                            clip: true
                            onTextEdited: win.clearSel()
                            onAccepted: win.accept()
                            Keys.onEscapePressed: win.cancel()
                            Keys.onTabPressed: keys.forceActiveFocus()
                            Keys.onDownPressed: { keys.forceActiveFocus(); win.step(0, 0); }
                        }
                        Text {
                            x: 12
                            width: parent.width - 24
                            anchors.verticalCenter: parent.verticalCenter
                            visible: nameField.text === "" && (!nameField.activeFocus || !win.saving)
                            textFormat: Text.PlainText
                            text: win.selCount > 1 ? win.selCount + " selected" : win.saving ? "What to call it" : win.wantFolder ? win.folderName : "Pick a file, or type its name"
                            color: win.selCount > 1 ? Theme.text : Theme.faint
                            font: nameField.font
                            elide: Text.ElideRight
                        }
                    }
                    Rectangle {
                        id: kinds
                        visible: win.ask.filters.length > 0 && !win.wantFolder
                        Layout.preferredWidth: 230
                        Layout.preferredHeight: 40
                        radius: Theme.cornerR(10, 2)
                        color: km.containsMouse || win.filterOpen ? Theme.hover : Theme.field
                        border.width: 1
                        border.color: win.filterOpen ? Theme.acc(0.7) : Theme.edge
                        Text { x: 12; width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter; text: win.filterIndex >= 0 ? win.ask.filters[win.filterIndex].name : ""; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 13; elide: Text.ElideRight }
                        Icon { visible: win.ask.filters.length > 1; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; facet: "chevron-down"; size: 13; tint: Theme.dim }
                        MouseArea { id: km; anchors.fill: parent; hoverEnabled: true; enabled: win.ask.filters.length > 1; cursorShape: Qt.PointingHandCursor; onClicked: win.filterOpen = !win.filterOpen }
                    }
                    FButton { implicitHeight: 40; text: "Cancel"; onClicked: win.cancel() }
                    FButton { implicitHeight: 40; text: win.okLabel; primary: true; onClicked: win.accept() }
                }
                Text {
                    visible: win.note !== ""
                    x: 20
                    y: -height - 12
                    text: win.note
                    textFormat: Text.PlainText
                    color: Theme.warn
                    font.family: Theme.font
                    font.pixelSize: 13
                }
            }
        }
    }

    // ── kinds of file ──
    MouseArea { anchors.fill: parent; visible: win.filterOpen; onClicked: win.filterOpen = false }
    VCard {
        visible: win.filterOpen
        strong: true
        cut: Theme.cutFor(Theme.cornerStyle, true) > 0 ? 9 : 0
        radius: 12
        width: 300
        height: Math.min(kindList.contentHeight + 12, win.height - 140)
        x: win.filterOpen ? Math.min(kinds.mapToItem(win.contentItem, 0, 0).x, win.width - width - 12) : 0
        y: win.height - 74 - height - 4
        ListView {
            id: kindList
            anchors.fill: parent
            anchors.margins: 6
            clip: true
            model: win.ask.filters
            delegate: Rectangle {
                id: kindRow
                required property var modelData
                required property int index
                width: ListView.view.width
                height: 34
                radius: Theme.cornerR(8, 2)
                color: krm.containsMouse ? Theme.acc(0.18) : "transparent"
                Text { x: 12; width: parent.width - 44; anchors.verticalCenter: parent.verticalCenter; text: kindRow.modelData.name; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 13; elide: Text.ElideRight }
                Icon { visible: kindRow.index === win.filterIndex; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; facet: "check"; size: 13; tint: Theme.accentLight }
                MouseArea { id: krm; anchors.fill: parent; hoverEnabled: true; onClicked: win.pickFilter(kindRow.index) }
            }
        }
    }

    // ── "Replace it?" and "New folder" ──
    Rectangle {
        anchors.fill: parent
        visible: win.replacing !== "" || win.naming
        color: Qt.rgba(0.02, 0.03, 0.08, 0.55)
        MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: { win.replacing = ""; win.naming = false; keys.forceActiveFocus(); } }
    }
    VCard {
        id: dlg
        visible: win.replacing !== "" || win.naming
        anchors.centerIn: parent
        width: 440
        height: dlgCol.implicitHeight + 40
        strong: true
        facets: true
        cut: Theme.cutFor(Theme.cornerStyle, false) > 0 ? 14 : 0
        radius: 16
        onVisibleChanged: {
            if (!visible) return;
            if (win.naming) { newName.text = "New folder"; newName.forceActiveFocus(); newName.selectAll(); }
            else keys.forceActiveFocus();
        }
        function ok() {
            if (win.naming) {
                var n = newName.text.trim();
                win.naming = false;
                keys.forceActiveFocus();
                if (n !== "") win.call(["mkdir", win.path, n], r => { if (r && r.ok) win.go(r.path); else win.say(r && r.error ? r.error : "Couldn't make a folder here"); });
            } else win.finish([win.replacing]);
        }
        ColumnLayout {
            id: dlgCol
            x: 20
            y: 20
            width: parent.width - 40
            spacing: 14
            Text { text: win.naming ? "New folder" : "Replace it?"; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
            Text {
                visible: !win.naming
                Layout.fillWidth: true
                text: "“" + win.replacing.substring(win.replacing.lastIndexOf("/") + 1) + "” is already in this folder. Saving replaces it."
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 14
            }
            Rectangle {
                visible: win.naming
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                radius: Theme.cornerR(10, 2)
                color: Theme.field
                border.width: 1
                border.color: Theme.acc(0.6)
                TextInput {
                    id: newName
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 14
                    selectByMouse: true
                    selectionColor: Theme.accent
                    clip: true
                    onAccepted: dlg.ok()
                    Keys.onEscapePressed: { win.naming = false; keys.forceActiveFocus(); }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }
                FButton { text: "Cancel"; onClicked: { win.replacing = ""; win.naming = false; keys.forceActiveFocus(); } }
                FButton { text: win.naming ? "Create" : "Replace"; primary: true; onClicked: dlg.ok() }
            }
        }
    }
}
