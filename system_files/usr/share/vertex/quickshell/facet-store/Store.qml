import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Vertex Store (5.3): find, install, open and remove apps from Flathub, in Vertex's look.
// store.py asks Flathub and runs flatpak; this shows it. Installing goes on when you look
// at something else, and closing the window waits for it out of sight.
FloatingWindow {
    id: win

    property string startApp: ""
    readonly property string helper: "/usr/libexec/facet/store.py"
    property string page: "home"             // home / installed / search / a category
    property string appId: ""                // an app's own page, over the list
    property var backStack: []
    property var homeData: null
    property var list: ({ apps: [], more: false })
    property string listOf: ""               // which page (and search) `list` belongs to
    property string asked: ""                // what was searched for (the box may say something newer)
    readonly property string pageKey: page === "search" ? "search:" + asked : page
    property int listPage: 1
    property var info: null                  // the app being shown
    property var mine: []                    // installed: [{ id, name, version, size, scope }]
    property var news: []                    // ids with an update
    property bool checkedNews: false
    property bool newsFailed: false
    property string trouble: ""              // offline / gone
    property int loads: 0
    property int run: 0                      // which question the list on screen answers
    property var jobs: ({})                  // id -> { step, pct }
    property var queue: []                   // [{ id, name, args }]: one at a time
    property var working: null
    property string toast: ""
    property bool toastBad: false
    property var removing: null              // "Remove it?": { id, name }
    property bool withData: false
    property int shot: -1                    // a screenshot, full window

    readonly property var sections: [
        { id: "home", label: "Discover", facet: "star" },
        { id: "installed", label: "Installed", facet: "apps" }]
    readonly property var kinds: [
        { id: "game", label: "Games", facet: "controller" }, { id: "audiovideo", label: "Music & video", facet: "music" }, { id: "graphics", label: "Photos & drawing", facet: "palette" },
        { id: "network", label: "Internet & chat", facet: "internet" }, { id: "office", label: "Office", facet: "write" }, { id: "utility", label: "Tools", facet: "puzzle" },
        { id: "system", label: "System", facet: "chip" }, { id: "education", label: "Learning", facet: "bookmark" }, { id: "development", label: "Making software", facet: "terminal" },
        { id: "science", label: "Science", facet: "activity" }, { id: "healthfitness", label: "Health", facet: "feels" }]
    function kindName(k) { for (var i = 0; i < kinds.length; i++) if (kinds[i].id === k) return kinds[i].label; return ""; }

    title: "Store"
    implicitWidth: 1280
    implicitHeight: 840
    minimumSize: Qt.size(820, 560)
    color: Theme.win2
    readonly property bool busy: working !== null || queue.length > 0
    onVisibleChanged: if (!visible && !busy) Qt.quit()
    onBusyChanged: if (!visible && !busy) Qt.quit()
    // opened again while it's installing out of sight (or behind other windows)
    IpcHandler {
        target: "store"
        function show(app: string): void { win.visible = true; if (app !== "") win.showApp(app); }
    }
    Component.onCompleted: { loadMine(); loadHome(); if (startApp !== "") showApp(startApp); keys.forceActiveFocus(); }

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
                    win.loads--;
                    if (proc.done) proc.done(r);
                    proc.destroy();
                }
            }
        }
    }
    function call(args, done) { loads++; callComp.createObject(win, { command: [helper].concat(args), done: done }).running = true; }
    // an answer, or what went wrong with it
    function good(r) { trouble = !r ? "offline" : r.error ? r.error : ""; return trouble === ""; }

    function loadHome() {
        call(["home"], function (r) {
            if (r && !r.error) win.homeData = r;
            else if (win.page === "home" && win.appId === "" && !win.homeData) win.good(r);
        });
    }
    function loadMine() { call(["installed"], r => { if (Array.isArray(r)) win.mine = r; }); }
    function loadNews() { call(["updates"], r => { win.checkedNews = true; win.newsFailed = !Array.isArray(r); if (Array.isArray(r)) win.news = r; }); }
    function has(i) { return mine.some(a => a.id === i); }

    function remember() { backStack = backStack.concat([{ page: page, app: appId, q: asked }]).slice(-30); }
    function go(p) {
        if (p === page && appId === "" && p !== "search") return;
        remember();
        show(p);
    }
    function show(p) {
        page = p;
        run++;                       // an answer still on its way was for the page you left
        appId = "";
        info = null;
        trouble = "";
        scroll.contentY = 0;
        if (p === "home") { if (!homeData) loadHome(); return; }
        if (p === "installed") { loadMine(); loadNews(); return; }
        listAgain();
    }
    function listAgain() {
        if (listOf === pageKey) return;
        list = { apps: [], more: false };
        listOf = pageKey;
        listPage = 1;
        fetch();
    }
    // the next part of a long list, when its end is on screen
    function maybeMore() {
        if (visible && appId === "" && kindName(page) !== "" && list.more && loads === 0 && trouble === "" && scroll.contentY + scroll.height > scroll.contentHeight - 300) { listPage++; fetch(); }
    }
    onLoadsChanged: if (loads === 0) Qt.callLater(maybeMore)
    function fetch() {
        var mineRun = ++run, first = listPage === 1;
        call(page === "search" ? ["search", asked] : ["category", page, String(listPage)], function (r) {
            if (mineRun !== win.run || win.appId !== "" && !(r && r.apps)) return;
            if (!win.good(r)) { win.listOf = ""; return; }
            var known = first ? [] : win.list.apps;
            var ids = {};
            for (var i = 0; i < known.length; i++) ids[known[i].id] = true;
            win.list = { apps: known.concat(r.apps.filter(a => !ids[a.id])), more: r.more };
        });
    }
    function find(t) {
        if (t.trim() === "") return;
        if (page !== "search" || appId !== "") remember();
        asked = t.trim();
        show("search");
    }
    function showApp(i) {
        if (i === appId) return;
        if (homeData !== null || appId !== "" || page !== "home") remember();
        appId = i;
        openApp(i);
    }
    function openApp(i) {
        info = null;
        trouble = "";
        shot = -1;
        appScroll.contentY = 0;
        call(["app", i], r => { if (i === win.appId && win.good(r)) win.info = r; });
    }
    function back() {
        if (shot >= 0) { shot = -1; return; }
        if (backStack.length === 0) { if (appId !== "") { appId = ""; info = null; trouble = ""; } return; }
        var b = backStack.slice();
        var to = b.pop();
        backStack = b;
        var same = to.page === page && (to.page !== "search" || to.q === asked);
        if (to.page === "search") { search.text = to.q; asked = to.q; }
        if (to.app !== "") { page = to.page; run++; appId = to.app; openApp(to.app); }
        else if (same && appId !== "") { appId = ""; info = null; trouble = ""; if (kindName(page) !== "" || page === "search") listAgain(); }          // the list is still there, where you left it
        else show(to.page);
    }

    // ---- installing, updating, removing: one after the other ----
    Process {
        id: worker
        stdout: SplitParser {
            onRead: line => {
                var r = null;
                try { r = JSON.parse(line); } catch (e) { return; }
                if (r.done) win.finished(r);
                else if (win.working) win.setJob(win.working.id, { step: r.step, pct: r.pct });
            }
        }
        onExited: if (win.working) win.finished({ ok: false, error: "That didn't work. Try again in a few minutes." })
    }
    function setJob(i, j) { var n = Object.assign({}, jobs); if (j) n[i] = j; else delete n[i]; jobs = n; }
    function add(i, name, args, step) {
        if (jobs[i]) return;
        setJob(i, { step: queue.length > 0 || working ? "Waiting" : step, pct: 0 });
        queue = queue.concat([{ id: i, name: name, args: args, step: step }]);
        next();
    }
    function next() {
        if (working || worker.running || queue.length === 0) return;
        var q = queue.slice();
        var j = q.shift();
        working = j;
        queue = q;
        setJob(j.id, { step: j.step, pct: 0 });
        worker.command = [helper].concat(j.args);
        worker.running = true;
    }
    Timer { id: nextSoon; interval: 200; repeat: true; running: win.working === null && win.queue.length > 0; onTriggered: win.next() }
    function finished(r) {
        var j = working;
        if (!j) return;
        var what = j.args[0];
        setJob(j.id, null);
        // straight away; what flatpak says follows
        if (r.ok && what === "install" && !has(j.id)) mine = mine.concat([{ id: j.id, name: j.name, version: "", size: "", scope: "system" }]);
        if (r.ok && what === "remove") mine = mine.filter(a => a.id !== j.id);
        news = r.ok && what !== "install" ? (j.id === "all" ? [] : news.filter(i => i !== j.id)) : news;
        say(r.ok ? (what === "install" ? j.name + " is installed" : what === "remove" ? j.name + " is removed" : j.id === "all" ? "Your apps are up to date" : j.name + " is up to date") : j.name + ": " + r.error, !r.ok);
        if (!visible && r.ok && what === "install") Quickshell.execDetached(["notify-send", "-a", "Store", "-i", j.id, j.name + " is installed", "Find it in Start."]);
        else if (!visible && !r.ok) Quickshell.execDetached(["notify-send", "-a", "Store", j.name, r.error]);
        loadMine();
        working = null;
        next();
    }
    function install(a) { add(a.id, a.name, ["install", a.id], "Installing"); }
    function update(a) { add(a.id, a.name, ["update", a.id], "Updating"); }
    function updateAll() { add("all", "Your apps", ["update", "all"], "Updating"); }
    function remove() { var a = removing; removing = null; add(a.id, a.name, withData ? ["remove", a.id, "data"] : ["remove", a.id], "Removing"); }
    function askRemove(a) { withData = false; removing = { id: a.id, name: a.name }; keys.forceActiveFocus(); }
    function launch(i) { Quickshell.execDetached(["flatpak", "run", i]); }
    function say(t, bad) { toast = t; toastBad = bad === true; toastTimer.interval = bad ? 12000 : 5000; toastTimer.restart(); }
    Timer { id: toastTimer; onTriggered: win.toast = "" }
    function human(n) { return n >= 1e9 ? (n / 1e9).toFixed(1) + " GB" : Math.max(1, Math.round(n / 1e6)) + " MB"; }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) { if (win.removing) win.removing = null; else if (win.shot >= 0) win.shot = -1; else if (win.appId !== "") win.back(); }
            else if (win.removing) { if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) win.remove(); else return; }
            else if (win.shot >= 0 && (event.key === Qt.Key_Right || event.key === Qt.Key_Left)) win.shot = Math.max(0, Math.min(win.info.shots.length - 1, win.shot + (event.key === Qt.Key_Right ? 1 : -1)));
            else if (event.key === Qt.Key_F && event.modifiers & Qt.ControlModifier) { search.forceActiveFocus(); search.selectAll(); }
            else if (event.key === Qt.Key_Backspace || (event.modifiers & Qt.AltModifier && event.key === Qt.Key_Left)) win.back();
            else if (event.text.trim() !== "" && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) { search.text = event.text; search.forceActiveFocus(); }       // just start typing
            else return;
            event.accepted = true;
        }
    }
    Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: Theme.win } GradientStop { position: 1; color: Theme.win2 } } }

    component Heading: Text { Layout.fillWidth: true; Layout.topMargin: 10; color: Theme.text; font.family: Theme.font; font.pixelSize: 19; font.weight: Font.DemiBold }
    component Fact: Column {
        property string label: ""
        property string value: ""
        visible: value !== ""
        spacing: 3
        Text { text: parent.label; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12 }
        Text { text: parent.value; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 14 }
    }
    component SideItem: Rectangle {
        id: si
        property string label: ""
        property string facet: ""
        property bool on: false
        property int badge: 0
        signal hit()
        Layout.fillWidth: true
        implicitHeight: 38
        radius: Theme.cornerR(10, 2)
        color: on ? Theme.acc(0.2) : sm.containsMouse ? Theme.hover : "transparent"
        border.width: on ? 1 : 0
        border.color: Theme.lit(0.4)
        Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; facet: si.facet; size: 17; tint: si.on ? Theme.accentLight : Theme.dim }
        Text { x: 40; anchors.verticalCenter: parent.verticalCenter; text: si.label; color: Theme.text; font.family: Theme.font; font.pixelSize: 13; font.weight: si.on ? Font.DemiBold : Font.Normal }
        Rectangle { visible: si.badge > 0; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; width: Math.max(20, bt.implicitWidth + 12); height: 20; radius: 10; color: Theme.accent; Text { id: bt; anchors.centerIn: parent; text: si.badge; color: "#ffffff"; font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold } }
        MouseArea { id: sm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: si.hit() }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ── sidebar ──
        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 220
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
                        Layout.topMargin: 6
                        Layout.bottomMargin: 14
                        Layout.leftMargin: 6
                        spacing: 10
                        Icon { names: ["software-store"]; size: 26; anchors.verticalCenter: parent.verticalCenter }
                        Text { text: "Store"; color: Theme.text; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                    }
                    Repeater {
                        model: win.sections
                        delegate: SideItem { required property var modelData; label: modelData.label; facet: modelData.facet; on: win.page === modelData.id; badge: modelData.id === "installed" ? win.news.length : 0; onHit: win.go(modelData.id) }
                    }
                    Text { text: "Kinds of app"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold; Layout.leftMargin: 8; Layout.topMargin: 14; Layout.bottomMargin: 4 }
                    Repeater {
                        model: win.kinds
                        delegate: SideItem { required property var modelData; label: modelData.label; facet: modelData.facet; on: win.page === modelData.id; onHit: win.go(modelData.id) }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // ── top: back and search ──
            RowLayout {
                Layout.fillWidth: true
                Layout.margins: 14
                spacing: 10
                IconButton { implicitWidth: 38; implicitHeight: 38; facet: "back"; iconSize: 17; tint: Theme.text; opacity: win.backStack.length || win.appId !== "" ? 1 : 0.35; onClicked: win.back() }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 40
                    radius: Theme.cornerR(11, 2)
                    color: Theme.field
                    border.width: 1
                    border.color: search.activeFocus ? Theme.acc(0.7) : Theme.edge
                    Icon { x: 14; anchors.verticalCenter: parent.verticalCenter; facet: "search"; size: 16; tint: Theme.dim }
                    TextInput {
                        id: search
                        x: 42
                        width: parent.width - 56
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 14
                        clip: true
                        selectByMouse: true
                        selectionColor: Theme.accent
                        onTextEdited: if (text.trim().length > 1) typing.restart()
                        onAccepted: { typing.stop(); win.find(text); }
                        Keys.onEscapePressed: { text = ""; keys.forceActiveFocus(); }
                        Text { visible: search.text === ""; text: "Search thousands of apps"; color: Theme.faint; font: search.font }
                    }
                    Timer { id: typing; interval: 450; onTriggered: win.find(search.text) }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                // ── lists ──
                Flickable {
                    id: scroll
                    anchors.fill: parent
                    visible: win.appId === ""
                    contentHeight: lists.implicitHeight + 40
                    boundsBehavior: Flickable.StopAtBounds
                    onContentYChanged: win.maybeMore()
                    onHeightChanged: Qt.callLater(win.maybeMore)
                    onContentHeightChanged: Qt.callLater(win.maybeMore)
                    ColumnLayout {
                        id: lists
                        x: 20
                        y: 4
                        width: parent.width - 40
                        spacing: 14

                        // app of the day
                        Rectangle {
                            id: hero
                            readonly property var a: win.homeData ? win.homeData.pick : null
                            visible: win.page === "home" && a !== null && a !== undefined
                            Layout.fillWidth: true
                            implicitHeight: 250
                            radius: Theme.cornerR(18, 3)
                            color: Theme.field
                            border.width: 1
                            border.color: heroMouse.containsMouse ? Theme.lit(0.5) : Theme.edge
                            clip: true
                            Image {
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.topMargin: 26
                                anchors.rightMargin: 26
                                width: Math.min(parent.width * 0.5, 480)
                                height: parent.height
                                source: hero.a ? hero.a.shot : ""
                                sourceSize.width: 960
                                fillMode: Image.PreserveAspectCrop
                                verticalAlignment: Image.AlignTop
                                asynchronous: true
                                smooth: true
                            }
                            Rectangle { anchors.fill: parent; anchors.margins: 1; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0.45; color: "transparent" } GradientStop { position: 1; color: Theme.acc(0.10) } } }
                            HaloLine { visible: Theme.halo; width: parent.width }
                            Column {
                                x: 30
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width * 0.42
                                spacing: 10
                                Text { text: "App of the day"; color: Theme.accentLight; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold }
                                Row {
                                    spacing: 16
                                    StoreIcon { size: 72; source: hero.a ? hero.a.icon : "" }
                                    Text { anchors.verticalCenter: parent.verticalCenter; width: hero.width * 0.42 - 88; text: hero.a ? hero.a.name : ""; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 26; font.weight: Font.DemiBold; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
                                }
                                Text { width: parent.width; text: hero.a ? hero.a.summary : ""; textFormat: Text.PlainText; color: Theme.dim; font.family: Theme.font; font.pixelSize: 15; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight }
                            }
                            MouseArea { id: heroMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.showApp(hero.a.id) }
                        }
                        Repeater {
                            model: win.page === "home" && win.homeData ? [["Popular", win.homeData.popular], ["On the way up", win.homeData.trending], ["New", win.homeData.fresh]] : []
                            delegate: ColumnLayout {
                                id: rowBox
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 12
                                Heading { text: rowBox.modelData[0] }
                                CardGrid { id: rowGrid; store: win; apps: rowBox.modelData[1].slice(0, Math.max(3, columns * 3)) }
                            }
                        }

                        // what you have
                        ColumnLayout {
                            visible: win.page === "installed"
                            Layout.fillWidth: true
                            spacing: 10
                            RowLayout {
                                Layout.fillWidth: true
                                Heading { text: "Installed" }
                                Text { text: !win.checkedNews ? "Looking for updates…" : win.newsFailed ? "Couldn't check for updates" : win.news.length === 0 ? "Everything is up to date" : ""; color: Theme.dim; font.family: Theme.font; font.pixelSize: 13 }
                                FButton { visible: win.news.length > 0 && !win.jobs.all; text: win.news.length === 1 ? "Update 1 app" : "Update " + win.news.length + " apps"; primary: true; onClicked: win.updateAll() }
                                Text { visible: win.jobs.all !== undefined; text: win.jobs.all ? win.jobs.all.step + "… " + win.jobs.all.pct + "%" : ""; color: Theme.accentLight; font.family: Theme.font; font.pixelSize: 13 }
                            }
                            Text { Layout.fillWidth: true; text: "Apps from the Store. They also update by themselves. Steam, Chrome and Vertex's own apps may not be in this list."; wrapMode: Text.Wrap; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12 }
                            Repeater {
                                model: win.page === "installed" ? win.mine : []
                                delegate: Rectangle {
                                    id: own
                                    required property var modelData
                                    readonly property var job: win.jobs[modelData.id] || null
                                    Layout.fillWidth: true
                                    implicitHeight: 64
                                    radius: Theme.cornerR(12, 2)
                                    color: ownMouse.containsMouse ? Theme.hover : Theme.field
                                    border.width: 1
                                    border.color: Theme.edge
                                    clip: true
                                    MouseArea { id: ownMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.showApp(own.modelData.id) }
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 14
                                        spacing: 14
                                        Icon { names: [own.modelData.id, "application-x-executable"]; size: 38 }
                                        Column {
                                            Layout.fillWidth: true
                                            spacing: 3
                                            Text { width: parent.width; text: own.modelData.name; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold; elide: Text.ElideRight }
                                            Text { width: parent.width; text: own.job ? own.job.step + "… " + own.job.pct + "%" : [own.modelData.version, own.modelData.size, win.news.indexOf(own.modelData.id) >= 0 ? "update ready" : ""].filter(x => x !== "").join(" · "); textFormat: Text.PlainText; color: own.job ? Theme.accentLight : Theme.dim; font.family: Theme.font; font.pixelSize: 12; elide: Text.ElideRight }
                                        }
                                        FButton { visible: own.job === null && win.news.indexOf(own.modelData.id) >= 0; text: "Update"; primary: true; onClicked: win.update(own.modelData) }
                                        FButton { visible: own.job === null; text: "Open"; onClicked: win.launch(own.modelData.id) }
                                        FButton { visible: own.job === null; text: "Remove"; onClicked: win.askRemove(own.modelData) }
                                    }
                                    HaloLine { visible: own.job !== null; anchors.bottom: parent.bottom; width: own.job ? parent.width * own.job.pct / 100 : 0; t1: own.job ? own.job.pct / 100 : 1 }
                                }
                            }
                            Text { visible: win.mine.length === 0 && win.loads === 0; text: "Nothing yet. Have a look around Discover."; color: Theme.faint; font.family: Theme.font; font.pixelSize: 15 }
                        }

                        // a kind of app, or what you searched for
                        ColumnLayout {
                            visible: win.page !== "home" && win.page !== "installed"
                            Layout.fillWidth: true
                            spacing: 12
                            Heading { text: win.page === "search" ? "Results for “" + win.asked + "”" : win.kindName(win.page); textFormat: Text.PlainText; elide: Text.ElideRight }
                            CardGrid { store: win; apps: win.list.apps }
                            Text { visible: win.list.apps.length === 0 && win.loads === 0 && win.trouble === ""; text: "Nothing found. Try another word, or fewer of them."; color: Theme.faint; font.family: Theme.font; font.pixelSize: 15 }
                        }
                    }
                }

                // ── one app ──
                Flickable {
                    id: appScroll
                    anchors.fill: parent
                    visible: win.appId !== "" && win.info !== null
                    contentHeight: about.implicitHeight + 48
                    boundsBehavior: Flickable.StopAtBounds
                    readonly property var a: win.info || { id: "", name: "", summary: "", icon: "", dev: "", verified: false, text: "", shots: [], version: "", updated: "", news: "", download: 0, size: 0, free: false, license: "", homepage: "", can: [], ended: false, addon: false }
                    readonly property var job: win.jobs[a.id] || null
                    readonly property bool have: win.has(a.id)
                    ColumnLayout {
                        id: about
                        x: 24
                        y: 8
                        width: parent.width - 48
                        spacing: 20
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 22
                            StoreIcon { size: 112; source: appScroll.a.icon }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 5
                                Text { Layout.fillWidth: true; text: appScroll.a.name; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 28; font.weight: Font.DemiBold; elide: Text.ElideRight }
                                Text { Layout.fillWidth: true; text: appScroll.a.summary; textFormat: Text.PlainText; color: Theme.dim; font.family: Theme.font; font.pixelSize: 15; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
                                Row {
                                    spacing: 7
                                    Text { text: appScroll.a.dev !== "" ? "By " + appScroll.a.dev : ""; textFormat: Text.PlainText; color: Theme.faint; font.family: Theme.font; font.pixelSize: 13 }
                                    Icon { visible: appScroll.a.verified; facet: "shield-ok"; size: 15; tint: Theme.good }
                                    Text { visible: appScroll.a.verified; text: "Checked: made by them"; color: Theme.good; font.family: Theme.font; font.pixelSize: 13 }
                                }
                            }
                            ColumnLayout {
                                spacing: 8
                                FButton {
                                    Layout.preferredWidth: 170
                                    visible: !appScroll.have && !appScroll.job && !appScroll.a.addon
                                    implicitHeight: 46
                                    primary: true
                                    text: "Install"
                                    onClicked: win.install(appScroll.a)
                                }
                                FButton { Layout.preferredWidth: 170; visible: appScroll.have && !appScroll.job; implicitHeight: 46; primary: true; text: "Open"; onClicked: win.launch(appScroll.a.id) }
                                FButton { Layout.preferredWidth: 170; visible: appScroll.have && !appScroll.job; text: "Remove"; onClicked: win.askRemove(appScroll.a) }
                                // how far it is
                                Item {
                                    visible: appScroll.job !== null
                                    Layout.preferredWidth: 170
                                    Layout.preferredHeight: 46
                                    Text { anchors.horizontalCenter: parent.horizontalCenter; y: 6; text: appScroll.job ? appScroll.job.step + "… " + (appScroll.job.step === "Waiting" ? "" : appScroll.job.pct + "%") : ""; color: Theme.text; font.family: Theme.font; font.pixelSize: 14 }
                                    Rectangle { y: 34; width: parent.width; height: 2; color: Theme.over(0.1) }
                                    HaloLine { y: 34; width: appScroll.job ? parent.width * appScroll.job.pct / 100 : 0; t1: appScroll.job ? appScroll.job.pct / 100 : 1 }
                                }
                            }
                        }
                        Text { visible: appScroll.a.ended; Layout.fillWidth: true; text: "The people who made this app have stopped updating it."; color: Theme.warn; font.family: Theme.font; font.pixelSize: 14; wrapMode: Text.Wrap }

                        ListView {
                            visible: appScroll.a.shots.length > 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: 300
                            orientation: ListView.Horizontal
                            spacing: 14
                            clip: true
                            model: appScroll.a.shots
                            boundsBehavior: Flickable.StopAtBounds
                            delegate: Rectangle {
                                id: sh
                                required property var modelData
                                required property int index
                                height: 300
                                width: Math.round(300 * Math.max(0.5, Math.min(2.2, modelData.w / Math.max(1, modelData.h))))
                                radius: Theme.cornerR(12, 2)
                                color: Theme.field
                                border.width: 1
                                border.color: shMouse.containsMouse ? Theme.lit(0.5) : Theme.edge
                                Image { anchors.fill: parent; anchors.margins: 1; source: sh.modelData.small; fillMode: Image.PreserveAspectFit; asynchronous: true; smooth: true }
                                MouseArea { id: shMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { win.shot = sh.index; keys.forceActiveFocus(); } }
                            }
                        }

                        Flow {
                            Layout.fillWidth: true
                            spacing: 34
                            Fact { label: "Download"; value: appScroll.a.download > 0 ? win.human(appScroll.a.download) : "" }
                            Fact { label: "On the drive"; value: appScroll.a.size > 0 ? win.human(appScroll.a.size) : "" }
                            Fact { label: "Version"; value: appScroll.a.version }
                            Fact { label: "Updated"; value: appScroll.a.updated }
                            Fact { label: "Licence"; value: appScroll.a.free ? "Free and open" : appScroll.a.license !== "" ? "Owned by its maker" : "" }
                            Fact { label: "What it can do"; value: appScroll.a.can.join(" · ") }
                        }
                        Text { Layout.fillWidth: true; Layout.maximumWidth: 860; text: appScroll.a.text; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 15; lineHeight: 1.35; wrapMode: Text.Wrap }
                        ColumnLayout {
                            visible: appScroll.a.news !== ""
                            Layout.fillWidth: true
                            spacing: 8
                            Heading { text: "What's new" + (appScroll.a.version !== "" ? " in " + appScroll.a.version : ""); textFormat: Text.PlainText; font.pixelSize: 16 }
                            Text { Layout.fillWidth: true; Layout.maximumWidth: 860; text: appScroll.a.news; textFormat: Text.PlainText; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14; lineHeight: 1.3; wrapMode: Text.Wrap }
                        }
                        FButton { visible: appScroll.a.homepage !== ""; text: "Its website"; onClicked: Quickshell.execDetached(["xdg-open", appScroll.a.homepage]) }
                    }
                }

                // ── loading, or no internet ──
                Column {
                    anchors.centerIn: parent
                    spacing: 14
                    visible: win.trouble !== "" && !(win.page === "installed" && win.appId === "") || win.loads > 0 && (win.appId !== "" ? win.info === null : win.page === "home" ? win.homeData === null : win.page !== "installed" && win.list.apps.length === 0)
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: win.trouble === "gone" ? "This app isn't on Flathub any more" : win.trouble !== "" ? "Can't reach the store" : "Loading…"
                        color: win.trouble !== "" ? Theme.text : Theme.faint
                        font.family: Theme.font
                        font.pixelSize: win.trouble !== "" ? 19 : 15
                        font.weight: win.trouble !== "" ? Font.DemiBold : Font.Normal
                    }
                    Text { visible: win.trouble === "offline"; anchors.horizontalCenter: parent.horizontalCenter; text: "Check that the PC is online, then try again."; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
                    FButton { visible: win.trouble === "offline"; anchors.horizontalCenter: parent.horizontalCenter; text: "Try again"; primary: true; onClicked: if (win.appId !== "") win.openApp(win.appId); else if (win.page === "home") win.loadHome(); else { win.trouble = ""; win.listOf = ""; win.listAgain(); } }
                }
            }
        }
    }

    // ── a message at the bottom ──
    VCard {
        visible: win.toast !== ""
        strong: true
        cut: Theme.cutFor(Theme.cornerStyle, true) > 0 ? 9 : 0
        radius: 12
        width: Math.min(win.width - 80, toastText.implicitWidth + 48)
        height: 46
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        Text { id: toastText; anchors.centerIn: parent; width: Math.min(implicitWidth, win.width - 120); text: win.toast; textFormat: Text.PlainText; elide: Text.ElideRight; color: win.toastBad ? Theme.warn : Theme.text; font.family: Theme.font; font.pixelSize: 14 }
        MouseArea { anchors.fill: parent; onClicked: win.toast = "" }
    }

    // ── a screenshot, big ──
    Rectangle {
        anchors.fill: parent
        visible: win.shot >= 0 && win.info !== null
        color: Qt.rgba(0.01, 0.015, 0.04, 0.92)
        MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: win.shot = -1 }
        Image { anchors.fill: parent; anchors.margins: 50; source: parent.visible && win.info.shots[win.shot] ? win.info.shots[win.shot].big : ""; fillMode: Image.PreserveAspectFit; asynchronous: true; smooth: true }
        IconButton { visible: win.shot > 0; anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter; implicitWidth: 40; implicitHeight: 40; facet: "back"; iconSize: 18; tint: "#ffffff"; onClicked: win.shot-- }
        IconButton { visible: win.info !== null && win.shot < win.info.shots.length - 1; anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; implicitWidth: 40; implicitHeight: 40; facet: "next"; iconSize: 18; tint: "#ffffff"; onClicked: win.shot++ }
    }

    // ── "Remove it?" ──
    Rectangle {
        anchors.fill: parent
        visible: win.removing !== null
        color: Qt.rgba(0.02, 0.03, 0.08, 0.55)
        MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: win.removing = null }
    }
    VCard {
        visible: win.removing !== null
        anchors.centerIn: parent
        width: 440
        height: rem.implicitHeight + 40
        strong: true
        facets: true
        cut: Theme.cutFor(Theme.cornerStyle, false) > 0 ? 14 : 0
        radius: 16
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            id: rem
            x: 20
            y: 20
            width: parent.width - 40
            spacing: 16
            Text { Layout.fillWidth: true; text: win.removing ? "Remove " + win.removing.name + "?" : ""; textFormat: Text.PlainText; elide: Text.ElideRight; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Rectangle {
                    implicitWidth: 22; implicitHeight: 22
                    radius: Theme.cornerR(6, 2)
                    color: win.withData ? Theme.accent : Theme.field
                    border.width: 1
                    border.color: win.withData ? Theme.accentLight : Theme.edge
                    Icon { visible: win.withData; anchors.centerIn: parent; facet: "check"; size: 14; tint: "#ffffff" }
                    MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: win.withData = !win.withData }
                }
                Text { Layout.fillWidth: true; text: "Also delete its settings and saved data. This can't be undone."; wrapMode: Text.Wrap; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14; MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.withData = !win.withData } }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }
                FButton { text: "Cancel"; onClicked: win.removing = null }
                FButton { text: "Remove"; primary: true; onClicked: win.remove() }
            }
        }
    }
}
