import QtQuick
import QtQuick.Shapes
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// 4.1: Big screen (Greg picked it from mock-ups, and its Sunholm look on Jan 1): your Steam games over the whole
// screen, made for a controller. Also your clips and screenshots.
//   Controller: stick or D-pad to choose, A plays, X options, B back, LB/RB tabs.
//   Keyboard: arrows, Enter, O, Esc, Tab. The mouse works too.
// Super+Shift+G, the start menu's "Big screen", or a right-click on the Start or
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
    // Sunholm (Far Sun, Jan 1): the game you're on fills the sky. The line of light runs under it
    // with the time in its curve, and all your games stand in a row below.
    readonly property real lineY: Math.round(height - Math.max(520 * s, height * (height > width ? 0.34 : 0.385)))
    readonly property real edgeX: Math.round(Math.max(36, 92 * s))
    readonly property real s: Math.max(0.55, Math.min(1.6, height / 1440, width / 1700))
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
                hours(i.minutes), needsWindows(i) ? "Needs Windows" : ""].filter(x => x !== "").join(", ");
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
            if (word === "up" || word === "left") option = Math.max(0, option - 1);
            else if (word === "down" || word === "right") option = Math.min(choices.length - 1, option + 1);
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
    FolderList {
        id: clips
        folder: win.fileUrl(win.home + "/Videos" + (win.visible ? "/Clips" : ""))      // looked up afresh each time it opens
        only: ["*.mp4", "*.mkv", "*.webm"]
        showDirs: false
        sortField: FolderListModel.Time
        onStatusChanged: if (win.visible && status === FolderListModel.Ready) win.clipList = win.listed(clips)
        onCountChanged: if (win.visible) win.clipList = win.listed(clips)
    }
    FolderList {
        id: shots
        folder: win.fileUrl(win.home + "/Pictures" + (win.visible ? "/Screenshots" : ""))      // looked up afresh each time it opens
        only: ["*.png", "*.jpg"]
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
        width: win.width
        height: win.lineY + 40 * win.s
        source: !win.visible || !win.item ? "" : win.tab === 0 ? win.fileUrl(win.item.hero || win.item.art || "") : win.tab === 2 ? win.fileUrl(win.item.path) : ""
        sourceSize.width: Math.min(3840, win.width)
        fillMode: Image.PreserveAspectCrop
        verticalAlignment: Image.AlignTop
        asynchronous: true
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motionSlow; easing.type: Easing.OutCubic } }
    }
    // shade for the words at the left, and the picture sinks into the dark under the line
    Rectangle {
        width: parent.width * 0.62
        height: win.lineY
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.rgba(0.01, 0.03, 0.05, 0.78) }
            GradientStop { position: 0.5; color: Qt.rgba(0.01, 0.03, 0.05, 0.42) }
            GradientStop { position: 1; color: Qt.rgba(0.01, 0.03, 0.05, 0) }
        }
    }
    Rectangle {
        y: win.lineY - height
        width: parent.width
        height: win.lineY * 0.5
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(0.01, 0.03, 0.05, 0) }
            GradientStop { position: 1; color: Qt.rgba(0.01, 0.03, 0.05, 0.62) }
        }
    }
    // under the line
    Item {
        id: under
        y: win.lineY
        width: parent.width
        height: parent.height - y
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                strokeColor: "transparent"
                fillGradient: LinearGradient {
                    y1: -light.rise
                    y2: under.height
                    GradientStop { position: 0; color: Qt.darker(Theme.deepTop, Theme.light ? 1.5 : 1) }
                    GradientStop { position: 0.5; color: Theme.deepBottom }
                    GradientStop { position: 1; color: Theme.deepBottom }
                }
                PathSvg { path: "M0 0" + light.over(0, false) + "L" + under.width + " " + under.height + "L0 " + under.height + "Z" }
            }
        }
        LightLine { id: light; width: parent.width; x0: win.width / 2 - 210 * win.s; x1: win.width / 2 + 210 * win.s; slope: 84 * win.s; rise: 44 * win.s }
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

    readonly property color ink: Theme.plateText
    readonly property color quiet: Theme.plateDim

    // ── the time, in the curve ──
    SystemClock { id: clock; precision: SystemClock.Minutes }
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: win.lineY - 28 * win.s
        spacing: -2 * win.s
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(clock.date, Theme.timeFormat); color: win.ink; font.family: Theme.font; font.pixelSize: 44 * win.s; font.weight: Font.Bold; font.features: { "tnum": 1 } }
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(clock.date, "dddd, MMMM d") + (Weather.enabled && Weather.has ? ", " + Weather.data.current.temp + "°" : ""); color: win.quiet; font.family: Theme.font; font.pixelSize: 20 * win.s }
    }

    // ── games, clips, screenshots ──
    Row {
        id: tabRow
        x: win.edgeX - 24 * win.s
        y: win.lineY + 24 * win.s
        spacing: 6 * win.s
        Repeater {
            model: win.tabs
            delegate: Item {
                id: tabName
                required property string modelData
                required property int index
                readonly property bool on: win.tab === index
                width: tabText.implicitWidth + 48 * win.s
                height: 60 * win.s
                Rectangle { anchors.fill: parent; radius: 14 * win.s; color: Theme.glows(0.12); visible: tabMouse.containsMouse && !tabName.on }
                Text { id: tabText; anchors.centerIn: parent; text: tabName.modelData; color: tabName.on ? win.ink : win.quiet; font.family: Theme.font; font.pixelSize: 29 * win.s; font.weight: tabName.on ? Font.DemiBold : Font.Medium }
                Rectangle { visible: tabName.on; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; width: tabText.implicitWidth; height: 3 * win.s; radius: height / 2; color: Theme.glow }
                MouseArea { id: tabMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.tab = tabName.index }
            }
        }
    }
    Row {
        anchors.right: parent.right
        anchors.rightMargin: win.edgeX - 14 * win.s
        y: tabRow.y
        height: tabRow.height
        spacing: 22 * win.s
        Icon { visible: win.pad; anchors.verticalCenter: parent.verticalCenter; facet: "controller"; size: Math.round(32 * win.s); tint: Theme.good }
        Text { visible: win.items.length > 0 && win.width > 1500 * win.s; anchors.verticalCenter: parent.verticalCenter; text: (win.current + 1) + " of " + win.items.length; color: win.quiet; font.family: Theme.font; font.pixelSize: 24 * win.s; font.features: { "tnum": 1 } }
        IconButton { anchors.verticalCenter: parent.verticalCenter; implicitWidth: 56 * win.s; implicitHeight: 56 * win.s; facet: "close"; iconSize: Math.round(22 * win.s); tint: win.ink; onClicked: Ui.bigOpen = false }
    }

    // a big button. `primary` or the one the controller is on is lit
    component BigButton: Item {
        id: bb
        property string text: ""
        property string facet: ""
        property bool primary: false
        property bool lit: false
        readonly property bool bright: primary || lit
        signal hit()
        implicitWidth: bbRow.implicitWidth + 68 * win.s
        implicitHeight: 78 * win.s
        scale: bbMouse.pressed ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: 90 } }
        SlantBox {
            anchors.fill: parent
            round: 16 * win.s
            metal: false
            color: bb.bright ? (bbMouse.containsMouse ? Qt.lighter(Theme.glow, 1.06) : Theme.glow) : Qt.rgba(0.02, 0.07, 0.10, bbMouse.containsMouse ? 0.85 : 0.62)
            color2: bb.bright ? Theme.accentMid : color
            edge: bb.bright ? "transparent" : Theme.glows(bbMouse.containsMouse ? 0.5 : 0.26)
        }
        Row {
            id: bbRow
            anchors.centerIn: parent
            spacing: 15 * win.s
            Icon { visible: bb.facet !== ""; anchors.verticalCenter: parent.verticalCenter; facet: bb.facet; size: Math.round(28 * win.s); tint: bb.bright ? "#04202c" : win.ink }
            Text { anchors.verticalCenter: parent.verticalCenter; text: bb.text; color: bb.bright ? "#04202c" : win.ink; font.family: Theme.font; font.pixelSize: 29 * win.s; font.weight: Font.DemiBold }
        }
        MouseArea { id: bbMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bb.hit() }
    }

    // ── the one you're on ──
    Column {
        id: infoCol
        visible: win.item !== null
        x: win.edgeX
        width: Math.min(win.width - 2 * win.edgeX, 1700 * win.s)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: win.height - win.lineY + 78 * win.s
        spacing: 20 * win.s
        Text {
            width: parent.width
            text: win.item ? win.item.name : ""
            textFormat: Text.PlainText
            color: win.ink
            font.family: Theme.font
            font.pixelSize: (win.tab === 0 ? 124 : 64) * win.s
            font.weight: Font.DemiBold
            font.letterSpacing: -2 * win.s
            lineHeight: 0.9
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            fontSizeMode: Text.Fit
            minimumPixelSize: 34 * win.s
            height: Math.min(implicitHeight, 236 * win.s)
            elide: Text.ElideRight
            renderType: Text.CurveRendering
        }
        Text {
            width: parent.width
            text: win.about(win.item)
            textFormat: Text.PlainText
            color: win.tab === 0 && win.needsWindows(win.item) ? "#fbbf24" : win.ink
            font.family: Theme.font
            font.pixelSize: 30 * win.s
            font.weight: Font.Medium
            elide: Text.ElideRight
        }
        Item { width: 1; height: 6 * win.s }
        Flow {
            visible: !win.options
            width: parent.width
            spacing: 16 * win.s
            BigButton { primary: true; facet: win.starting ? "" : win.tab === 2 ? "photo" : "play"; text: win.starting ? "Starting…" : win.tab === 2 ? "Open" : "Play"; onHit: win.play() }
            BigButton {
                visible: win.tab === 0
                facet: "more"
                text: "Options"
                onHit: win.act("options")
            }
        }
        Flow {
            visible: win.options
            width: parent.width
            spacing: 16 * win.s
            Repeater {
                model: win.options ? win.choices : []
                delegate: BigButton {
                    required property var modelData
                    required property int index
                    lit: win.option === index
                    facet: modelData.facet || ""
                    text: modelData.label
                    onHit: { win.option = index; modelData.run(); }
                }
            }
        }
    }

    // ── all of them, in a row ──
    ListView {
        cacheBuffer: 0      // see Launcher.qml: rows made ahead, in the background, can take the desktop down
        id: row
        x: 0
        width: parent.width
        y: win.lineY + 102 * win.s
        height: win.height - y - 92 * win.s
        clip: true
        orientation: ListView.Horizontal
        spacing: 26 * win.s
        leftMargin: win.edgeX
        rightMargin: win.edgeX
        model: win.items
        currentIndex: win.current
        highlightMoveDuration: Theme.motionNormal
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: win.edgeX
        preferredHighlightEnd: width * 0.74
        boundsBehavior: Flickable.StopAtBounds
        opacity: win.options ? 0.4 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.motionNormal } }
        readonly property real picH: height - 76 * win.s
        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            readonly property bool on: win.current === index
            readonly property string pic: win.tab === 0 ? win.fileUrl(modelData.art || modelData.hero || modelData.poster || "") : win.tab === 2 ? win.fileUrl(modelData.path) : ""
            width: Math.round(row.picH * 1.72)
            height: row.height
            // the one you're on stands a little higher, with the light around it
            Item {
                id: lifted
                y: cell.on ? 10 * win.s : 22 * win.s
                Behavior on y { NumberAnimation { duration: Theme.motionNormal; easing.type: Easing.OutCubic } }
                width: parent.width
                height: row.picH
                Rectangle {
                    visible: cell.on
                    anchors.fill: parent
                    anchors.margins: -5 * win.s
                    radius: 21 * win.s
                    color: "transparent"
                    border.width: 5 * win.s
                    border.color: Theme.glows(0.22)
                }
                Rectangle {
                    visible: !shot.ok
                    anchors.fill: parent
                    radius: 16 * win.s
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: win.tab === 0 ? Qt.hsla(win.hue(cell.modelData), 0.30, 0.22, 1) : Theme.plateTop }
                        GradientStop { position: 1.0; color: win.tab === 0 ? Qt.hsla(win.hue(cell.modelData), 0.34, 0.38, 1) : Theme.plateBottom }
                    }
                }
                RoundPic { id: shot; anchors.fill: parent; radius: 16 * win.s; source: win.visible ? cell.pic : ""; wanted: 760 }
                Icon { anchors.centerIn: parent; visible: cell.pic === ""; facet: win.tab === 1 ? "video" : "controller"; size: Math.round(64 * win.s); tint: Qt.rgba(1, 1, 1, 0.8) }
                Rectangle { anchors.fill: parent; radius: 16 * win.s; color: Qt.rgba(0.01, 0.04, 0.06, cell.on || cellMouse.containsMouse ? 0 : 0.26); Behavior on color { ColorAnimation { duration: Theme.motionFast } } border.width: cell.on ? Math.max(2, 4 * win.s) : 1; border.color: cell.on ? Theme.glow : Theme.glows(0.22) }
            }
            Text {
                x: 2
                y: lifted.y + lifted.height + 12 * win.s
                width: parent.width - 4
                text: cell.modelData.name
                textFormat: Text.PlainText
                color: cell.on ? win.ink : win.needsWindows(cell.modelData) ? "#fbbf24" : win.quiet
                font.family: Theme.font
                font.pixelSize: 25 * win.s
                font.weight: cell.on ? Font.DemiBold : Font.Medium
                elide: Text.ElideRight
            }
            MouseArea {
                id: cellMouse
                anchors.fill: lifted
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
        acceptedButtons: Qt.NoButton
        onWheel: wheel => win.act(wheel.angleDelta.y > 0 || wheel.angleDelta.x > 0 ? "left" : "right")
    }

    // what the buttons do
    Row {
        x: win.edgeX
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24 * win.s
        spacing: 36 * win.s
        Repeater {
            model: win.starting ? [[win.pad ? "B" : "Esc", "Back to the desktop"]]
                 : win.pad ? [["A", win.options ? "Choose" : win.tab === 2 ? "Open" : "Play"]].concat(win.tab === 0 && !win.options ? [["X", "Options"]] : []).concat([["LB RB", "Tabs"], ["B", win.options ? "Back" : "Back to the desktop"]])
                 : [["← →", "Choose"], ["Enter", win.options ? "OK" : win.tab === 2 ? "Open" : "Play"]].concat(win.tab === 0 && !win.options ? [["O", "Options"]] : []).concat([["Tab", "Next page"], ["Esc", win.options ? "Back" : "Back to the desktop"]])
            delegate: Row {
                required property var modelData
                spacing: 12 * win.s
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(height, keyName.implicitWidth + 20 * win.s)
                    height: 36 * win.s
                    radius: win.pad ? height / 2 : 9 * win.s
                    color: Theme.glows(0.10)
                    border.width: 1
                    border.color: Theme.glows(0.22)
                    Text { id: keyName; anchors.centerIn: parent; text: modelData[0]; color: win.ink; font.family: Theme.font; font.pixelSize: 20 * win.s; font.weight: Font.DemiBold }
                }
                Text { anchors.verticalCenter: parent.verticalCenter; text: modelData[1]; color: win.quiet; font.family: Theme.font; font.pixelSize: 22 * win.s }
            }
        }
    }

    // ── nothing here yet ──
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: win.lineY * 0.42
        visible: win.items.length === 0 && (win.tab !== 0 || win.looked)
        spacing: 22 * win.s
        Icon { anchors.horizontalCenter: parent.horizontalCenter; facet: ["controller", "video", "photo"][win.tab]; size: Math.round(76 * win.s); tint: win.quiet }
        Text {
            horizontalAlignment: Text.AlignHCenter
            text: ["No Steam games found on this PC yet.", "No clips yet. Turn them on in Settings, Gaming.", "No screenshots yet. Press Print Screen to take one."][win.tab]
            color: win.ink
            font.family: Theme.font
            font.pixelSize: 32 * win.s
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: win.pad ? "LB RB for the next page, B for the desktop" : "Tab for the next page, Esc for the desktop"
            color: win.quiet
            font.family: Theme.font
            font.pixelSize: 22 * win.s
        }
    }
}
