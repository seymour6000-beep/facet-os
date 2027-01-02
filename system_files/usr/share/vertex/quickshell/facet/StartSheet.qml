import QtQuick
import QtQuick.Effects
import "lib/logic.js" as Logic

// Sunholm's Start (Far Sun; Greg picked it from pictures, Jan 1): the line of light leaves the
// taskbar and lifts up the screen with the clock on it, and Start is under it. Type to find
// along the top, with you and the power at the other end; then your last games as pictures; then
// your apps by what they're for (the technical ones behind "Tools") beside your recent files.
// The screen above the line stays as it was. Typing turns the apps into what matches, and the
// files into matching files. The logic is Launcher.qml's: `start` is that window.
Item {
    id: sheet
    required property var start
    property alias input: field
    property alias appMenu: menu

    readonly property int deckH: Math.round(Math.min(900, Math.max(580, height * 0.66)))
    readonly property int deckY: height - deckH
    readonly property real u: Math.max(0.66, Math.min(1, deckH / 890))       // everything gets smaller on a low screen
    readonly property int pad: Math.round(Math.max(30, Math.min(80, width * 0.024)))
    readonly property bool clocked: width >= 1500                            // room for the clock between the search and the power
    readonly property bool searching: start.query !== ""
    readonly property int topH: Math.round(64 * u)                          // the search, you and the power
    readonly property int topY: Math.round(34 * u)
    readonly property int listTop: topY + topH + Math.round(26 * u)
    readonly property bool gamed: !searching && start.games.length > 0
    readonly property int picY: listTop + Math.round(40 * u)
    readonly property int picH: Math.round(232 * u)
    readonly property int appsY: gamed ? picY + picH + Math.round(30 * u) : listTop
    readonly property int filesW: shownFiles.length > 0 && width >= 1300 ? Math.round(Math.min(560, width * 0.235)) : 0
    readonly property var shownFiles: searching ? start.found : start.files
    readonly property real appsW: width - pad * 2 - (filesW > 0 ? filesW + 56 * u : 0)

    // ---- every app, placed: groups go down a column and on into the next one
    readonly property var groupNames: tools ? ["Tools"] : ["Play", "Make", "Go online", "This PC"]
    property bool tools: false                           // showing the tools instead
    readonly property int toolsIndex: 100000             // `start.selected` for the entry that opens them, or goes back
    function showTools(on) { tools = on; menu.app = null; start.selected = first(); }
    function groupOf(a) {
        var c = (a.cats || []).join(";").toLowerCase(), n = String(a.id || "").toLowerCase();
        if (/game|audiovideo;.*player|player;|music/.test(c + ";") || /steam|discord|lutris|vertex-drive/.test(n)) return 0;
        if (/graphics|office|development|editing|texteditor|audiovideo|education/.test(c)) return 1;
        if (/network|webbrowser|email|chat/.test(c)) return 2;
        return 3;
    }
    readonly property var groups: {
        var g = tools ? [[]] : [[], [], [], []], n = 0;
        var all = start.results;
        if (tools) g[0].push({ app: { name: "Back to my apps", facet: "back" }, index: toolsIndex });
        for (var i = 0; i < all.length; i++) {
            if (Apps.isTool(all[i]) !== tools) { n++; continue; }
            g[tools ? 0 : groupOf(all[i])].push({ app: all[i], index: i });
        }
        if (!tools && n > 0) g[3].push({ app: { name: "Tools", facet: "more", more: n }, index: toolsIndex });
        return g;
    }
    // [{ head } or { app, index }, with x, y] and the size of a cell that makes them fit: each
    // group is a block of icons under its name, side by side, all the same number of rows
    readonly property var plan: {
        if (searching || height < 100) return { rows: [], h: 100, w: 120, left: 0 };
        var best = null, room = deckH - appsY - 22 * u;
        for (var size = 1.6; size > 0.56; size -= 0.04) {
            var w = Math.round(128 * size), h = Math.round(108 * size), most = Math.max(1, Math.floor((room - 38 * u) / h));
            for (var r = 1; r <= most; r++) {
                best = lay(w, h, r, size);
                if (best.left === 0) return best;
            }
        }
        return best;
    }
    function lay(w, h, down, size) {
        var out = [], x = pad, col = 0, missed = 0, gap = Math.round(40 * u), end = pad + appsW;
        for (var g = 0; g < groups.length; g++) {
            var l = groups[g];
            if (l.length === 0) continue;
            if (x + w > end + 1) { missed += l.length; continue; }
            out.push({ head: groupNames[g], x: x + 8, y: appsY });
            for (var i = 0; i < l.length; i++) {
                var c = Math.floor(i / down);
                if (x + (c + 1) * w > end + 1) { missed += l.length - i; break; }
                out.push({ app: l[i].app, index: l[i].index, x: x + c * w, y: appsY + Math.round(38 * u) + (i % down) * h, col: col + c });
            }
            var across = Math.ceil(l.length / down);
            col += across;
            x += Math.max(across * w, 110 * size) + gap;
        }
        return { rows: out, h: h, w: w, size: size, left: missed };
    }
    readonly property var apps: plan.rows.filter(r => r.app !== undefined)
    readonly property var found: searching ? start.results.slice(0, Math.max(Ask.any ? 1 : 3, Math.floor((deckH - listTop - 80 - (askPlate.height > 0 ? askPlate.height + 14 : 0)) / 60))) : []

    // arrow keys: up and down the columns, left and right to the row beside it
    function first() { return searching || apps.length === 0 ? 0 : apps[tools && apps.length > 1 ? 1 : 0].index; }
    function step(dx, dy) {
        if (searching) { start.selected = Math.max(Ask.acts ? -1 : 0, Math.min(found.length - 1, start.selected + dy + dx)); return; }
        var at = -1;
        for (var i = 0; i < apps.length; i++) if (apps[i].index === start.selected) at = i;
        if (at < 0) { start.selected = first(); return; }
        if (dy !== 0) { start.selected = apps[Math.max(0, Math.min(apps.length - 1, at + dy))].index; return; }
        var me = apps[at];
        var best = null;
        for (i = 0; i < apps.length; i++)
            if (apps[i].col === me.col + dx && (best === null || Math.abs(apps[i].y - me.y) < Math.abs(best.y - me.y))) best = apps[i];
        if (best) start.selected = best.index;
    }

    // the line lifts out of the taskbar
    property real rise: 0
    NumberAnimation { id: come; target: sheet; property: "rise"; from: Theme.reduceMotion ? 0 : sheet.deckH; to: 0; duration: Theme.reduceMotion ? 0 : 340; easing.type: Easing.OutQuint }
    NumberAnimation { id: fade; target: inside; property: "opacity"; from: Theme.reduceMotion ? 1 : 0; to: 1; duration: Theme.motionNormal }
    function enter() { menu.app = null; come.restart(); fade.restart(); }

    // the glass, for the window's BackgroundEffect.blurRegion, once it has risen
    readonly property alias glassArea: area
    GlassShape { id: area; on: sheet.visible && sheet.rise === 0; left: sheet.x; top: sheet.y + sheet.deckY; w: sheet.width; h: sheet.deckH; flatLeft: true; flatRight: true }

    MouseArea { anchors.fill: parent; onClicked: Ui.launcherOpen = false }      // above it closes it

    Item {
        id: clip
        readonly property int over: 80                   // the curve over the clock, and the glow
        y: sheet.deckY - over
        width: parent.width
        height: sheet.deckH + over
        clip: sheet.rise > 0
    Item {
        id: body
        y: clip.over + sheet.rise
        width: parent.width
        height: sheet.deckH

        MouseArea { anchors.fill: parent; onClicked: sheet.input.forceActiveFocus() }      // clicks on it don't close it
        BarBridge {
            anchors.fill: parent
            x0: face.visible ? face.x : width / 2
            x1: face.visible ? face.x + face.width : width / 2
            rise: face.visible ? face.rise : 0
        }
        BridgeBlock {        // the clock comes up with it
            id: face
            visible: sheet.clocked
            anchors.horizontalCenter: parent.horizontalCenter
            y: -rise
            barH: 80
            rise: 40
            now: sheet.start.today
            onTimeHit: { Ui.launcherOpen = false; Ui.calendarMid = sheet.width / 2; Ui.calendarRight = sheet.width / 2 + 180; Ui.toggleCalendar(); }
            onWeatherHit: { Ui.launcherOpen = false; Ui.weatherRight = sheet.width / 2 + 252; Ui.toggleWeather(); }
        }

    Item {
        id: inside
        anchors.fill: parent

        // ---- type to find
        SlantBox { x: sheet.pad; y: sheet.topY; width: seek.width; height: sheet.topH; round: 12; metal: false; color: Theme.glows(0.09); edge: field.text !== "" ? Theme.glows(0.55) : Theme.glows(0.20) }
        Item {
            id: seek
            x: sheet.pad
            y: sheet.topY
            width: Math.round(Math.min(780, sheet.clocked ? (sheet.width - 420) / 2 - sheet.pad - 20 : sheet.width * 0.5))
            height: sheet.topH
            Icon { x: 20; anchors.verticalCenter: parent.verticalCenter; facet: "search"; size: Math.round(24 * sheet.u); tint: Theme.plateDim }
            TextInput {
                id: field
                x: 58
                width: parent.width - 74
                height: parent.height
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.plateText
                selectionColor: Theme.accent
                font.family: Theme.font
                font.pixelSize: Math.round(25 * sheet.u)
                clip: true
                onTextChanged: { Ui.launcherShown = text; sheet.start.typed(text); }
                Keys.onPressed: event => sheet.start.keys(event, text)
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: field.text === ""
                    text: "Find anything, or ask: volume 30"
                    color: Theme.plateDim
                    font.family: Theme.font
                    font.pixelSize: Math.round(25 * sheet.u)
                }
            }
        }

        // ---- the last games you played, as pictures: the first one is the widest
        Item {
            id: cards
            visible: sheet.gamed
            x: sheet.pad
            y: sheet.picY
            width: sheet.width - sheet.pad * 2
            height: sheet.picH
            readonly property int gap: Math.round(18 * sheet.u)
            readonly property int count: Math.max(1, Math.min(5, sheet.start.games.length, Math.floor(width / (330 * sheet.u))))
            readonly property real first: count === 1 ? 1 : 1.6
            readonly property real one: Math.min(760, (width - gap * (count - 1)) / (count - 1 + first))
            Text { y: -Math.round(40 * sheet.u); text: "Jump back in"; color: Theme.glow; font.family: Theme.font; font.pixelSize: Math.round(21 * sheet.u); font.weight: Font.DemiBold }
            Text {
                x: parent.width - width
                y: -Math.round(40 * sheet.u)
                text: "Big screen"
                color: bigHit.containsMouse ? "#ffffff" : Theme.glow
                font.family: Theme.font
                font.pixelSize: Math.round(20 * sheet.u)
                font.weight: Font.DemiBold
                MouseArea { id: bigHit; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Ui.openBig() }
            }
            Repeater {
                model: sheet.gamed ? sheet.start.games.slice(0, cards.count) : []
                delegate: Item {
                    id: game
                    required property var modelData
                    required property int index
                    readonly property bool need: Apps.windowsOnly[String(modelData.appid)] === true
                    x: index === 0 ? 0 : cards.one * cards.first + cards.gap + (index - 1) * (cards.one + cards.gap)
                    width: index === 0 ? cards.one * cards.first : cards.one
                    height: cards.height
                    Item {
                        id: shot
                        anchors.fill: parent
                        visible: false
                        layer.enabled: true
                        Rectangle {
                            anchors.fill: parent
                            gradient: Gradient {
                                GradientStop { position: 0; color: Qt.hsla(sheet.start.hueOf(game.modelData.appid), 0.35, 0.30, 1) }
                                GradientStop { position: 1; color: Qt.hsla(sheet.start.hueOf(game.modelData.appid), 0.40, 0.14, 1) }
                            }
                        }
                        Image {
                            id: gpic
                            anchors.fill: parent
                            source: sheet.start.fileUrl(game.modelData.hero || game.modelData.art || game.modelData.poster || "")
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            sourceSize.width: 1200
                        }
                        Icon { anchors.centerIn: parent; visible: gpic.status !== Image.Ready; facet: "controller"; size: 46; tint: "#ffffff" }
                        Rectangle {      // dark enough under the words
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: parent.height * 0.62
                            gradient: Gradient { GradientStop { position: 0; color: "#00030b11" } GradientStop { position: 1; color: "#eb030b11" } }
                        }
                    }
                    Rectangle { id: cut; anchors.fill: parent; radius: Theme.soft(14); visible: false; layer.enabled: true }
                    MultiEffect { anchors.fill: parent; source: shot; maskEnabled: true; maskSource: cut; maskThresholdMin: 0.5; maskSpreadAtMin: 1; brightness: gameHit.containsMouse ? 0.06 : 0 }
                    Rectangle { anchors.fill: parent; radius: Theme.soft(14); color: "transparent"; border.width: gameHit.containsMouse ? 2 : 1; border.color: gameHit.containsMouse ? Theme.accentMid : Theme.glows(0.24) }
                    Column {
                        x: Math.round(22 * sheet.u)
                        width: parent.width - x * 2
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Math.round(18 * sheet.u)
                        spacing: 2
                        Text { width: parent.width; text: game.modelData.name || ""; textFormat: Text.PlainText; color: "#ffffff"; font.family: Theme.font; font.pixelSize: Math.round((game.index === 0 ? 27 : 22) * sheet.u); font.weight: Font.DemiBold; elide: Text.ElideRight }
                        Text { width: parent.width; text: [game.modelData.when || "", game.need ? "needs Windows" : ""].filter(x => x !== "").join(", "); visible: text !== ""; textFormat: Text.PlainText; color: Theme.plateDim; font.family: Theme.font; font.pixelSize: Math.round(18 * sheet.u); elide: Text.ElideRight }
                    }
                    MouseArea { id: gameHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sheet.start.play(game.modelData) }
                }
            }
        }

        // ---- the apps
        Repeater {
            model: sheet.plan.rows
            delegate: Item {
                id: row
                required property var modelData
                readonly property bool head: modelData.head !== undefined
                readonly property var app: modelData.app || {}
                readonly property bool on: !head && sheet.start.selected === modelData.index
                readonly property real s: sheet.plan.size || 1
                x: modelData.x
                y: modelData.y
                width: sheet.plan.w
                height: head ? 30 : sheet.plan.h
                Text {
                    visible: row.head
                    text: row.modelData.head || ""
                    color: Theme.glow
                    font.family: Theme.font
                    font.pixelSize: Math.round(21 * sheet.u)
                    font.weight: Font.DemiBold
                }
                SlantBox {
                    visible: !row.head && (row.on || hit.containsMouse)
                    anchors.fill: parent
                    anchors.margins: 3
                    round: 12
                    metal: false
                    color: row.on ? Theme.acc(0.42) : Qt.rgba(1, 1, 1, 0.07)
                    edge: row.on ? Theme.glows(0.50) : "transparent"
                }
                Icon {
                    id: pic
                    visible: !row.head
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.round(row.height * 0.17)
                    facet: row.app.facet || ""
                    name: row.app.icon || ""
                    names: row.head || row.app.facet ? [] : ["application-x-executable"]
                    size: Math.round(38 * row.s)
                    ownInk: row.on ? "#ffffff" : Theme.plateText
                    letter: row.head ? "" : (row.app.name || "?").charAt(0)
                }
                Text {
                    visible: !row.head
                    x: 7
                    width: parent.width - 14
                    y: Math.round(row.height * 0.67)
                    horizontalAlignment: Text.AlignHCenter
                    text: (row.app.name || "") + (row.app.more !== undefined ? " (" + row.app.more + ")" : "")      // (how many tools there are)
                    textFormat: Text.PlainText
                    color: row.on ? "#ffffff" : Theme.plateText
                    font.family: Theme.font
                    font.pixelSize: Math.max(14, Math.round(13 + 5 * row.s))
                    font.weight: row.on ? Font.DemiBold : Font.Medium
                    elide: Text.ElideRight
                }
                Icon {      // a game that needs Windows, or an app on the taskbar
                    readonly property bool win: !row.head && Apps.needsWindows(row.app)
                    visible: !row.head && (win || Apps.isPinned(row.app))
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    y: 12
                    facet: win ? "windows" : "pin"
                    size: 13
                    tint: win ? "#fbbf24" : Theme.faint
                }
                MouseArea {
                    id: hit
                    enabled: !row.head
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {        // right-click: pin it to the taskbar, or move it in or out of Tools
                        if (mouse.button === Qt.RightButton) {
                            if (row.app.id) menu.show(row.app, mapToItem(body, mouse.x, mouse.y));
                        } else if (menu.app) menu.app = null;
                        else sheet.start.launchIndex(row.modelData.index);
                    }
                }
            }
        }
        Text {
            visible: !sheet.searching && sheet.plan.left > 0
            x: sheet.pad + 8
            y: sheet.deckH - height - 6
            text: "Type to find the other " + sheet.plan.left
            color: Theme.plateDim
            font.family: Theme.font
            font.pixelSize: 16
        }

        // ---- right-click on an app
        MouseArea { visible: menu.visible; z: 20; anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: menu.app = null }
        Column {
            id: menu
            property var app: null
            function show(a, p) { app = a; x = Math.max(20, Math.min(p.x - 10, body.width - 310)); y = Math.min(p.y - 6, body.height - 130); }
            visible: app !== null && !sheet.searching
            z: 21
            spacing: 4
            Repeater {
                model: menu.app === null ? [] : [
                    { label: Apps.isPinned(menu.app) ? "Unpin from taskbar" : "Pin to taskbar", facet: "pin", act: a => sheet.start.togglePinAt(a) },
                    { label: Apps.isTool(menu.app) ? "Move to my apps" : "Move to Tools", facet: Apps.isTool(menu.app) ? "check" : "more", act: a => { Apps.setTool(a, !Apps.isTool(a)); sheet.start.selected = sheet.first(); } }
                ]
                delegate: Item {
                    id: opt
                    required property var modelData
                    width: 290
                    height: 48
                    SlantBox { anchors.fill: parent; metal: false; color: optHit.containsMouse ? Theme.accentOnDark : Qt.lighter(Theme.solidOf(Theme.deepTop), 1.6); edge: Theme.glows(0.22) }
                    Icon { id: optPic; x: 18; anchors.verticalCenter: parent.verticalCenter; facet: opt.modelData.facet; size: 18; ownInk: Theme.plateText }
                    Text { anchors.left: optPic.right; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: opt.modelData.label; color: Theme.plateText; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.Medium }
                    MouseArea { id: optHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { var a = menu.app; menu.app = null; opt.modelData.act(a); } }
                }
            }
        }

        // ---- what you asked for
        AskPlate { id: askPlate; x: sheet.pad; y: sheet.listTop; width: Math.min(1180, sheet.appsW); on: sheet.start.selected === -1; onGo: sheet.start.askGo() }

        // ---- what matches
        Column {
            visible: sheet.searching
            x: sheet.pad
            y: sheet.listTop + (askPlate.height > 0 ? askPlate.height + 14 : 0)
            width: Math.min(900, sheet.appsW)
            Repeater {
                model: sheet.found
                delegate: Item {
                    id: res
                    required property var modelData
                    required property int index
                    readonly property bool on: sheet.start.selected === index
                    width: parent.width
                    height: 60
                    SlantBox { visible: res.on || resHit.containsMouse; width: parent.width; height: 58; round: 12; metal: false; color: res.on ? Theme.acc(0.42) : Qt.rgba(1, 1, 1, 0.07); edge: res.on ? Theme.glows(0.50) : "transparent" }
                    Icon { id: resPic; x: 20; anchors.verticalCenter: parent.verticalCenter; name: res.modelData.icon || ""; names: ["application-x-executable"]; size: 32; ownInk: res.on ? "#ffffff" : Theme.plateText; letter: (res.modelData.name || "?").charAt(0) }
                    Text { anchors.left: resPic.right; anchors.leftMargin: 18; anchors.right: parent.right; anchors.rightMargin: 20; anchors.verticalCenter: parent.verticalCenter; text: res.modelData.name || ""; textFormat: Text.PlainText; color: res.on ? "#ffffff" : Theme.plateText; font.family: Theme.font; font.pixelSize: 23; font.weight: res.on ? Font.DemiBold : Font.Medium; elide: Text.ElideRight }
                    MouseArea { id: resHit; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor; onClicked: mouse => { if (mouse.button === Qt.RightButton) sheet.start.togglePinAt(res.modelData); else sheet.start.launchIndex(res.index); } }
                }
            }
            Text {
                visible: sheet.start.results.length === 0 && !Ask.any
                x: 20
                height: 58
                verticalAlignment: Text.AlignVCenter
                text: sheet.start.found.length > 0 ? "No apps match." : "No apps match. Press Enter to search the web."
                color: Theme.plateDim
                font.family: Theme.font
                font.pixelSize: 21
            }
            Item {
                width: parent.width
                height: 62
                SlantBox { visible: webHit.containsMouse || sheet.start.results.length === 0; y: 6; width: parent.width; height: 50; metal: false; color: Qt.rgba(1, 1, 1, webHit.containsMouse ? 0.12 : 0.07) }
                Icon { id: webPic; x: 23; y: 18; facet: "web"; size: 26; ownInk: Theme.plateText }
                Text { anchors.left: webPic.right; anchors.leftMargin: 21; anchors.right: parent.right; anchors.rightMargin: 20; y: 18; textFormat: Text.PlainText; text: "Search the web for “" + sheet.start.query.trim() + "”"; color: Theme.plateText; font.family: Theme.font; font.pixelSize: 20; elide: Text.ElideRight }
                MouseArea { id: webHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sheet.start.webSearch() }
            }
        }

        // ---- your recent files, or the ones the search found, down the right
        Item {
            id: papers
            visible: sheet.filesW > 0
            x: sheet.width - sheet.pad - width
            y: sheet.appsY
            width: sheet.filesW
            height: sheet.deckH - y - 20
            readonly property int rowH: Math.round(64 * Math.max(0.84, sheet.u))
            Text { text: sheet.searching ? "Files" : "Recent files"; color: Theme.glow; font.family: Theme.font; font.pixelSize: Math.round(21 * sheet.u); font.weight: Font.DemiBold }
            Repeater {
                model: sheet.filesW > 0 ? sheet.shownFiles.slice(0, Math.max(1, Math.floor((papers.height - 38 * sheet.u) / (papers.rowH + 8)))) : []
                delegate: Item {
                    id: it
                    required property var modelData
                    required property int index
                    y: Math.round(40 * sheet.u) + index * (papers.rowH + 8)
                    width: papers.width
                    height: papers.rowH
                    SlantBox { anchors.fill: parent; round: 12; metal: false; color: fileHit.containsMouse ? Theme.glows(0.17) : Theme.glows(0.07); edge: Theme.glows(0.14) }
                    Icon { id: filePic; x: 18; anchors.verticalCenter: parent.verticalCenter; facet: sheet.start.kindIcon(it.modelData.kind || ""); size: 26; ownInk: Theme.plateText }
                    Column {
                        anchors.left: filePic.right
                        anchors.leftMargin: 16
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        Text { width: parent.width; text: it.modelData.name || ""; textFormat: Text.PlainText; color: Theme.plateText; font.family: Theme.font; font.pixelSize: 19; font.weight: Font.DemiBold; elide: Text.ElideRight }
                        Text { width: parent.width; text: [it.modelData.folder || "", it.modelData.when || ""].filter(x => x !== "").join(", "); textFormat: Text.PlainText; color: Theme.plateDim; font.family: Theme.font; font.pixelSize: 16; elide: Text.ElideRight }
                    }
                    MouseArea { id: fileHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sheet.start.openFile(it.modelData) }
                }
            }
        }

        // ---- you, beside the power: opens your account
        Item {
            id: you
            visible: Ui.face !== "" && x > (sheet.clocked ? face.x + face.width : seek.x + seek.width) + 16
            x: powerRow.x - width - 14
            y: powerRow.y
            width: youPic.width + youName.width + 34
            height: powerRow.height
            SlantBox { anchors.fill: parent; metal: false; color: youHit.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent" }
            FacePic { id: youPic; x: 4; y: 4; height: parent.height - 8; width: height; slant: 0; round: height / 2; source: Ui.face }
            Text { id: youName; x: youPic.width + 18; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 220); text: Ui.accountName; textFormat: Text.PlainText; elide: Text.ElideRight; color: Theme.plateText; font.family: Theme.font; font.pixelSize: 20; font.weight: Font.DemiBold }
            MouseArea { id: youHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Ui.launcherOpen = false; Ui.openSettings("account"); } }
        }

        // ---- power, at the top right: with names where there's room
        Row {
            id: powerRow
            readonly property bool named: sheet.width >= 3000
            x: sheet.width - sheet.pad - width
            y: sheet.topY
            height: sheet.topH
            spacing: 6
            Repeater {
                model: [["Lock", "lock", "lock"], ["Sleep", "sleep", "sleep"], ["Sign out", "logout", "logout"], ["Restart", "restart", "restart"], ["Windows", "windows", "windows"], ["Shut down", "shutdown", "power"]]
                delegate: Item {
                    id: pw
                    required property var modelData
                    width: words.width + (powerRow.named ? 30 : 26)
                    height: powerRow.height
                    SlantBox { anchors.fill: parent; metal: false; color: pwHit.pressed ? Theme.acc(0.6) : pwHit.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent" }
                    Row {
                        id: words
                        anchors.centerIn: parent
                        spacing: 9
                        Icon { anchors.verticalCenter: parent.verticalCenter; facet: pw.modelData[2]; size: powerRow.named ? 20 : 23; tint: Theme.plateText }
                        Text { visible: powerRow.named; anchors.verticalCenter: parent.verticalCenter; text: pw.modelData[0]; color: Theme.plateText; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.Medium }
                    }
                    Text {       // its name, under the pointer
                        visible: !powerRow.named && pwHit.containsMouse
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height + 1
                        text: pw.modelData[0]
                        color: Theme.plateText
                        font.family: Theme.font
                        font.pixelSize: 15
                    }
                    MouseArea { id: pwHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sheet.start.power(pw.modelData[1]) }
                }
            }
        }
    }
    }
    }
}
