import QtQuick
import QtQuick.Effects
import "lib/logic.js" as Logic

// Alloy's Start, the "Deck" (2.3; Greg picked it from mock-ups, Dec 29): the taskbar rises
// into a wide, low sheet. Your apps by what they're for on dark glass (the technical ones
// behind "Tools", 1.4), a metal rail on the taskbar's slant, then your last games as pictures,
// your recent files and power on light glass. The rest of the screen stays as it was. Typing
// turns the left side into a list of what matches, and the right side into matching files.
// The logic is Launcher.qml's: `start` is that window.
Item {
    id: sheet
    required property var start
    property alias input: field
    property alias appMenu: menu

    readonly property real k: 0.55                       // the slant: this far left for each pixel down
    readonly property int deckH: Math.round(Math.min(660, Math.max(500, height * 0.47)))
    readonly property int deckY: height - deckH
    readonly property real footX: Math.round(width * 0.552)        // where the dark side ends at the bottom
    readonly property bool small: deckH < 600
    readonly property int pad: 48
    readonly property int listTop: 132
    readonly property bool searching: start.query !== ""
    function edgeAt(y) { return footX + (deckH - y) * k; }         // the rail, at a height in the deck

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
    // [{ head } or { app, index }, with x, y] and the row height that makes them fit
    readonly property var plan: {
        if (searching || height < 100) return { rows: [], h: 48, w: 270, left: 0 };
        var sizes = [[66, 440], [62, 410], [58, 380], [54, 340], [50, 310], [46, 290], [42, 280], [38, 260], [34, 240], [31, 225]];      // row height, column width
        var best = null;
        for (var s = 0; s < sizes.length; s++) {
            // a column for each group if there's room, else one under the other
            best = lay(sizes[s][0], sizes[s][1], false);
            if (best.left > 0 && s >= 3) best = lay(sizes[s][0], sizes[s][1], true);
            if (best.left === 0) return best;
        }
        return best;
    }
    function lay(h, colW, stack) {
        var out = [], col = 0, y = listTop, missed = 0, bottom = deckH - 20;
        function floor(c) { return Math.min(bottom, (edgeAt(0) - (pad + (c + 1) * colW)) / k); }
        for (var g = 0; g < groups.length; g++) {
            var l = groups[g];
            if (l.length === 0) continue;
            // under the last group if it all fits there, else the next column
            if (stack && y > listTop && y + 22 + 38 + l.length * h <= floor(col)) y += 22;
            else if (y > listTop) { col++; y = listTop; }
            if (y + 38 + h > floor(col)) { missed += l.length; continue; }
            out.push({ head: groupNames[g], x: pad + col * colW, y: y });
            y += 38;
            for (var i = 0; i < l.length; i++) {
                if (y + h > floor(col)) { col++; y = listTop + 38; }
                if (y + h > floor(col)) { missed += l.length - i; break; }
                out.push({ app: l[i].app, index: l[i].index, x: pad + col * colW, y: y, col: col });
                y += h;
            }
        }
        return { rows: out, h: h, w: colW, left: missed };
    }
    readonly property var apps: plan.rows.filter(r => r.app !== undefined)
    readonly property var found: searching ? start.results.slice(0, Math.max(Ask.any ? 1 : 3, Math.floor((deckH - listTop - 66 - (askPlate.height > 0 ? askPlate.height + 14 : 0)) / 58))) : []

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

    // it rises out of the taskbar
    property real rise: 0
    NumberAnimation { id: come; target: sheet; property: "rise"; from: Theme.reduceMotion ? 0 : 150; to: 0; duration: Theme.reduceMotion ? 0 : 260; easing.type: Easing.OutQuint }
    NumberAnimation { id: fade; target: sheet; property: "opacity"; from: Theme.reduceMotion ? 1 : 0; to: 1; duration: Theme.motionFast }
    function enter() { menu.app = null; come.restart(); fade.restart(); }

    // the glass, for the window's BackgroundEffect.blurRegion, once it has risen
    readonly property alias glassArea: area
    GlassShape { id: area; on: sheet.visible && sheet.rise === 0; left: sheet.x; top: sheet.y + sheet.deckY; w: sheet.width; h: sheet.deckH; flatLeft: true; flatRight: true }

    MouseArea { anchors.fill: parent; onClicked: Ui.launcherOpen = false }      // above it closes it
    Repeater {      // a soft shadow above it
        model: 7
        Rectangle { required property int index; y: sheet.deckY + sheet.rise - 3 - (index + 1) * 6; width: sheet.width; height: (index + 1) * 6; color: Qt.rgba(0.03, 0.06, 0.08, 0.035) }
    }

    Item {
        id: clip
        y: sheet.deckY - 3
        width: parent.width
        height: sheet.deckH + 3
        clip: sheet.rise > 0
    Item {
        id: body
        y: 3 + sheet.rise
        width: parent.width
        height: sheet.deckH

        MouseArea { anchors.fill: parent; onClicked: sheet.input.forceActiveFocus() }      // clicks on it don't close it
        SlantBox {      // dark glass
            width: sheet.edgeAt(0)
            height: parent.height
            slant: height * sheet.k
            flatLeft: true
            round: 0
            color: Theme.glassDeep
            color2: Theme.glassDeep2
        }
        SlantBox {      // light glass
            x: sheet.footX
            width: parent.width - x
            height: parent.height
            slant: height * sheet.k
            flatRight: true
            round: 0
            brushing: 0.6
            color: Theme.glassSheet
            color2: Theme.glassSheet2
        }
        Grain { visible: Theme.glass && GraphicsInfo.api !== GraphicsInfo.Software; width: sheet.edgeAt(0); height: parent.height; slantRight: height * sheet.k; strength: 0; sheen: Theme.gloss }
        SlantBox {      // the metal rail between them, and the polished edge along the top
            x: sheet.footX - 5
            width: 10 + slant
            height: parent.height
            slant: height * sheet.k
            round: 0
            brushing: 0
            color: Theme.metalTop
            color2: Theme.metalBottom
        }
        Rectangle { y: -3; width: parent.width; height: 4; gradient: Gradient { GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } } }

        // ---- type to find
        SlantBox { y: 34; width: 760; height: 62; flatLeft: true; round: 10; color: Qt.rgba(1, 1, 1, 0.10) }
        Icon { x: sheet.pad; y: 53; facet: "search"; size: 24; tint: Theme.plateDim }
        TextInput {
            id: field
            x: sheet.pad + 42
            y: 34
            width: 620
            height: 62
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.plateText
            selectionColor: Theme.accent
            font.family: Theme.font
            font.pixelSize: 26
            clip: true
            onTextChanged: { Ui.launcherShown = text; sheet.start.typed(text); }
            Keys.onPressed: event => sheet.start.keys(event, text)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text === ""
                text: "Find anything, or ask: volume 30"
                color: Theme.plateDim
                font.family: Theme.font
                font.pixelSize: 26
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
                readonly property int h: sheet.plan.h
                x: modelData.x
                y: modelData.y
                width: sheet.plan.w - 10
                height: head ? 38 : h
                Text {
                    visible: row.head
                    text: row.modelData.head || ""
                    color: Theme.pal.light
                    font.family: Theme.font
                    font.pixelSize: 21
                    font.weight: Font.DemiBold
                }
                SlantBox {
                    visible: !row.head && (row.on || hit.containsMouse)
                    x: -20
                    width: parent.width + 16
                    height: parent.height
                    flatLeft: true
                    loose: true
                    color: row.on ? Theme.accentOnDark : Qt.rgba(1, 1, 1, 0.10)
                }
                Icon {
                    id: pic
                    visible: !row.head
                    anchors.verticalCenter: parent.verticalCenter
                    facet: row.app.facet || ""
                    name: row.app.icon || ""
                    names: row.head || row.app.facet ? [] : ["application-x-executable"]
                    size: Math.round(row.h * 0.54)
                    ownInk: row.on ? "#ffffff" : Theme.plateText
                    letter: row.head ? "" : (row.app.name || "?").charAt(0)
                }
                Text {
                    visible: !row.head
                    anchors.left: pic.right
                    anchors.leftMargin: 15
                    anchors.right: parent.right
                    anchors.rightMargin: 24
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.app.name || ""
                    textFormat: Text.PlainText
                    color: row.on ? "#ffffff" : Theme.plateText
                    font.family: Theme.font
                    font.pixelSize: Math.round(12 + row.h * 0.23)
                    font.weight: row.on ? Font.DemiBold : Font.Medium
                    elide: Text.ElideRight
                }
                Text {      // how many tools there are
                    visible: !row.head && row.app.more !== undefined
                    anchors.right: parent.right
                    anchors.rightMargin: 34
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.app.more || ""
                    color: row.on ? "#ffffff" : Theme.plateDim
                    font.family: Theme.font
                    font.pixelSize: 17
                }
                Icon {      // a game that needs Windows, or an app on the taskbar
                    readonly property bool win: !row.head && Apps.needsWindows(row.app)
                    visible: !row.head && (win || Apps.isPinned(row.app))
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    facet: win ? "windows" : "pin"
                    size: 14
                    tint: win ? "#fbbf24" : Theme.plateDim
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
            x: 800
            y: 52
            text: "Type to find the other " + sheet.plan.left
            color: Theme.plateDim
            font.family: Theme.font
            font.pixelSize: 17
        }

        // ---- right-click on an app
        MouseArea { visible: menu.visible; z: 20; anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: menu.app = null }
        Column {
            id: menu
            property var app: null
            function show(a, p) { app = a; x = Math.max(20, p.x - 10); y = Math.min(p.y - 6, body.height - 130); }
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
                    required property int index
                    x: -index * 28
                    width: 290
                    height: 48
                    SlantBox { anchors.fill: parent; color: optHit.containsMouse ? Theme.accentOnDark : Qt.lighter(Theme.solidOf(Theme.deepTop), 1.6) }
                    Icon { id: optPic; x: 42; anchors.verticalCenter: parent.verticalCenter; facet: opt.modelData.facet; size: 18; ownInk: Theme.plateText }
                    Text { anchors.left: optPic.right; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: opt.modelData.label; color: Theme.plateText; font.family: Theme.font; font.pixelSize: 19; font.weight: Font.Medium }
                    MouseArea { id: optHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { var a = menu.app; menu.app = null; opt.modelData.act(a); } }
                }
            }
        }

        // ---- 3.3: what you asked for
        AskPlate { id: askPlate; x: sheet.pad - 20; y: sheet.listTop - 14; width: Math.min(1180, sheet.edgeAt(y + height) - x - 60); on: sheet.start.selected === -1; onGo: sheet.start.askGo() }

        // ---- what matches
        Column {
            visible: sheet.searching
            x: sheet.pad
            y: sheet.listTop - 14 + (askPlate.height > 0 ? askPlate.height + 14 : 0)
            width: Math.min(760, sheet.edgeAt(sheet.deckH) - sheet.pad - 30)
            Repeater {
                model: sheet.found
                delegate: Item {
                    id: res
                    required property var modelData
                    required property int index
                    readonly property bool on: sheet.start.selected === index
                    width: parent.width
                    height: 58
                    SlantBox { visible: res.on || resHit.containsMouse; x: -20; width: parent.width + 20; height: 58; flatLeft: true; loose: true; color: res.on ? Theme.accentOnDark : Qt.rgba(1, 1, 1, 0.10) }
                    Icon { id: resPic; anchors.verticalCenter: parent.verticalCenter; name: res.modelData.icon || ""; names: ["application-x-executable"]; size: 32; ownInk: res.on ? "#ffffff" : Theme.plateText; letter: (res.modelData.name || "?").charAt(0) }
                    Text { anchors.left: resPic.right; anchors.leftMargin: 16; anchors.right: parent.right; anchors.rightMargin: 40; anchors.verticalCenter: parent.verticalCenter; text: res.modelData.name || ""; textFormat: Text.PlainText; color: Theme.plateText; font.family: Theme.font; font.pixelSize: 26; font.weight: res.on ? Font.DemiBold : Font.Medium; elide: Text.ElideRight }
                    MouseArea { id: resHit; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor; onClicked: mouse => { if (mouse.button === Qt.RightButton) sheet.start.togglePinAt(res.modelData); else sheet.start.launchIndex(res.index); } }
                }
            }
            Text {
                visible: sheet.start.results.length === 0 && !Ask.any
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
                SlantBox { visible: webHit.containsMouse || sheet.start.results.length === 0; x: -20; y: 6; width: parent.width + 20; height: 50; flatLeft: true; loose: true; color: Qt.rgba(1, 1, 1, webHit.containsMouse ? 0.16 : 0.08) }
                Icon { id: webPic; y: 18; facet: "web"; size: 26; ownInk: Theme.plateText }
                Text { anchors.left: webPic.right; anchors.leftMargin: 16; anchors.right: parent.right; anchors.rightMargin: 40; y: 18; textFormat: Text.PlainText; text: "Search the web for “" + sheet.start.query.trim() + "”"; color: Theme.plateText; font.family: Theme.font; font.pixelSize: 20; elide: Text.ElideRight }
                MouseArea { id: webHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sheet.start.webSearch() }
            }
        }

        // ---- on the light side: the last games you played, as pictures on the slant
        readonly property var games: sheet.searching ? [] : sheet.start.games.slice(0, 4)
        Item {
            id: cards
            visible: body.games.length > 0
            readonly property int y0: 84
            readonly property int picH: sheet.small ? 168 : 246
            readonly property real lean: picH * sheet.k
            readonly property real foot: sheet.edgeAt(y0 + picH) + 28           // the first one's bottom left corner
            readonly property real room: sheet.width - 34 - lean - foot
            readonly property int count: Math.max(1, Math.min(body.games.length, Math.floor(room / (sheet.small ? 170 : 210))))
            readonly property real cardW: Math.min(sheet.small ? 300 : 400, room / count)
            Text { x: sheet.edgeAt(48) + 34; y: 34; text: "Jump back in"; color: Theme.text; font.family: Theme.font; font.pixelSize: 25; font.weight: Font.DemiBold }
            Text {
                x: sheet.width - width - 40
                y: 38
                text: "Big screen"
                color: bigHit.containsMouse ? Theme.text : Theme.accentLight
                font.family: Theme.font
                font.pixelSize: 20
                font.weight: Font.DemiBold
                MouseArea { id: bigHit; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Ui.openBig() }
            }
            Repeater {
                model: body.games.slice(0, cards.count)
                delegate: Item {
                    id: game
                    required property var modelData
                    required property int index
                    readonly property bool need: Apps.windowsOnly[String(modelData.appid)] === true
                    x: cards.foot + index * cards.cardW
                    y: cards.y0
                    width: cards.cardW + cards.lean - 14
                    height: cards.picH + 60
                    SlantBox { id: plate; width: parent.width; height: cards.picH; slant: cards.lean; round: 12; color: Qt.hsla(sheet.start.hueOf(game.modelData.appid), 0.35, 0.34, 1); color2: Qt.hsla(sheet.start.hueOf(game.modelData.appid), 0.4, 0.2, 1) }
                    SlantBox { id: cut; width: plate.width; height: plate.height; slant: cards.lean; round: 12; color: "white"; visible: false; layer.enabled: true }
                    Image {
                        id: gpic
                        anchors.fill: plate
                        source: sheet.start.fileUrl(game.modelData.hero || game.modelData.art || game.modelData.poster || "")
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        sourceSize.width: 1000
                        visible: false
                    }
                    MultiEffect { anchors.fill: plate; source: gpic; visible: gpic.status === Image.Ready; maskEnabled: true; maskSource: cut; maskThresholdMin: 0.5; maskSpreadAtMin: 1; brightness: gameHit.containsMouse ? 0.08 : 0 }
                    Icon { anchors.centerIn: plate; visible: gpic.status !== Image.Ready; facet: "controller"; size: 44; tint: "#ffffff" }
                    SlantBox { anchors.fill: plate; visible: gameHit.containsMouse; slant: cards.lean; round: 12; color: "transparent"; edge: Theme.accent }
                    Text { x: -4; y: cards.picH + 8; width: cards.cardW - 16; text: game.modelData.name || ""; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 21; font.weight: Font.DemiBold; elide: Text.ElideRight }
                    Text { x: -4; y: cards.picH + 34; width: cards.cardW - 16; text: [game.modelData.when || "", game.need ? "needs Windows" : ""].filter(x => x !== "").join(", "); textFormat: Text.PlainText; color: game.need ? Theme.warn : Theme.dim; font.family: Theme.font; font.pixelSize: 17; elide: Text.ElideRight }
                    MouseArea { id: gameHit; anchors.fill: parent; anchors.leftMargin: cards.lean * 0.4; anchors.rightMargin: cards.lean * 0.5; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sheet.start.play(game.modelData) }
                }
            }
        }

        // ---- your recent files: plates in a row, under the games; what the search found, or
        // with no games to show, down the slant
        readonly property bool inRow: games.length > 0
        readonly property var files: sheet.searching ? sheet.start.found : sheet.start.files
        readonly property real filesY: inRow ? cards.y0 + cards.picH + 74 : 34
        Text {
            visible: body.files.length > 0
            x: sheet.edgeAt(body.filesY + 14) + 34
            y: body.filesY
            text: sheet.searching ? "Files" : "Recent files"
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: body.inRow ? 21 : 25
            font.weight: Font.DemiBold
        }
        Text {
            visible: body.files.length === 0 && !body.inRow
            x: sheet.edgeAt(60) + 34
            y: 42
            width: sheet.width - x - 40
            wrapMode: Text.WordWrap
            text: sheet.searching ? "No files match." : "Games you play and files you open show up here."
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 20
        }
        Repeater {
            id: plates
            readonly property int plateH: 68
            readonly property real lean: plateH * sheet.k
            readonly property real x0: sheet.edgeAt(body.filesY + 34 + plateH) + 22
            readonly property int across: Math.max(1, Math.min(4, Math.floor((sheet.width - 40 - lean - x0) / 270)))
            readonly property real plateW: (sheet.width - 40 - lean - x0) / Math.min(across, Math.max(1, body.files.length))
            model: body.inRow ? body.files.slice(0, across) : body.files.slice(0, Math.floor((sheet.deckH - 170) / 76))
            delegate: Item {
                id: it
                required property var modelData
                required property int index
                y: body.inRow ? body.filesY + 34 : body.filesY + 48 + index * 76
                x: body.inRow ? plates.x0 + index * plates.plateW : sheet.edgeAt(y + plates.plateH) + 22
                width: (body.inRow ? Math.min(420, plates.plateW) : Math.min(560, sheet.width - 60 - x - plates.lean)) + plates.lean - 8
                height: plates.plateH
                SlantBox { anchors.fill: parent; slant: plates.lean; round: 9; color: fileHit.containsMouse ? Theme.plateHover : Theme.glassKey }
                Icon { id: filePic; x: plates.lean + 14; anchors.verticalCenter: parent.verticalCenter; facet: sheet.start.kindIcon(it.modelData.kind || ""); size: 26 }
                Column {
                    anchors.left: filePic.right
                    anchors.leftMargin: 14
                    anchors.right: parent.right
                    anchors.rightMargin: plates.lean + 4
                    anchors.verticalCenter: parent.verticalCenter
                    Text { width: parent.width; text: it.modelData.name || ""; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 19; font.weight: Font.DemiBold; elide: Text.ElideMiddle }
                    Text { width: parent.width; text: [it.modelData.folder || "", it.modelData.when || ""].filter(x => x !== "").join(", "); textFormat: Text.PlainText; color: Theme.dim; font.family: Theme.font; font.pixelSize: 16; elide: Text.ElideRight }
                }
                MouseArea { id: fileHit; anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sheet.start.openFile(it.modelData) }
            }
        }

        // ---- 3.5: you, beside the power: opens your account
        Item {
            id: you
            readonly property int h: powerRow.tight ? 42 : 48
            visible: Ui.face !== "" && x > sheet.edgeAt(sheet.deckH - 10) + 20
            x: powerRow.x - width - 14
            y: powerRow.y
            width: youPic.width + youName.width + 52
            height: h
            SlantBox { anchors.fill: parent; round: 9; color: youHit.containsMouse ? Theme.plateHover : "transparent" }
            FacePic { id: youPic; height: you.h; width: Math.round(you.h * 1.5); slant: Math.round(height * 0.55); round: 8; source: Ui.face }
            Text { id: youName; x: youPic.width + 14; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 220); text: Ui.accountName; textFormat: Text.PlainText; elide: Text.ElideRight; color: Theme.text; font.family: Theme.font; font.pixelSize: powerRow.tight ? 17 : 21; font.weight: Font.DemiBold }
            MouseArea { id: youHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Ui.launcherOpen = false; Ui.openSettings("account"); } }
        }

        // ---- power, at the bottom right
        Row {
            id: powerRow
            readonly property bool tight: sheet.width < 2300
            x: sheet.width - width - 26
            y: sheet.deckH - height - 20
            spacing: -12
            Repeater {
                model: [["Lock", "lock", "lock"], ["Sleep", "sleep", "sleep"], ["Sign out", "logout", "logout"], ["Restart", "restart", "restart"], ["Windows", "windows", "windows"], ["Shut down", "shutdown", "power"]]
                delegate: Item {
                    id: pw
                    required property var modelData
                    width: words.width + (powerRow.tight ? 46 : 62)
                    height: powerRow.tight ? 42 : 48
                    SlantBox { anchors.fill: parent; round: 9; color: pwHit.pressed ? Theme.accent : pwHit.containsMouse ? Theme.plateHover : Theme.plateLight; color2: pwHit.pressed || pwHit.containsMouse ? color : Theme.plateLight2 }
                    Row {
                        id: words
                        anchors.centerIn: parent
                        spacing: 9
                        Icon { visible: !powerRow.tight; anchors.verticalCenter: parent.verticalCenter; facet: pw.modelData[2]; size: 18; tint: pwHit.pressed ? "#ffffff" : "transparent" }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: pw.modelData[0]; color: pwHit.pressed ? "#ffffff" : Theme.text; font.family: Theme.font; font.pixelSize: powerRow.tight ? 16 : 19; font.weight: Font.DemiBold }
                    }
                    MouseArea { id: pwHit; anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sheet.start.power(pw.modelData[1]) }
                }
            }
        }
    }
    }
}
