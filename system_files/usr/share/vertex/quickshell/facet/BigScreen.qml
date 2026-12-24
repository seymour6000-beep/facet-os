import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// 4.1: Big screen (Greg picked it from mock-ups): your Steam games over the whole
// screen, made for a controller. Also your clips and screenshots.
//   Controller: stick or D-pad to choose, A plays, X options, B back, LB/RB tabs.
//   Keyboard: arrows, Enter, O, Esc, Tab. The mouse works too.
// Super+Shift+G, the start menu's "Big screen", or a right-click on the Vertex or
// Steam button. It closes by itself once the game's window is up.
PanelWindow {
    id: win

    property int tab: 0                       // 0 games, 1 clips, 2 screenshots
    readonly property var tabs: ["Games", "Clips", "Screenshots"]
    property var games: []
    property bool looked: false
    property int current: 0
    property bool pad: false                  // a controller is connected
    property bool options: false
    property int option: 0
    property var starting: null               // the game that's starting
    readonly property var items: tab === 0 ? games : tab === 1 ? clipList : shotList
    readonly property var item: current >= 0 && current < items.length ? items[current] : null
    readonly property real s: Math.max(0.6, Math.min(1.6, height / 1440))
    readonly property string home: Quickshell.env("HOME") || "/"

    visible: Ui.bigOpen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: Theme.ink
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "vertex-bigscreen"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onVisibleChanged: {
        options = false;
        starting = null;
        giveUp.stop();
        if (!visible) return;
        tab = 0;
        current = 0;
        if (!gamesProc.running) gamesProc.running = true;
        keys.forceActiveFocus();
        busyHands();
    }
    onTabChanged: { current = 0; options = false; }
    onItemsChanged: if (current >= items.length) current = Math.max(0, items.length - 1)

    function parse(txt) {
        try {
            var v = JSON.parse(txt);
            return Array.isArray(v) ? v.filter(g => g && typeof g.name === "string" && g.name !== "" && /^[0-9]+$/.test(String(g.appid))) : [];
        } catch (e) { return []; }
    }
    function fileUrl(p) { return p && p.charAt(0) === "/" ? "file://" + p.split("/").map(encodeURIComponent).join("/") : ""; }
    function hue(g) { return ((parseInt(g && g.appid, 10) || 0) * 0.618034) % 1; }
    function hours(m) {
        if (!(m > 0)) return "";
        if (m < 60) return m + (m === 1 ? " minute" : " minutes");
        var h = Math.round(m / 60);
        return h + (h === 1 ? " hour" : " hours");
    }
    function needsWindows(g) { return g && g.appid !== undefined && Apps.windowsOnly[String(g.appid)] === true; }
    function about(i) {
        if (!i) return "";
        if (tab !== 0) return i.when || "";
        return [i.when ? "Last played " + (/^(Just|Yesterday)|ago$/.test(i.when) ? i.when.charAt(0).toLowerCase() + i.when.slice(1) : i.when) : "Not played yet",
                hours(i.minutes), needsWindows(i) ? "Needs Windows" : ""].filter(x => x !== "").join(" · ");
    }

    // ── what the buttons do ──
    readonly property var choices: tab !== 0 ? [] : [
        { label: "Play", run: () => win.play() },
        { label: "Open in Steam", run: () => { win.steam("steam://nav/games/details/"); Ui.bigOpen = false; } },
        { label: "Game settings", run: () => { win.steam("steam://gameproperties/"); Ui.bigOpen = false; } },
        { label: "Back", run: () => { win.options = false; } }
    ]
    function steam(verb) { if (item && /^[0-9]+$/.test(String(item.appid))) Ui.run(["facet-open", "steam", verb + item.appid]); }
    function play() {
        if (!item || starting) return;
        options = false;
        if (tab === 1) { Ui.run(["facet-player", item.path]); Ui.bigOpen = false; return; }
        if (tab === 2) { Ui.run(["facet-photos", item.path]); Ui.bigOpen = false; return; }
        steam("steam://rungameid/");
        starting = item;
        giveUp.restart();
    }
    function act(word) {
        busyHands();
        if (word === "pad" || word === "nopad") { pad = word === "pad"; return; }
        if (starting) { if (word === "back") Ui.bigOpen = false; return; }
        if (options) {
            if (word === "up") option = Math.max(0, option - 1);
            else if (word === "down") option = Math.min(choices.length - 1, option + 1);
            else if (word === "ok") choices[option].run();
            else if (word === "back" || word === "options") options = false;
            return;
        }
        if (word === "left") current = Math.max(0, current - 1);
        else if (word === "right") current = Math.max(0, Math.min(items.length - 1, current + 1));
        else if (word === "ok") play();
        else if (word === "options") { if (tab === 0 && item) { option = 0; options = true; } }
        else if (word === "prev") tab = (tab + 2) % 3;
        else if (word === "next") tab = (tab + 1) % 3;
        else if (word === "back") Ui.bigOpen = false;
    }
    // the game's own window is up: get out of its way
    Connections {
        target: Windows
        enabled: win.starting !== null
        function onListChanged() {
            for (var i = 0; i < Windows.list.length; i++)
                if (win.starting && Windows.strip(Windows.list[i].app) === "steam_app_" + win.starting.appid) { Ui.bigOpen = false; return; }
        }
    }
    // (games made for Linux have other window names; Steam may also want to tell you something)
    Timer { id: giveUp; interval: 9000; onTriggered: Ui.bigOpen = false }

    Process {
        id: gamesProc
        command: ["facet-steam-recent", "--all", "--limit", "60"]
        stdout: StdioCollector { onStreamFinished: { win.games = win.parse(text); win.looked = true; } }
    }
    // the controller (it stops when its input closes, so never without this window)
    Process {
        running: win.visible
        command: ["/usr/libexec/facet/gamepad.py"]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => win.act(String(line).trim()) }
    }
    // a controller doesn't count as using the PC: keep the screen on while you do
    property bool active: false
    function busyHands() { active = true; idle.restart(); }
    Timer { id: idle; interval: 600000; onTriggered: win.active = false }
    Loader {
        source: Qt.resolvedUrl("KeepAwake.qml")
        onLoaded: { item.window = win; item.enabled = Qt.binding(() => win.visible && win.active); }
    }

    // ── clips and screenshots ──
    function when(d) {
        var t = new Date(d);
        var now = new Date();
        return t.toDateString() === now.toDateString() ? "Today, " + Qt.formatTime(t, Theme.timeFormat) : Qt.formatDate(t, t.getFullYear() === now.getFullYear() ? "dddd, MMMM d" : "MMMM d, yyyy");
    }
    function listed(m) {
        var out = [];
        for (var i = 0; i < Math.min(60, m.count); i++) {
            var n = m.get(i, "fileName");
            out.push({ name: n.replace(/\.[^.]+$/, ""), path: m.get(i, "filePath"), when: when(m.get(i, "fileModified")) });
        }
        return out;
    }
    property var clipList: []
    property var shotList: []
    FolderListModel {
        id: clips
        folder: win.fileUrl(win.home + "/Videos" + (win.visible ? "/Clips" : ""))      // looked up afresh each time it opens
        nameFilters: ["*.mp4", "*.mkv", "*.webm"]
        showDirs: false
        sortField: FolderListModel.Time
        onStatusChanged: if (win.visible && status === FolderListModel.Ready) win.clipList = win.listed(clips)
        onCountChanged: if (win.visible) win.clipList = win.listed(clips)
    }
    FolderListModel {
        id: shots
        folder: win.fileUrl(win.home + "/Pictures" + (win.visible ? "/Screenshots" : ""))      // looked up afresh each time it opens
        nameFilters: ["*.png", "*.jpg"]
        showDirs: false
        sortField: FolderListModel.Time
        onStatusChanged: if (win.visible && status === FolderListModel.Ready) win.shotList = win.listed(shots)
        onCountChanged: if (win.visible) win.shotList = win.listed(shots)
    }

    // ── the picture behind everything ──
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: win.tab === 0 && win.item ? Qt.hsla(win.hue(win.item), 0.45, 0.10, 1) : Theme.ink }
            GradientStop { position: 1; color: win.tab === 0 && win.item ? Qt.hsla(win.hue(win.item), 0.50, 0.28, 1) : Qt.tint(Theme.ink, Theme.acc2(0.25)) }
        }
    }
    Image {
        id: hero
        anchors.fill: parent
        source: !win.visible || !win.item ? "" : win.tab === 0 ? win.fileUrl(win.item.hero || win.item.art || "") : win.tab === 2 ? win.fileUrl(win.item.path) : ""
        sourceSize.width: Math.min(3840, win.width)
        fillMode: Image.PreserveAspectCrop
        verticalAlignment: Image.AlignTop
        asynchronous: true
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motionSlow; easing.type: Easing.OutCubic } }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.rgba(0.024, 0.035, 0.07, 0.94) }
            GradientStop { position: 0.6; color: Qt.rgba(0.024, 0.035, 0.07, 0.30) }
            GradientStop { position: 1.0; color: Qt.rgba(0.024, 0.035, 0.07, 0.20) }
        }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0.024, 0.035, 0.07, 0.45) }
            GradientStop { position: 0.25; color: Qt.rgba(0.024, 0.035, 0.07, 0.0) }
            GradientStop { position: 0.45; color: Qt.rgba(0.024, 0.035, 0.07, 0.0) }
            GradientStop { position: 1.0; color: Qt.rgba(0.024, 0.035, 0.07, 0.97) }
        }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            var w = { [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down", [Qt.Key_Return]: "ok", [Qt.Key_Enter]: "ok",
                      [Qt.Key_Space]: "ok", [Qt.Key_Escape]: "back", [Qt.Key_Backspace]: "back", [Qt.Key_O]: "options", [Qt.Key_Tab]: "next", [Qt.Key_Backtab]: "prev" }[event.key];
            if (w) { win.act(w); event.accepted = true; }
        }
    }

    // ── top: tabs, controller, clock ──
    Row {
        x: 110 * win.s
        y: 58 * win.s
        spacing: 48 * win.s
        Repeater {
            model: win.tabs
            delegate: Text {
                id: tabName
                required property string modelData
                required property int index
                readonly property bool on: win.tab === index
                text: modelData
                color: on ? Theme.text : tabMouse.containsMouse ? Theme.text : Qt.rgba(1, 1, 1, 0.55)
                font.family: Theme.font
                font.pixelSize: 34 * win.s
                font.weight: Font.DemiBold
                Rectangle {
                    y: parent.height + 8 * win.s
                    width: tabName.on ? parent.width : 0
                    height: 4 * win.s
                    radius: height / 2
                    Behavior on width { NumberAnimation { duration: Theme.motionNormal; easing.type: Easing.OutCubic } }
                    gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Theme.accent } GradientStop { position: 1; color: Theme.accent2 } }
                }
                MouseArea { id: tabMouse; anchors.fill: parent; anchors.margins: -14 * win.s; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.tab = tabName.index }
            }
        }
    }
    SystemClock { id: clock; precision: SystemClock.Minutes }
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 110 * win.s
        y: 58 * win.s
        spacing: 34 * win.s
        Icon { visible: win.pad; anchors.verticalCenter: parent.verticalCenter; facet: "controller"; size: Math.round(40 * win.s); tint: Theme.text }
        Text { anchors.verticalCenter: parent.verticalCenter; text: Qt.formatDateTime(clock.date, Theme.timeFormat); color: Theme.text; font.family: Theme.font; font.pixelSize: 34 * win.s; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
        IconButton { anchors.verticalCenter: parent.verticalCenter; implicitWidth: 52 * win.s; implicitHeight: 52 * win.s; facet: "close"; iconSize: Math.round(24 * win.s); tint: Theme.text; onClicked: Ui.bigOpen = false }
    }

    // a big button
    component BigButton: Rectangle {
        id: bb
        property string text: ""
        property string facet: ""
        property bool primary: false
        property bool lit: false
        signal hit()
        implicitWidth: bbRow.implicitWidth + 100 * win.s
        implicitHeight: 92 * win.s
        radius: Theme.cornerR(16, 5) * win.s
        color: primary ? "transparent" : bbMouse.containsMouse || lit ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.09)
        border.width: lit ? 3 : primary ? 0 : 1
        border.color: lit ? Theme.accentLight : Theme.edge
        scale: bbMouse.pressed ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: 90 } }
        Rectangle {
            anchors.fill: parent
            anchors.margins: bb.lit ? 3 : 0
            visible: bb.primary
            radius: parent.radius
            opacity: bbMouse.containsMouse ? 1 : 0.92
            gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Theme.accent } GradientStop { position: 1; color: Theme.accent2 } }
        }
        Row {
            id: bbRow
            anchors.centerIn: parent
            spacing: 18 * win.s
            Icon { visible: bb.facet !== ""; anchors.verticalCenter: parent.verticalCenter; facet: bb.facet; size: Math.round(36 * win.s); tint: "#ffffff" }
            Text { anchors.verticalCenter: parent.verticalCenter; text: bb.text; color: "#ffffff"; font.family: Theme.font; font.pixelSize: 36 * win.s; font.weight: Font.DemiBold }
        }
        MouseArea { id: bbMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bb.hit() }
    }

    // ── the one you're on ──
    Column {
        visible: win.item !== null && !win.options
        x: 110 * win.s
        y: 230 * win.s
        width: parent.width * 0.6
        spacing: 24 * win.s
        Text {
            width: parent.width
            text: win.item ? win.item.name : ""
            textFormat: Text.PlainText
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: (win.tab === 0 ? 112 : 64) * win.s
            font.weight: Font.Bold
            font.letterSpacing: -1.5 * win.s
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 48 * win.s
            maximumLineCount: 1
            elide: Text.ElideRight
        }
        Text { text: win.about(win.item); textFormat: Text.PlainText; color: win.tab === 0 && win.needsWindows(win.item) ? Theme.warn : Qt.rgba(1, 1, 1, 0.82); font.family: Theme.font; font.pixelSize: 36 * win.s }
        Item { width: 1; height: 8 * win.s }
        Row {
            spacing: 22 * win.s
            BigButton { primary: true; facet: win.starting ? "" : "play"; text: win.starting ? "Starting…" : win.tab === 2 ? "Open" : "Play"; onHit: win.play() }
            BigButton { visible: win.tab === 0; text: "Options"; onHit: win.act("options") }
        }
    }

    // ── options ──
    Column {
        visible: win.options
        x: 110 * win.s
        y: 230 * win.s
        spacing: 18 * win.s
        Text { text: win.item ? win.item.name : ""; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 56 * win.s; font.weight: Font.Bold }
        Item { width: 1; height: 4 }
        Repeater {
            model: win.options ? win.choices : []
            delegate: BigButton {
                required property var modelData
                required property int index
                width: 520 * win.s
                implicitHeight: 82 * win.s
                lit: win.option === index
                text: modelData.label
                onHit: { win.option = index; modelData.run(); }
            }
        }
    }

    // ── the row of posters ──
    ListView {
        id: row
        x: 0
        width: parent.width
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 122 * win.s
        height: 520 * win.s
        orientation: ListView.Horizontal
        spacing: 28 * win.s
        leftMargin: 110 * win.s
        rightMargin: 110 * win.s
        model: win.items
        currentIndex: win.current
        highlightMoveDuration: Theme.motionNormal
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: 110 * win.s
        preferredHighlightEnd: width * 0.72
        boundsBehavior: Flickable.StopAtBounds
        opacity: win.options ? 0.35 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.motionNormal } }
        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            readonly property bool on: win.current === index
            readonly property bool tall: win.tab === 0
            readonly property string pic: tall ? win.fileUrl(modelData.poster || "") : win.tab === 2 ? win.fileUrl(modelData.path) : ""
            width: (tall ? (on ? 340 : 280) : (on ? 640 : 520)) * win.s
            height: row.height
            Behavior on width { NumberAnimation { duration: Theme.motionNormal; easing.type: Easing.OutCubic } }

            Rectangle {      // the glow around the one you're on
                anchors.fill: poster
                anchors.margins: -7 * win.s
                radius: poster.radius + 7 * win.s
                color: Theme.lit(0.22)
                opacity: cell.on ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.motionNormal } }
            }
            Rectangle {
                id: poster
                anchors.bottom: parent.bottom
                width: parent.width
                height: cell.tall ? width * 1.5 : width * 0.56
                radius: Theme.cornerR(14, 5)
                clip: true
                gradient: Gradient {
                    GradientStop { position: 0.0; color: cell.tall ? Qt.hsla(win.hue(cell.modelData), 0.45, 0.20, 1) : Qt.tint(Theme.ink, Theme.acc(0.3)) }
                    GradientStop { position: 1.0; color: cell.tall ? Qt.hsla(win.hue(cell.modelData), 0.60, 0.42, 1) : Qt.tint(Theme.ink, Theme.acc2(0.4)) }
                }
                Image {
                    id: art
                    anchors.fill: parent
                    source: win.visible ? cell.pic : ""
                    sourceSize.width: Math.round((cell.tall ? 340 : 640) * win.s)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                Icon { anchors.centerIn: parent; visible: !cell.tall && cell.pic === ""; facet: "video"; size: Math.round(80 * win.s); tint: Qt.rgba(1, 1, 1, 0.8) }
                // a name on it only when there's no cover to read it from
                Text {
                    visible: art.status !== Image.Ready && cell.tall
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 20 * win.s
                    text: cell.modelData.name
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    color: "#ffffff"
                    font.family: Theme.font
                    font.pixelSize: 28 * win.s
                    font.weight: Font.DemiBold
                }
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: "transparent"
                    border.width: cell.on ? 3 : 1
                    border.color: cell.on ? Theme.accentLight : Theme.edge
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        win.busyHands();
                        if (win.starting) return;
                        var was = cell.on && !win.options;
                        win.options = false;
                        win.current = cell.index;
                        if (mouse.button === Qt.RightButton) win.act("options");
                        else if (was) win.play();
                    }
                }
            }
        }
    }
    // the wheel goes along the row
    MouseArea {
        anchors.fill: row
        acceptedButtons: Qt.NoButton
        onWheel: wheel => win.act(wheel.angleDelta.y > 0 || wheel.angleDelta.x > 0 ? "left" : "right")
    }

    Column {
        anchors.centerIn: parent
        visible: win.items.length === 0 && (win.tab !== 0 || win.looked)
        spacing: 18 * win.s
        Icon { anchors.horizontalCenter: parent.horizontalCenter; facet: ["controller", "video", "photo"][win.tab]; size: Math.round(84 * win.s); tint: Theme.dim }
        Text {
            horizontalAlignment: Text.AlignHCenter
            text: ["No Steam games found on this PC yet.", "No clips yet. Turn them on in Settings, Gaming.", "No screenshots yet. Press Print Screen to take one."][win.tab]
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 34 * win.s
        }
    }

    // ── what the buttons do ──
    Row {
        x: 110 * win.s
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 42 * win.s
        spacing: 44 * win.s
        Repeater {
            model: win.starting ? [[win.pad ? "B" : "Esc", "Back to the desktop"]]
                 : win.pad ? [["A", win.options ? "Choose" : win.tab === 2 ? "Open" : "Play"]].concat(win.tab === 0 && !win.options ? [["X", "Options"]] : []).concat([["LB RB", "Tabs"], ["B", win.options ? "Back" : "Back to the desktop"]])
                 : [[win.options ? "↑ ↓" : "← →", "Choose"], ["Enter", win.options ? "OK" : win.tab === 2 ? "Open" : "Play"]].concat(win.tab === 0 && !win.options ? [["O", "Options"]] : []).concat([["Tab", "Next page"], ["Esc", win.options ? "Back" : "Back to the desktop"]])
            delegate: Row {
                required property var modelData
                spacing: 14 * win.s
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(height, keyName.implicitWidth + 22 * win.s)
                    height: 42 * win.s
                    radius: win.pad ? height / 2 : Theme.cornerR(10, 4)
                    color: Qt.rgba(1, 1, 1, 0.12)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.3)
                    Text { id: keyName; anchors.centerIn: parent; text: modelData[0]; color: Theme.text; font.family: Theme.font; font.pixelSize: 23 * win.s; font.weight: Font.DemiBold }
                }
                Text { anchors.verticalCenter: parent.verticalCenter; text: modelData[1]; color: Qt.rgba(1, 1, 1, 0.75); font.family: Theme.font; font.pixelSize: 27 * win.s }
            }
        }
    }
}
