import QtQuick
import QtQuick.Shapes
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// 4.1: Big screen (Greg picked it from mock-ups): your Steam games over the whole
// screen, made for a controller. Also your clips and screenshots.
//   Controller: stick or D-pad to choose, A plays, X options, B back, LB/RB tabs.
//   Keyboard: arrows, Enter, O, Esc, Tab. The mouse works too.
// Super+Shift+G, the start menu's "Big screen", or a right-click on the Alloy or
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
    // Alloy (Greg's mock-up): on a wide screen the game you're on fills the left, and all of
    // them are in a plate of metal down the right. Upright and small screens keep the strip.
    readonly property bool wide: width / Math.max(1, height) > 1.7
    readonly property real panelW: wide ? Math.round(Math.min(1180 * s, width * 0.42)) : 0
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
        { label: "Play", facet: "play", run: () => win.play() },
        { label: "Open in Steam", facet: "external", run: () => { win.steam("steam://nav/games/details/"); Ui.bigOpen = false; } },
        { label: "Game settings", facet: "settings", run: () => { win.steam("steam://gameproperties/"); Ui.bigOpen = false; } },
        { label: "Back", facet: "back", run: () => { win.options = false; } }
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
        if (wide && (word === "up" || word === "down")) word = word === "up" ? "left" : "right";       // the list runs down the side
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
        width: win.width - win.panelW
        height: win.height
        source: !win.visible || !win.item ? "" : win.tab === 0 ? win.fileUrl(win.item.hero || win.item.art || "") : win.tab === 2 ? win.fileUrl(win.item.path) : ""
        sourceSize.width: Math.min(3840, win.width)
        fillMode: Image.PreserveAspectCrop
        verticalAlignment: Image.AlignTop
        asynchronous: true
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motionSlow; easing.type: Easing.OutCubic } }
    }
    // just enough shade for the glass to stand out from a bright picture
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0.02, 0.03, 0.06, 0.40) }
            GradientStop { position: 0.22; color: Qt.rgba(0.02, 0.03, 0.06, 0.0) }
            GradientStop { position: 0.50; color: Qt.rgba(0.02, 0.03, 0.06, 0.0) }
            GradientStop { position: 1.0; color: Qt.rgba(0.02, 0.03, 0.06, 0.55) }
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

    // 4.4: the same glass as the rest of Alloy: cut corners, lit edges, your theme and
    // your accent colour. A bar along the top, a card for the game you're on, and the
    // Horizon strip (like the start menu's) with all of them along the bottom.
    readonly property int side: Math.round(28 * s)
    component Card: VCard {
        strong: true
        facets: true
        cut: Theme.cutFor(Theme.cornerStyle, false) > 0 ? Math.round(Theme.cut * 1.2 * win.s) : 0
        radius: Math.round(26 * win.s)
    }
    component Caption: Text {        // the start menu's small capitals
        color: Theme.dim
        textFormat: Text.PlainText
        font.family: Theme.font
        font.pixelSize: 26 * win.s
        font.weight: Font.DemiBold
    }
    component Divider: Rectangle { width: 1; color: Theme.edge }

    // ── the bar along the top ──
    SystemClock { id: clock; precision: SystemClock.Minutes }
    Card {
        id: topBar
        x: win.wide ? win.width - win.panelW : win.side
        y: win.wide ? 0 : win.side
        z: 2
        width: win.wide ? win.panelW : win.width - 2 * win.side
        height: (win.wide ? 116 : 88) * win.s

        FacetLogo { id: mark; x: 34 * win.s; anchors.verticalCenter: parent.verticalCenter; width: 42 * win.s; height: 42 * win.s }
        Divider { id: d1; anchors.left: mark.right; anchors.leftMargin: 30 * win.s; anchors.verticalCenter: parent.verticalCenter; height: 40 * win.s }
        Row {
            anchors.left: d1.right
            anchors.leftMargin: 22 * win.s
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8 * win.s
            Repeater {
                model: win.tabs
                delegate: Rectangle {
                    id: tabName
                    required property string modelData
                    required property int index
                    readonly property bool on: win.tab === index
                    width: tabRow.implicitWidth + 48 * win.s
                    height: 60 * win.s
                    radius: Theme.cornerR(12, 5) * win.s
                    color: on ? Theme.acc(0.18) : tabMouse.containsMouse ? Theme.hover : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                    Row {
                        id: tabRow
                        anchors.centerIn: parent
                        spacing: 14 * win.s
                        Icon { anchors.verticalCenter: parent.verticalCenter; facet: ["controller", "video", "photo"][tabName.index]; size: Math.round(28 * win.s); tint: tabName.on ? Theme.text : Theme.dim }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: tabName.modelData; color: tabName.on ? Theme.text : Theme.dim; font.family: Theme.font; font.pixelSize: 27 * win.s; font.weight: Font.DemiBold }
                    }
                    MouseArea { id: tabMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.tab = tabName.index }
                }
            }
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 26 * win.s
            anchors.verticalCenter: parent.verticalCenter
            spacing: 26 * win.s
            Icon { visible: win.pad; anchors.verticalCenter: parent.verticalCenter; facet: "controller"; size: Math.round(32 * win.s); tint: Theme.good }
            Row {
                visible: Weather.enabled && Weather.has && !win.wide
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10 * win.s
                Icon { anchors.verticalCenter: parent.verticalCenter; facet: Weather.has ? "weather-" + Weather.data.current.icon : "weather-cloudy"; size: Math.round(32 * win.s); tint: Weather.has ? Weather.tintOf(Weather.data.current.icon) : Theme.text }
                Text { anchors.verticalCenter: parent.verticalCenter; text: Weather.has ? Weather.data.current.temp + "°" : ""; color: Theme.text; font.family: Theme.font; font.pixelSize: 26 * win.s; font.weight: Font.DemiBold }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Text { anchors.right: parent.right; text: Qt.formatDateTime(clock.date, Theme.timeFormat); color: Theme.text; font.family: Theme.font; font.pixelSize: 27 * win.s; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
                Text { anchors.right: parent.right; text: Qt.formatDateTime(clock.date, "ddd MMM d"); color: Theme.dim; font.family: Theme.font; font.pixelSize: 18 * win.s }
            }
            IconButton { anchors.verticalCenter: parent.verticalCenter; implicitWidth: 56 * win.s; implicitHeight: 56 * win.s; facet: "close"; iconSize: Math.round(24 * win.s); tint: Theme.text; onClicked: Ui.bigOpen = false }
        }
    }

    // a big button, like the ones in Alloy's windows
    component BigButton: Rectangle {
        id: bb
        property string text: ""
        property string facet: ""
        property bool primary: false
        property bool lit: false
        property bool dark: win.wide        // on the dark plate, whatever the theme
        signal hit()
        implicitWidth: bbRow.implicitWidth + 72 * win.s
        implicitHeight: 78 * win.s
        radius: Theme.cornerR(14, 5) * win.s
        color: primary ? "transparent" : lit ? Theme.accent : dark ? Qt.rgba(1, 1, 1, bbMouse.containsMouse ? 0.20 : 0.12) : bbMouse.containsMouse ? Theme.hover : Theme.field
        border.width: lit ? 2 : primary ? 0 : 1
        border.color: lit ? Theme.accent : dark ? Qt.rgba(1, 1, 1, 0.16) : Theme.edge
        scale: bbMouse.pressed ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: 90 } }
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Rectangle {
            anchors.fill: parent
            visible: bb.primary
            radius: parent.radius
            opacity: bbMouse.containsMouse ? 1 : 0.93
            gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Theme.accent } GradientStop { position: 1; color: Theme.accent2 } }
        }
        Row {
            id: bbRow
            anchors.centerIn: parent
            spacing: 16 * win.s
            Icon { visible: bb.facet !== ""; anchors.verticalCenter: parent.verticalCenter; facet: bb.facet; size: Math.round(30 * win.s); tint: bb.primary || bb.lit || bb.dark ? "#ffffff" : Theme.text}
            Text { anchors.verticalCenter: parent.verticalCenter; text: bb.text; color: bb.primary || bb.lit || bb.dark ? "#ffffff" : Theme.text; font.family: Theme.font; font.pixelSize: 29 * win.s; font.weight: Font.DemiBold }
        }
        MouseArea { id: bbMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bb.hit() }
    }

    // ── the one you're on ──
    Item {
        id: info
        visible: win.item !== null
        x: win.wide ? 0 : win.side
        width: win.wide ? Math.min(win.width - win.panelW - 40 * win.s, 1400 * win.s) : Math.min(win.width - 2 * win.side, 1080 * win.s)
        height: infoCol.implicitHeight + 88 * win.s
        y: win.wide ? win.height - height : win.height - (strip.visible ? 574 * win.s + win.side : 0) - win.side - height
        Card { anchors.fill: parent; visible: !win.wide }
        // the taskbar's dark end, made tall, with the logo's slant
        Shape {
            visible: win.wide
            anchors.fill: parent
            antialiasing: true
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillGradient: LinearGradient {
                    y1: 0
                    y2: info.height
                    GradientStop { position: 0; color: Theme.plateTop }
                    GradientStop { position: 1; color: Theme.plateBottom }
                }
                PathPolyline { path: [Qt.point(0, 0), Qt.point(info.width, 0), Qt.point(info.width - info.height * 0.55, info.height), Qt.point(0, info.height), Qt.point(0, 0)] }
            }
        }
        Column {
            id: infoCol
            x: (win.wide ? 96 : 48) * win.s
            y: 42 * win.s
            width: win.wide ? parent.width - parent.height * 0.55 - 110 * win.s : parent.width - 96 * win.s
            spacing: 20 * win.s
            Caption { color: win.wide ? Theme.plateDim : Theme.dim; text: win.options ? "Options" : win.tab === 0 ? (win.current === 0 && win.item && win.item.when ? "Jump back in" : "Game") : win.tab === 1 ? "Clip" : "Screenshot" }
            Text {
                width: parent.width
                text: win.item ? win.item.name : ""
                textFormat: Text.PlainText
                color: win.wide ? Theme.plateText : Theme.text
                font.family: Theme.font
                font.pixelSize: (win.options ? 44 : win.tab === 0 ? 76 : 46) * win.s
                font.weight: Font.Bold
                font.letterSpacing: -1 * win.s
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 34 * win.s
                maximumLineCount: 1
                elide: Text.ElideRight
            }
            Text {
                visible: !win.options
                width: parent.width
                text: win.about(win.item)
                textFormat: Text.PlainText
                color: win.tab === 0 && win.needsWindows(win.item) ? (win.wide ? "#fbbf24" : Theme.warn) : win.wide ? Theme.plateDim : Theme.dim
                font.family: Theme.font
                font.pixelSize: 28 * win.s
                elide: Text.ElideRight
            }
            Item { width: 1; height: 4 * win.s }
            Row {
                visible: !win.options
                spacing: 18 * win.s
                BigButton { primary: true; facet: win.starting ? "" : win.tab === 2 ? "photo" : "play"; text: win.starting ? "Starting…" : win.tab === 2 ? "Open" : "Play"; onHit: win.play() }
                BigButton {
                    visible: win.tab === 0
                    facet: "more"
                    text: "Options"
                    onHit: win.act("options")
                }
            }
            Repeater {
                model: win.options ? win.choices : []
                delegate: BigButton {
                    required property var modelData
                    required property int index
                    width: infoCol.width
                    implicitHeight: 70 * win.s
                    lit: win.option === index
                    facet: modelData.facet || ""
                    text: modelData.label
                    onHit: { win.option = index; modelData.run(); }
                }
            }
        }
    }

    // ── all of them, in a strip along the bottom like the start menu's ──
    Card {
        id: strip
        visible: win.items.length > 0 || win.wide
        x: win.wide ? win.width - win.panelW : win.side
        width: win.wide ? win.panelW : win.width - 2 * win.side
        height: win.wide ? win.height - topBar.height : 574 * win.s
        y: win.height - height - (win.wide ? 0 : win.side)

        Caption { id: stripName; x: 48 * win.s; y: 30 * win.s; text: ["Your games", "Your clips", "Your screenshots"][win.tab] }
        Caption { anchors.left: stripName.right; anchors.leftMargin: 18 * win.s; y: stripName.y; color: Theme.faint; text: (win.current + 1) + " of " + win.items.length }

        // Alloy: down the side, each with its wide picture
        ListView {
            id: side
            visible: win.wide
            x: 48 * win.s
            y: 82 * win.s
            width: parent.width - 96 * win.s
            height: parent.height - y - 96 * win.s
            clip: true
            spacing: 14 * win.s
            model: win.wide ? win.items : []
            currentIndex: win.current
            highlightMoveDuration: Theme.motionNormal
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: 0
            preferredHighlightEnd: height * 0.7
            boundsBehavior: Flickable.StopAtBounds
            opacity: win.options ? 0.4 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.motionNormal } }
            delegate: Rectangle {
                id: line
                required property var modelData
                required property int index
                readonly property bool on: win.current === index
                width: side.width
                height: 176 * win.s
                radius: Theme.cornerR(10, 3)
                clip: true
                color: on ? Theme.accent : lineMouse.containsMouse ? Theme.hover : Theme.field
                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                Rectangle {
                    id: thumb
                    width: Math.round(height * 1.9)
                    height: parent.height
                    clip: true
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: win.tab === 0 ? Qt.hsla(win.hue(line.modelData), 0.30, 0.22, 1) : Theme.plateTop }
                        GradientStop { position: 1.0; color: win.tab === 0 ? Qt.hsla(win.hue(line.modelData), 0.34, 0.38, 1) : Theme.plateBottom }
                    }
                    Image {
                        anchors.fill: parent
                        source: !win.visible ? "" : win.tab === 0 ? win.fileUrl(line.modelData.art || line.modelData.hero || line.modelData.poster || "") : win.tab === 2 ? win.fileUrl(line.modelData.path) : ""
                        sourceSize.width: 640
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    Icon { anchors.centerIn: parent; visible: win.tab === 1; facet: "video"; size: Math.round(56 * win.s); tint: "#ffffff" }
                }
                Column {
                    anchors.left: thumb.right
                    anchors.leftMargin: 30 * win.s
                    anchors.right: parent.right
                    anchors.rightMargin: 24 * win.s
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6 * win.s
                    Text { width: parent.width; text: line.modelData.name; textFormat: Text.PlainText; color: line.on ? "#ffffff" : Theme.text; font.family: Theme.font; font.pixelSize: 32 * win.s; font.weight: Font.DemiBold; elide: Text.ElideRight }
                    Text { width: parent.width; visible: text !== ""; text: win.needsWindows(line.modelData) ? "Needs Windows" : line.modelData.when || ""; textFormat: Text.PlainText; color: line.on ? Qt.rgba(1, 1, 1, 0.85) : win.needsWindows(line.modelData) ? Theme.warn : Theme.dim; font.family: Theme.font; font.pixelSize: 25 * win.s; elide: Text.ElideRight }
                }
                MouseArea {
                    id: lineMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        win.busyHands();
                        if (win.starting) return;
                        var was = line.on && !win.options;
                        win.options = false;
                        win.current = line.index;
                        if (mouse.button === Qt.RightButton) win.act("options");
                        else if (was) win.play();
                    }
                }
            }
        }
        ListView {
            id: row
            visible: !win.wide
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 2
            anchors.rightMargin: 2
            y: 66 * win.s
            height: 432 * win.s
            clip: true
            orientation: ListView.Horizontal
            spacing: 22 * win.s
            leftMargin: 46 * win.s
            rightMargin: 46 * win.s
            model: win.wide ? [] : win.items
            currentIndex: win.current
            highlightMoveDuration: Theme.motionNormal
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: 46 * win.s
            preferredHighlightEnd: width * 0.72
            boundsBehavior: Flickable.StopAtBounds
            opacity: win.options ? 0.4 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.motionNormal } }
            delegate: Item {
                id: cell
                required property var modelData
                required property int index
                readonly property bool on: win.current === index
                readonly property bool tall: win.tab === 0
                readonly property string pic: tall ? win.fileUrl(modelData.poster || "") : win.tab === 2 ? win.fileUrl(modelData.path) : ""
                width: (tall ? 276 : 610) * win.s
                height: row.height

                Rectangle {
                    id: poster
                    anchors.centerIn: parent
                    width: parent.width
                    height: (cell.tall ? 414 : 344) * win.s
                    scale: cell.on ? 1 : cellMouse.containsMouse ? 0.96 : 0.93
                    Behavior on scale { NumberAnimation { duration: Theme.motionNormal; easing.type: Easing.OutCubic } }
                    radius: Theme.cornerR(12, 4) * win.s
                    clip: true
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: cell.tall ? Qt.hsla(win.hue(cell.modelData), 0.45, 0.20, 1) : Qt.tint(Theme.ink, Theme.acc(0.3)) }
                        GradientStop { position: 1.0; color: cell.tall ? Qt.hsla(win.hue(cell.modelData), 0.60, 0.42, 1) : Qt.tint(Theme.ink, Theme.acc2(0.4)) }
                    }
                    Image {
                        id: art
                        anchors.fill: parent
                        source: win.visible ? cell.pic : ""
                        sourceSize.width: Math.round((cell.tall ? 276 : 610) * win.s)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    Icon { anchors.centerIn: parent; visible: !cell.tall && cell.pic === ""; facet: "video"; size: Math.round(80 * win.s); tint: Qt.rgba(1, 1, 1, 0.8) }
                    // its name over a soft shade, as on the start menu's game cards
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: parent.height * 0.42
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.rgba(0.02, 0.03, 0.08, 0.0) }
                            GradientStop { position: 1.0; color: Qt.rgba(0.02, 0.03, 0.08, 0.90) }
                        }
                    }
                    Column {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 20 * win.s
                        spacing: 3 * win.s
                        Text { width: parent.width; text: cell.modelData.name; textFormat: Text.PlainText; color: "#ffffff"; font.family: Theme.font; font.pixelSize: 24 * win.s; font.weight: Font.DemiBold; elide: Text.ElideRight }
                        Text { width: parent.width; visible: text !== ""; text: cell.modelData.when || ""; textFormat: Text.PlainText; color: win.needsWindows(cell.modelData) ? "#fbbf24" : Qt.rgba(1, 1, 1, 0.72); font.family: Theme.font; font.pixelSize: 18 * win.s; elide: Text.ElideRight }
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: "transparent"
                        border.width: cell.on ? Math.max(2, 4 * win.s) : 1
                        border.color: cell.on ? Theme.accentLight : Theme.edge
                    }
                }
                MouseArea {
                    id: cellMouse
                    anchors.fill: poster
                    hoverEnabled: true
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
        // the wheel goes along the row
        MouseArea {
            anchors.fill: row
            enabled: !win.wide
            acceptedButtons: Qt.NoButton
            onWheel: wheel => win.act(wheel.angleDelta.y > 0 || wheel.angleDelta.x > 0 ? "left" : "right")
        }

        // what the buttons do
        Row {
            x: 48 * win.s
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 24 * win.s
            spacing: 36 * win.s
            Repeater {
                model: win.starting ? [[win.pad ? "B" : "Esc", "Back to the desktop"]]
                     : win.pad ? [["A", win.options ? "Choose" : win.tab === 2 ? "Open" : "Play"]].concat(win.tab === 0 && !win.options ? [["X", "Options"]] : []).concat([["LB RB", "Tabs"], ["B", win.options ? "Back" : "Back to the desktop"]])
                     : [[win.options || win.wide ? "↑ ↓" : "← →", "Choose"], ["Enter", win.options ? "OK" : win.tab === 2 ? "Open" : "Play"]].concat(win.tab === 0 && !win.options ? [["O", "Options"]] : []).concat([["Tab", "Next page"], ["Esc", win.options ? "Back" : "Back to the desktop"]])
                delegate: Row {
                    required property var modelData
                    spacing: 12 * win.s
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(height, keyName.implicitWidth + 20 * win.s)
                        height: 36 * win.s
                        radius: win.pad ? height / 2 : Theme.cornerR(9, 4) * win.s
                        color: Theme.field
                        border.width: 1
                        border.color: Theme.edge
                        Text { id: keyName; anchors.centerIn: parent; text: modelData[0]; color: Theme.text; font.family: Theme.font; font.pixelSize: 20 * win.s; font.weight: Font.DemiBold }
                    }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: modelData[1]; color: Theme.dim; font.family: Theme.font; font.pixelSize: 22 * win.s }
                }
            }
        }
    }

    // ── nothing here yet ──
    Card {
        x: (win.width - win.panelW - width) / 2
        anchors.verticalCenter: parent.verticalCenter
        visible: win.items.length === 0 && (win.tab !== 0 || win.looked)
        width: emptyCol.implicitWidth + 160 * win.s
        height: emptyCol.implicitHeight + 120 * win.s
        Column {
            id: emptyCol
            anchors.centerIn: parent
            spacing: 22 * win.s
            Icon { anchors.horizontalCenter: parent.horizontalCenter; facet: ["controller", "video", "photo"][win.tab]; size: Math.round(76 * win.s); tint: Theme.dim }
            Text {
                horizontalAlignment: Text.AlignHCenter
                text: ["No Steam games found on this PC yet.", "No clips yet. Turn them on in Settings, Gaming.", "No screenshots yet. Press Print Screen to take one."][win.tab]
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 30 * win.s
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: win.pad ? "LB RB for the next page  ·  B for the desktop" : "Tab for the next page  ·  Esc for the desktop"
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 22 * win.s
            }
        }
    }
}
