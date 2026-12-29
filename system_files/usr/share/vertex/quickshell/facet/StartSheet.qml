import QtQuick
import QtQuick.Effects
import "lib/logic.js" as Logic

// Alloy's Start: a dark sheet that comes in from the left with its edge on the
// taskbar's slant. Your apps by what they're for (the technical ones behind "Tools", 1.4), in columns that stop at the slant; your
// recent files and games on a light strip beside it; power along the bottom. Typing
// turns it into a list of what matches. (Greg picked it from mock-ups, Dec 27.)
// The logic is Launcher.qml's: `start` is that window.
Item {
    id: sheet
    required property var start
    property alias input: field
    property alias appMenu: menu

    readonly property real k: 0.55                       // the slant: this far left for each pixel down
    readonly property real topW: Math.min(width * 0.8, Math.max(height * k + 860, width * 0.58))
    readonly property int stripW: 440
    readonly property int pad: 60
    readonly property int listTop: 268
    readonly property bool searching: start.query !== ""
    function edgeAt(y) { return topW - y * k; }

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
        var sizes = [[78, 340], [68, 330], [62, 300], [62, 270], [56, 270], [50, 270], [45, 270], [41, 270], [37, 270]];      // row height, column width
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
        var out = [], col = 0, y = listTop, missed = 0, bottom = height - 96;
        function floor(c) { return Math.min(bottom, (topW - (pad + (c + 1) * colW)) / k); }
        for (var g = 0; g < groups.length; g++) {
            var l = groups[g];
            if (l.length === 0) continue;
            // under the last group if it all fits there, else the next column
            if (stack && y > listTop && y + 30 + 38 + l.length * h <= floor(col)) y += 30;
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
    // 2.0: your last games as big pictures under the apps, where there's room for them
    readonly property real appsEnd: plan.rows.reduce((m, r) => Math.max(m, r.y + (r.head !== undefined ? 38 : plan.h)), listTop)
    readonly property real cardsTop: Math.max(appsEnd + 74, height - 96 - 286)
    readonly property bool cards: !searching && start.games.length > 0 && height - 96 - cardsTop >= 262
    readonly property var apps: plan.rows.filter(r => r.app !== undefined)
    readonly property var found: searching ? start.results.slice(0, Math.max(3, Math.floor((height - 460) / 58))) : []

    // arrow keys: up and down the columns, left and right to the row beside it
    function first() { return searching || apps.length === 0 ? 0 : apps[tools && apps.length > 1 ? 1 : 0].index; }
    function step(dx, dy) {
        if (searching) { start.selected = Math.max(0, Math.min(found.length - 1, start.selected + dy + dx)); return; }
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

    // it slides in along its own slant
    property real slide: 0
    NumberAnimation { id: come; target: sheet; property: "slide"; from: Theme.reduceMotion ? 0 : -120; to: 0; duration: Theme.reduceMotion ? 0 : 260; easing.type: Easing.OutQuint }
    NumberAnimation { id: fade; target: sheet; property: "opacity"; from: Theme.reduceMotion ? 1 : 0; to: 1; duration: Theme.motionFast }
    function enter() { menu.app = null; come.restart(); fade.restart(); }

    MouseArea {      // clicks beside the sheet close it, clicks on it don't
        anchors.fill: parent
        onClicked: mouse => { if (mouse.x > sheet.edgeAt(mouse.y) + sheet.stripW) Ui.launcherOpen = false; }
    }

    Item {
        id: body
        x: sheet.slide
        width: parent.width
        height: parent.height

        Repeater {      // 2.0: a soft shadow beside the sheet
            model: 6
            SlantBox {
                required property int index
                x: sheet.topW - sheet.height * sheet.k + sheet.stripW      // (only beside it: the sheet is glass)
                width: 6 + index * 7 + slant
                height: parent.height
                slant: sheet.height * sheet.k
                color: Qt.rgba(0.04, 0.07, 0.09, 0.045)
            }
        }
        SlantBox {      // the light strip
            x: sheet.topW - sheet.height * sheet.k
            width: sheet.stripW + slant
            height: parent.height
            slant: sheet.height * sheet.k
            color: Theme.sheetTop
            color2: Theme.sheetBottom
        }
        SlantBox {      // its polished edge
            x: sheet.topW - sheet.height * sheet.k + sheet.stripW - 5
            width: 5 + slant
            height: parent.height
            slant: sheet.height * sheet.k
            color: Theme.rail
            color2: Theme.rail2
        }
        SlantBox {
            width: sheet.topW
            height: parent.height
            slant: sheet.height * sheet.k
            flatLeft: true
            color: Theme.deepTop
            color2: Theme.deepBottom
        }
        Grain { width: sheet.topW; height: parent.height; slantRight: sheet.height * sheet.k; strength: 0; sheen: Theme.gloss }
        SlantBox {      // a metal rail between the two sheets of glass
            x: sheet.topW - sheet.height * sheet.k - 4
            width: 10 + slant
            height: parent.height
            slant: sheet.height * sheet.k
            color: Theme.metalTop
            color2: Theme.metalBottom
        }

        Text {
            x: sheet.pad
            y: 56
            text: "What are you opening?"
            color: Theme.plateText
            font.family: Theme.font
            font.pixelSize: 48
            font.weight: Font.DemiBold
        }
        TextInput {
            id: field
            x: sheet.pad
            y: 136
            width: Math.min(900, sheet.edgeAt(200) - sheet.pad - 80)
            height: 44
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.plateText
            selectionColor: Theme.accent
            font.family: Theme.font
            font.pixelSize: 28
            clip: true
            onTextChanged: { Ui.launcherShown = text; sheet.start.typed(text); }
            Keys.onPressed: event => sheet.start.keys(event, text)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text === ""
                text: "Just start typing"
                color: "#a9b6bc"
                font: field.font
            }
        }
        Rectangle { x: sheet.pad; y: 186; width: field.width; height: 2; radius: 1; color: field.text === "" ? "#71828a" : Theme.pal.light }

        // ---- every app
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
            x: sheet.pad
            y: sheet.height - 96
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
            function show(a, p) { app = a; x = Math.max(20, p.x - 10); y = Math.min(p.y - 6, sheet.height - 180); }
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

        // ---- what matches
        Column {
            visible: sheet.searching
            x: sheet.pad
            y: 236
            width: Math.min(640, sheet.edgeAt(sheet.height - 110) - sheet.pad - 30)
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
                visible: sheet.start.results.length === 0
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

        // ---- the last games you played, as pictures on the slant
        Item {
            id: cards
            visible: sheet.cards
            x: sheet.pad
            y: sheet.cardsTop
            readonly property real room: sheet.edgeAt(y + 262) - sheet.pad - 40
            readonly property int count: Math.min(sheet.start.games.length, room > 1000 ? 4 : 3)
            readonly property int picH: 172
            readonly property real lean: picH * sheet.k
            readonly property real cardW: Math.min(360, (room - lean) / Math.max(1, count))
            Text { text: "Keep playing"; color: Theme.pal.light; font.family: Theme.font; font.pixelSize: 21; font.weight: Font.DemiBold }
            Text {
                x: 150
                text: "Big screen"
                color: bigHit.containsMouse ? Theme.plateText : Theme.plateDim
                font.family: Theme.font
                font.pixelSize: 19
                font.weight: Font.Medium
                MouseArea { id: bigHit; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Ui.openBig() }
            }
            Repeater {
                model: sheet.cards ? sheet.start.games.slice(0, cards.count) : []
                delegate: Item {
                    id: game
                    required property var modelData
                    required property int index
                    readonly property bool need: Apps.windowsOnly[String(modelData.appid)] === true
                    x: index * cards.cardW
                    y: 42
                    width: cards.cardW + cards.lean - 14
                    height: 220
                    SlantBox { id: plate; width: parent.width; height: cards.picH; slant: cards.lean; round: 12; flatLeft: game.index === 0; loose: true; color: Qt.hsla(sheet.start.hueOf(game.modelData.appid), 0.35, 0.34, 1); color2: Qt.hsla(sheet.start.hueOf(game.modelData.appid), 0.4, 0.2, 1) }
                    SlantBox { id: cut; width: plate.width; height: plate.height; slant: cards.lean; round: 12; flatLeft: game.index === 0; loose: true; color: "white"; visible: false; layer.enabled: true }
                    Image {
                        id: gpic
                        anchors.fill: plate
                        source: sheet.start.fileUrl(game.modelData.hero || game.modelData.art || game.modelData.poster || "")
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        sourceSize.width: 700
                        visible: false
                    }
                    MultiEffect { anchors.fill: plate; source: gpic; visible: gpic.status === Image.Ready; maskEnabled: true; maskSource: cut; maskThresholdMin: 0.5; maskSpreadAtMin: 1; brightness: gameHit.containsMouse ? 0.08 : 0 }
                    Icon { anchors.centerIn: plate; visible: gpic.status !== Image.Ready; facet: "controller"; size: 44; tint: "#ffffff" }
                    SlantBox { anchors.fill: plate; visible: gameHit.containsMouse; slant: cards.lean; round: 12; flatLeft: game.index === 0; loose: true; color: "transparent"; edge: "#ffffff" }
                    Text { x: game.index === 0 ? 2 : 6; y: cards.picH + 10; width: cards.cardW - 24; text: game.modelData.name || ""; textFormat: Text.PlainText; color: Theme.plateText; font.family: Theme.font; font.pixelSize: 22; font.weight: Font.DemiBold; elide: Text.ElideRight }
                    Text { x: game.index === 0 ? 2 : 6; y: cards.picH + 38; width: cards.cardW - 24; text: [game.modelData.when || "", game.need ? "needs Windows" : ""].filter(x => x !== "").join(", "); color: game.need ? "#fbbf24" : Theme.plateDim; font.family: Theme.font; font.pixelSize: 17; elide: Text.ElideRight }
                    MouseArea { id: gameHit; anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: cards.lean * 0.6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sheet.start.play(game.modelData) }
                }
            }
        }

        // ---- on the light strip: files, then games
        readonly property var side: {
            var out = [];
            var files = sheet.searching ? sheet.start.found : sheet.start.files;
            var games = sheet.searching || sheet.cards ? [] : sheet.start.games.slice(0, 4);
            if (files.length > 0) { out.push({ head: sheet.searching ? "Files" : "Pick up where you left off", h: 44 }); files.forEach(f => out.push({ file: f, h: 66 })); }
            if (games.length > 0) { out.push({ head: "Games", h: files.length > 0 ? 66 : 40, big: true }); games.forEach(g => out.push({ game: g, h: 74 })); }
            var total = out.reduce((n, r) => n + r.h, 0), y = Math.max(40, sheet.height - 36 - total);
            out.forEach(r => { r.y = y; y += r.h; });
            return out;
        }
        Repeater {
            model: body.side
            delegate: Item {
                id: it
                required property var modelData
                readonly property var g: modelData.game || null
                readonly property var f: modelData.file || null
                y: modelData.y
                x: sheet.edgeAt(y) + 34
                height: modelData.h
                width: sheet.stripW - 60 - height * sheet.k
                SlantBox { visible: sideHit.containsMouse && sideHit.enabled; x: -26 - height * sheet.k; width: sheet.stripW - 6; height: parent.height; slant: height * sheet.k; color: Theme.plateHover }
                Text {
                    visible: it.modelData.head !== undefined
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    text: it.modelData.head || ""
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 21
                    font.weight: Font.DemiBold
                }
                Text {      // Big screen
                    visible: it.modelData.big === true
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8
                    text: "Big screen"
                    color: Theme.accentLight
                    font.family: Theme.font
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: Ui.openBig() }
                }
                Icon { id: filePic; visible: it.f !== null; anchors.verticalCenter: parent.verticalCenter; facet: it.f ? sheet.start.kindIcon(it.f.kind || "") : ""; size: 28 }
                Rectangle {
                    id: gamePic
                    visible: it.g !== null
                    anchors.verticalCenter: parent.verticalCenter
                    width: 96
                    height: 46
                    clip: true
                    color: it.g ? Qt.hsla(sheet.start.hueOf(it.g.appid), 0.3, 0.32, 1) : "transparent"
                    Image { anchors.fill: parent; source: it.g ? sheet.start.fileUrl(it.g.art || it.g.hero || it.g.poster || "") : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false; sourceSize.width: 240; visible: status === Image.Ready }
                }
                Column {
                    visible: it.f !== null || it.g !== null
                    anchors.left: it.g ? gamePic.right : filePic.right
                    anchors.leftMargin: 14
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    Text { width: parent.width; text: it.f ? it.f.name || "" : it.g ? it.g.name || "" : ""; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 21; font.weight: Font.DemiBold; elide: it.f ? Text.ElideMiddle : Text.ElideRight }
                    Text {
                        readonly property bool need: it.g !== null && Apps.windowsOnly[String(it.g.appid)] === true
                        width: parent.width
                        text: it.f ? [it.f.folder || "", it.f.when || ""].filter(x => x !== "").join(", ") : it.g ? [it.g.when || "", need ? "needs Windows" : ""].filter(x => x !== "").join(", ") : ""
                        color: need ? Theme.warn : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 17
                        elide: Text.ElideRight
                    }
                }
                MouseArea { id: sideHit; z: -1; enabled: it.f !== null || it.g !== null; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: it.g ? sheet.start.play(it.g) : sheet.start.openFile(it.f) }
            }
        }

        // ---- power, along the bottom
        Row {
            x: sheet.pad - 20
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 18
            spacing: -20
            Repeater {
                model: [["Lock", "lock"], ["Sleep", "sleep"], ["Sign out", "logout"], ["Restart", "restart"], ["Windows", "windows"], ["Shut down", "shutdown"]]
                delegate: Item {
                    id: pw
                    required property var modelData
                    required property int index
                    width: label.implicitWidth + (sheet.edgeAt(sheet.height) < 900 ? 48 : 74)
                    height: 54
                    SlantBox { anchors.fill: parent; flatLeft: pw.index === 0; loose: true; color: pwHit.pressed ? Theme.accentOnDark : pwHit.containsMouse ? Qt.rgba(1, 1, 1, 0.26) : Qt.rgba(1, 1, 1, 0.14) }
                    Text { id: label; anchors.centerIn: parent; anchors.horizontalCenterOffset: pw.index === 0 ? -8 : 0; text: pw.modelData[0]; color: Theme.plateText; font.family: Theme.font; font.pixelSize: sheet.edgeAt(sheet.height) < 900 ? 17 : 20; font.weight: Font.Medium }
                    MouseArea { id: pwHit; anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sheet.start.power(pw.modelData[1]) }
                }
            }
        }
    }
}
