import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Phone link (2.10; Greg picked "Plates" from five mock-ups): your phone on slanted plates, all
// at once. Its name, battery and signal on metal; its newest photos; your messages (a click opens
// the whole conversation) and notifications on dark glass, with a box to answer in; what's playing
// on it; and a place to drop files. One window per paired phone, opened from the phone on the
// taskbar or from Settings > Phone link. Esc or × closes it.
// Everything comes from KDE Connect through phone-live.py, which runs only while this is open.
// An iPhone gives a PC no messages, notifications or photos: it gets the two plates it can fill.
PanelWindow {
    id: win

    required property var modelData
    readonly property var ph: Phone.byId(modelData)      // modelData: the phone's id
    readonly property bool iphone: String(ph.name).toLowerCase().indexOf("iphone") >= 0 || String(ph.name).toLowerCase().indexOf("ipad") >= 0
    readonly property bool there: ph.reachable === true
    readonly property var others: Phone.list.filter(p => p.id !== ph.id)
    readonly property int sw: win.screen ? win.screen.width : 1920
    readonly property int sh: win.screen ? win.screen.height : 1080
    // drawn for a big screen, and made smaller to fit any other
    readonly property int fullW: iphone ? 1400 : 1900
    readonly property int fullH: iphone ? 320 : 900
    readonly property real fit: Math.min(1, (sw - 60) / fullW, (sh - Theme.barHeight - 60) / fullH)
    readonly property int edge: 44                       // room for the shadows
    readonly property color ink: Theme.plateText
    readonly property color soft: Theme.plateDim

    visible: Phone.isShown(modelData)
    // No anchors: the compositor puts the window in the middle of the screen.
    implicitWidth: Math.round(fullW * fit) + edge * 2
    implicitHeight: Math.round(fullH * fit) + edge * 2
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-phone"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // the glass plates, for the blur behind them
    Region {
        id: glassAreas
        regions: [photosGlass, talkGlass, toolsGlass]
        GlassShape { id: photosGlass; on: photosPlate.visible; left: board.x + photosPlate.x * win.fit; top: board.y + photosPlate.y * win.fit; w: photosPlate.width * win.fit; h: photosPlate.height * win.fit; slant: photosPlate.slant * win.fit }
        GlassShape { id: talkGlass; on: talkPlate.visible; left: board.x + talkPlate.x * win.fit; top: board.y + talkPlate.y * win.fit; w: talkPlate.width * win.fit; h: talkPlate.height * win.fit; slant: talkPlate.slant * win.fit }
        GlassShape { id: toolsGlass; left: board.x + toolsPlate.x * win.fit; top: board.y + toolsPlate.y * win.fit; w: toolsPlate.width * win.fit; h: toolsPlate.height * win.fit; slant: toolsPlate.slant * win.fit }
    }
    BackgroundEffect.blurRegion: Theme.glass && visible && !settle.running ? glassAreas : null
    Timer { id: settle; interval: Theme.reduceMotion ? 1 : 420 }

    onVisibleChanged: {
        if (!visible) return;
        open = ""; tab = "messages"; note = null; page = 0; word = "";
        settle.restart();
        keys.forceActiveFocus();
    }
    function shut() { Phone.toggle(win.modelData); }
    function act(cmd, said) { if (!win.there) return; Phone.act([cmd, win.ph.id]); if (said) tell(said); }
    property string word: ""                             // what was just done, for a moment
    function tell(t) { word = t; wordTime.restart(); }
    Timer { id: wordTime; interval: 4000; onTriggered: win.word = "" }

    // ── what the phone says ──
    property bool ready: false
    property var chats: []
    property var notes: []
    property var talk: ({ id: "", name: "", more: false, list: [] })
    property var song: ({ title: "", artist: "", app: "", playing: false, art: "" })
    property var pics: []
    property string picState: "looking"
    property string net: ""
    property int bars: -1
    property string tab: "messages"
    property string open: ""                             // the conversation that's open
    property var note: null                              // the notification you're answering
    property int page: 0

    function ask(o) { live.write(JSON.stringify(o) + "\n"); }
    function heard(line) {
        var d;
        try { d = JSON.parse(line); } catch (e) { return; }
        if (d.t === "chats") { chats = d.list; ready = d.ready; }
        else if (d.t === "talk") { if (d.id === open) talk = d; }
        else if (d.t === "notes") { notes = d.list; if (note && !d.list.some(n => n.id === note.id)) note = null; }
        else if (d.t === "song") song = d;
        else if (d.t === "photos") { pics = d.list; picState = d.state; if (page * 4 >= pics.length) page = 0; }
        else if (d.t === "signal") { net = d.net; bars = d.bars; }
        else if (d.t === "said" && !d.ok) tell(d.why);
        else if (d.t === "said" && note && note.id === d.id) { note = null; tell("Answer sent"); }
    }
    function openTalk(id) {
        var c = chats.filter(x => x.id === id)[0];
        talk = { id: id, name: c ? c.name : "", more: false, list: [] };
        open = id;
        ask({ c: "talk", id: id });
        box.forceActiveFocus();
    }
    function back() { open = ""; ask({ c: "talk", id: "" }); keys.forceActiveFocus(); }
    Process {
        id: live
        running: win.visible && win.there && !win.iphone && !again.running
        command: ["/usr/libexec/facet/phone-live.py", win.modelData]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => win.heard(String(line)) }
        onExited: if (win.visible && win.there) again.restart()
    }
    Timer { id: again; interval: 3000 }

    function appFacet(app) {
        var a = String(app).toLowerCase();
        if (a.indexOf("mail") >= 0 || a.indexOf("outlook") >= 0) return "mail";
        if (a.indexOf("steam") >= 0) return "store";
        if (a.indexOf("phone") >= 0 || a.indexOf("call") >= 0 || a.indexOf("dialer") >= 0) return "phone";
        if (a.indexOf("photo") >= 0 || a.indexOf("camera") >= 0) return "photo";
        if (a.indexOf("music") >= 0 || a.indexOf("spotify") >= 0) return "music";
        if (a.indexOf("calendar") >= 0) return "calendar";
        return "chat";
    }
    function when(ms) {
        var d = new Date(ms);
        var now = new Date();
        if (d.toDateString() === now.toDateString()) return (Theme.clock24 ? d.getHours() : (d.getHours() + 11) % 12 + 1) + ":" + ("0" + d.getMinutes()).slice(-2);
        return Qt.formatDateTime(d, now - d < 6 * 86400000 ? "ddd" : "MMM d");
    }
    readonly property var tones: [["#d98a5f", "#a85a33"], ["#2f8f9d", "#0b6878"], ["#7d8b94", "#54616a"], ["#8a6fb0", "#5d4684"], ["#b58a2e", "#806015"], ["#4f8a5b", "#2f6240"]]
    function tone(name) { var h = 0, s = String(name); for (var i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) % 9973; return tones[h % tones.length]; }
    function letter(name) { var m = String(name).match(/[A-Za-z\u00c0-\u024f\u0370-\u04ff]/); return m ? m[0].toUpperCase() : "#"; }

    // ── the pieces ──
    component Words: Text { textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 19; font.weight: Font.DemiBold; elide: Text.ElideRight }
    component Small: Words { font.pixelSize: 17; font.weight: Font.Medium; color: Theme.dim }
    // a plate, with its shadow; it comes in from the side, one after the other
    component Plate: Item {
        id: pl
        property color high: Theme.glassSheet
        property color low: Theme.glassSheet2
        property color rim: Theme.light ? "#ffffff" : Theme.glint
        property int turn: 0
        readonly property real slant: Math.round(height * 0.55)
        property real away: 0
        opacity: 1 - away
        transform: Translate { x: pl.away * 260; y: -pl.away * 65 * Theme.leanBy }
        SequentialAnimation {
            running: win.visible && !Theme.reduceMotion
            PropertyAction { target: pl; property: "away"; value: 1 }
            PauseAnimation { duration: pl.turn * 45 }
            NumberAnimation { target: pl; property: "away"; to: 0; duration: 260; easing.type: Easing.OutQuint }
        }
        // where the plate's slanted sides are at a height
        function west(at) { return slant * (1 - at / height); }
        function east(at) { return width - slant * at / height; }
        Repeater {
            model: 7
            SlantBox {
                required property int index
                readonly property int d: 3 + index * 6
                x: -d; y: -d + 8
                width: pl.width + d * 2; height: pl.height + d * 2
                slant: pl.slant; loose: true; round: 12 + d; metal: false
                color: Qt.rgba(0.02, 0.05, 0.07, 0.036)
            }
        }
        SlantBox { anchors.fill: parent; slant: pl.slant; round: 12; metal: false; color: pl.high; color2: pl.low; edge: pl.rim }
    }
    component Key: Item {
        id: ky
        property string text
        property string icon
        property bool main: false
        property bool dark: false
        signal clicked()
        width: keyRow.width + 48
        height: 46
        opacity: enabled ? 1 : 0.45
        SlantBox {
            anchors.fill: parent
            slant: 17
            round: 7
            color: ky.main ? (keyArea.containsMouse ? Qt.lighter(Theme.accentOnDark, 1.12) : Theme.accentOnDark) : ky.dark ? Qt.rgba(1, 1, 1, keyArea.containsMouse ? 0.22 : 0.12) : keyArea.containsMouse ? Qt.lighter(Theme.plateLight, 1.06) : Theme.plateLight
            color2: ky.main ? Qt.darker(Theme.accentOnDark, 1.25) : ky.dark ? color : Theme.plateLight2
        }
        Row {
            id: keyRow
            anchors.centerIn: parent
            spacing: 10
            Icon { visible: ky.icon !== ""; facet: ky.icon; size: 20; anchors.verticalCenter: parent.verticalCenter; tint: ky.main || ky.dark ? "#ffffff" : Theme.text }
            Words { visible: ky.text !== ""; text: ky.text; font.pixelSize: 17; anchors.verticalCenter: parent.verticalCenter; color: ky.main || ky.dark ? "#ffffff" : Theme.text }
        }
        Accessible.role: Accessible.Button
        Accessible.name: ky.text
        MouseArea { id: keyArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ky.clicked() }
    }
    component Tile: Item {
        id: tl
        property string text
        property string icon
        signal clicked()
        height: 104
        opacity: enabled ? 1 : 0.45
        SlantBox { anchors.fill: parent; slant: 40; round: 9; color: tileArea.containsMouse ? Qt.lighter(Theme.plateLight, 1.06) : Theme.plateLight; color2: Theme.plateLight2 }
        Column {
            anchors.centerIn: parent
            spacing: 6
            Icon { facet: tl.icon; size: 27; anchors.horizontalCenter: parent.horizontalCenter; tint: Theme.text }
            Words { text: tl.text; font.pixelSize: 17; anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, tl.width - 56) }
        }
        Accessible.role: Accessible.Button
        Accessible.name: tl.text
        MouseArea { id: tileArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tl.clicked() }
    }
    // a picture cut to the slant (without a graphics card: plain, in the middle)
    component Pic: Item {
        id: pc
        property string file
        property real slant: height * 0.55
        readonly property bool soft: GraphicsInfo.api === GraphicsInfo.Software
        readonly property bool ok: img.status === Image.Ready
        SlantBox { anchors.fill: parent; slant: pc.slant; round: 9; metal: false; color: Theme.over(0.10) }
        SlantBox { id: cut; anchors.fill: parent; slant: pc.slant; round: 9; metal: false; color: "#ffffff"; visible: false; layer.enabled: !pc.soft }
        Image {
            id: img
            anchors.centerIn: parent
            width: pc.soft ? pc.width - pc.slant : pc.width
            height: pc.height
            source: pc.file === "" ? "" : pc.file.indexOf("file:") === 0 ? pc.file : "file://" + pc.file.split("/").map(encodeURIComponent).join("/")
            sourceSize.width: 760
            autoTransform: true
            asynchronous: true
            cache: false
            fillMode: Image.PreserveAspectCrop
            visible: pc.soft
        }
        MultiEffect { anchors.fill: parent; visible: !pc.soft && pc.ok; source: img; maskEnabled: true; maskSource: cut; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
    }
    component Face: Item {
        id: fc
        property string name
        property string icon                 // an app's instead of a letter
        readonly property var pair: win.tone(name)
        width: 67; height: 56
        SlantBox { anchors.fill: parent; slant: 17; round: 7; color: fc.icon !== "" ? "#5c6972" : fc.pair[0]; color2: fc.icon !== "" ? "#414c53" : fc.pair[1] }
        Words { visible: fc.icon === ""; anchors.centerIn: parent; text: win.letter(fc.name); color: "#ffffff"; font.pixelSize: 30; font.weight: Font.Bold }
        Icon { visible: fc.icon !== ""; anchors.centerIn: parent; facet: fc.icon || "chat"; size: 26; tint: "#ffffff" }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        // the arrows pick a conversation, Enter opens it
        property int pick: -1
        readonly property bool picking: activeFocus && win.open === "" && win.tab === "messages"
        onActiveFocusChanged: if (!activeFocus) pick = -1
        function go(by) { if (!picking || win.chats.length === 0) return; pick = Math.max(0, Math.min(win.chats.length - 1, pick + by)); chatList.positionViewAtIndex(pick, ListView.Contain); }
        Keys.onDownPressed: go(1)
        Keys.onUpPressed: go(-1)
        Keys.onReturnPressed: if (picking && win.chats[pick]) win.openTalk(win.chats[pick].id)
        Keys.onEnterPressed: if (picking && win.chats[pick]) win.openTalk(win.chats[pick].id)
        Keys.onEscapePressed: { if (win.open !== "") win.back(); else win.shut(); }
    }

    Item {
        id: board
        x: win.edge
        y: win.edge
        width: win.fullW
        height: win.fullH
        scale: win.fit
        transformOrigin: Item.TopLeft

        // ── the phone itself ──
        Plate {
            id: phonePlate
            x: win.iphone ? 0 : 300
            width: 560
            height: 320
            high: Theme.metalTop
            low: Theme.metalBottom
            Grain { anchors.fill: parent; slantLeft: phonePlate.slant; slantRight: phonePlate.slant; strength: Theme.grain * 0.7; sheen: Theme.sheen * 0.5 }
            Column {
                x: phonePlate.west(0) + 20
                y: 30
                width: phonePlate.width - phonePlate.slant - 24
                spacing: 6
                Words { width: parent.width; text: win.ph.name || "Phone"; font.pixelSize: 38; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 24 }
                Small { x: -26; width: parent.width; text: !win.there ? "Not nearby right now" : win.ph.charging ? "Connected, charging" : "Connected" }
                Row {
                    x: -50
                    height: 34
                    spacing: 12
                    visible: win.there
                    Item {
                        visible: win.ph.battery >= 0
                        width: 50; height: 22
                        anchors.verticalCenter: parent.verticalCenter
                        SlantBox { anchors.fill: parent; slant: 7; round: 3; metal: false; color: Theme.over(0.18) }
                        SlantBox { width: Math.max(12, parent.width * win.ph.battery / 100); height: parent.height; slant: 7; round: 3; metal: false; color: win.ph.battery <= 15 && !win.ph.charging ? "#b9532c" : Theme.accentOnDark }
                    }
                    Words { visible: win.ph.battery >= 0; text: win.ph.battery + "%"; font.pixelSize: 18; anchors.verticalCenter: parent.verticalCenter }
                    Small { visible: win.net !== ""; text: win.net; anchors.verticalCenter: parent.verticalCenter }
                    Row {
                        visible: win.bars >= 0
                        spacing: 3
                        height: 20
                        anchors.verticalCenter: parent.verticalCenter
                        Repeater { model: 4; Rectangle { required property int index; width: 5; height: 8 + index * 4; radius: 1; anchors.bottom: parent ? parent.bottom : undefined; color: index < win.bars ? Theme.text : Theme.over(0.22) } }
                    }
                }
            }
            Row {
                x: phonePlate.west(238) + 24
                y: 238
                Key { text: "Send a file"; icon: "send"; main: true; enabled: win.there; onClicked: win.act("send-pick") }
                Key { text: "Ring it"; icon: "sound"; enabled: win.there; onClicked: win.act("ring", "Ringing your phone") }
            }
        }

        // ── its newest photos ──
        Plate {
            id: photosPlate
            visible: !win.iphone
            turn: 1
            x: 720
            width: 1180
            height: 320
            Words { x: photosPlate.west(24) + 28; y: 24; text: "New photos"; font.pixelSize: 22 }
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 34
                y: 14
                spacing: 2
                Key { visible: win.pics.length > 4; icon: "next"; text: ""; onClicked: win.page = (win.page + 1) * 4 >= win.pics.length ? 0 : win.page + 1; Accessible.name: "More photos" }
                Key { text: "See all"; enabled: win.there; onClicked: win.act("photos", "Opening your phone's photos") }
                Key { icon: "close"; text: ""; onClicked: win.shut(); Accessible.name: "Close" }
            }
            Repeater {
                model: photosPlate.visible ? win.pics.slice(win.page * 4, win.page * 4 + 4) : []
                Pic {
                    id: shot
                    required property var modelData
                    required property int index
                    x: photosPlate.west(74) - 120 + 26 + index * 249
                    y: 74
                    width: 338
                    height: 218
                    slant: 120
                    file: modelData
                    HoverHandler { id: overShot }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Ui.run(["xdg-open", shot.modelData]) }
                    Key { visible: overShot.hovered; x: 18; y: parent.height - 56; text: "Keep"; icon: "save"; main: true; onClicked: { Phone.act(["keep", shot.modelData]); win.tell("Kept in Pictures, From phone"); } }
                }
            }
            Column {
                visible: win.pics.length === 0
                anchors.horizontalCenter: parent.horizontalCenter
                y: 128
                spacing: 14
                Small {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: !win.there ? "Your newest photos show here when your phone is nearby."
                          : win.picState === "off" ? "Unlock your phone, and let KDE Connect on it use your files."
                          : win.picState === "none" ? "No photos on your phone yet." : "Looking for your newest photos"
                }
                Key { anchors.horizontalCenter: parent.horizontalCenter; visible: win.there && win.picState === "off"; text: "Try again"; onClicked: { win.picState = "looking"; win.ask({ c: "photos" }); } }
            }
        }

        // ── messages and notifications ──
        Plate {
            id: talkPlate
            visible: !win.iphone
            turn: 2
            y: 338
            width: 1036
            height: 562
            high: Theme.glassDeep
            low: Theme.glassDeep2
            rim: Theme.glint
            readonly property int listTop: 70
            readonly property int listH: height - listTop - (writer.visible ? 84 : 24)

            Row {
                visible: win.open === ""
                x: talkPlate.west(36) + 18
                y: 14
                Key { dark: true; main: win.tab === "messages"; text: "Messages"; onClicked: win.tab = "messages" }
                Key { dark: true; main: win.tab === "notes"; text: "Notifications" + (win.notes.length > 0 ? " · " + win.notes.length : ""); onClicked: win.tab = "notes" }
            }
            Key { visible: win.open === "" && win.there; dark: true; x: talkPlate.east(36) - width - 18; y: 14; text: "New message"; icon: "compose"; onClicked: win.act("texts") }
            Row {
                visible: win.open !== ""
                x: talkPlate.west(36) + 18
                y: 14
                spacing: 12
                Key { dark: true; icon: "back"; text: ""; onClicked: win.back(); Accessible.name: "Back" }
                Words { text: win.talk.name; font.pixelSize: 24; color: win.ink; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 640) }
            }

            // every row stands where the plate's edge is at its height
            ListView {
                cacheBuffer: 0      // see Launcher.qml: rows made ahead, in the background, can take the desktop down
                id: chatList
                visible: win.open === "" && win.tab === "messages"
                y: talkPlate.listTop
                width: parent.width
                height: talkPlate.listH
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: ScriptModel { values: win.chats; objectProp: "id" }
                delegate: Item {
                    id: chat
                    required property var modelData
                    required property int index
                    readonly property real at: y - chatList.contentY + chatList.y + height / 2
                    width: chatList.width
                    height: 84
                    Item {
                        x: talkPlate.west(chat.at) + 2
                        width: talkPlate.width - talkPlate.slant - 4
                        height: parent.height
                        SlantBox { visible: chatArea.containsMouse || chat.modelData.unread || keys.pick === chat.index; edge: keys.pick === chat.index ? Theme.pal.light : "transparent"; x: 4; width: parent.width - 8; height: 80; y: 2; slant: 44; round: 9; metal: false; color: Qt.rgba(1, 1, 1, chatArea.containsMouse ? 0.17 : 0.10) }
                        Face { x: 46; y: 14; name: chat.modelData.name }
                        Words { x: 134; y: 15; width: parent.width - 260; text: chat.modelData.name; font.pixelSize: 21; color: win.ink }
                        Small { x: 128; y: 43; width: parent.width - 190; text: (chat.modelData.mine ? "You: " : "") + chat.modelData.text; font.pixelSize: 18; font.weight: chat.modelData.unread ? Font.DemiBold : Font.Medium; color: chat.modelData.unread ? win.ink : win.soft }
                        Small { anchors.right: parent.right; anchors.rightMargin: 34; y: 17; text: win.when(chat.modelData.time); font.pixelSize: 16; color: win.soft }
                        MouseArea { id: chatArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.openTalk(chat.modelData.id) }
                    }
                }
            }
            ListView {
                cacheBuffer: 0      // see Launcher.qml: rows made ahead, in the background, can take the desktop down
                id: noteList
                visible: win.open === "" && win.tab === "notes"
                y: talkPlate.listTop
                width: parent.width
                height: talkPlate.listH
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: ScriptModel { values: win.notes; objectProp: "id" }
                delegate: Item {
                    id: noteRow
                    required property var modelData
                    required property int index
                    readonly property real at: y - noteList.contentY + noteList.y + height / 2
                    readonly property bool picked: win.note !== null && win.note.id === modelData.id
                    width: noteList.width
                    height: 84
                    Item {
                        x: talkPlate.west(noteRow.at) + 2
                        width: talkPlate.width - talkPlate.slant - 4
                        height: parent.height
                        HoverHandler { id: overNote }
                        SlantBox { visible: overNote.hovered || noteRow.picked; x: 4; width: parent.width - 8; height: 80; y: 2; slant: 44; round: 9; metal: false; color: Qt.rgba(1, 1, 1, noteRow.picked ? 0.17 : 0.10) }
                        Face { x: 46; y: 14; icon: win.appFacet(noteRow.modelData.app) }
                        Words { x: 134; y: 15; width: parent.width - 330; text: noteRow.modelData.title || noteRow.modelData.app; font.pixelSize: 21; color: win.ink }
                        Small { x: 128; y: 43; width: parent.width - 330; text: noteRow.modelData.text.replace(/\s+/g, " "); font.pixelSize: 18; color: win.soft }
                        Small { visible: !overNote.hovered; anchors.right: parent.right; anchors.rightMargin: 34; y: 17; width: Math.min(implicitWidth, 150); text: noteRow.modelData.app; font.pixelSize: 16; color: win.soft }
                        Row {
                            visible: overNote.hovered
                            anchors.right: parent.right
                            anchors.rightMargin: 28
                            y: 18
                            Key { visible: noteRow.modelData.answer; dark: true; text: "Reply"; onClicked: { win.note = noteRow.modelData; box.forceActiveFocus(); } }
                            Key { visible: noteRow.modelData.close; dark: true; icon: "close"; text: ""; onClicked: win.ask({ c: "clear", id: noteRow.modelData.id }); Accessible.name: "Clear it" }
                        }
                    }
                }
            }
            Small {
                visible: win.open === "" && (win.tab === "messages" ? win.chats.length === 0 : win.notes.length === 0)
                x: talkPlate.slant / 2 + 40
                y: 230
                width: talkPlate.width - talkPlate.slant - 80
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                elide: Text.ElideNone
                color: win.soft
                text: !win.there ? "Bring your phone near this PC, on the same network, to see what's on it."
                      : win.tab === "notes" ? "Nothing new on your phone."
                      : win.ready ? "No texts from your phone. Open KDE Connect on it and allow it to read and send texts." : "Getting your messages"
            }

            // a whole conversation, the newest at the bottom
            ListView {
                cacheBuffer: 0      // see Launcher.qml: rows made ahead, in the background, can take the desktop down
                id: talkList
                visible: win.open !== ""
                y: talkPlate.listTop
                width: parent.width
                height: talkPlate.listH
                clip: true
                spacing: 8
                verticalLayoutDirection: ListView.BottomToTop
                boundsBehavior: Flickable.StopAtBounds
                model: ScriptModel { values: win.talk.list.slice().reverse(); objectProp: "id" }
                onAtYBeginningChanged: if (atYBeginning && visible && win.talk.more && count > 0) win.ask({ c: "older", id: win.open })
                delegate: Item {
                    id: line
                    required property var modelData
                    required property int index
                    readonly property real at: y - talkList.contentY + talkList.y + height / 2
                    readonly property bool mine: modelData.mine
                    width: talkList.width
                    height: bubble.height + (under.visible ? 22 : 0) + (over.visible ? 22 : 0)
                    Small { id: over; visible: line.modelData.who !== ""; x: bubble.x + 14; text: line.modelData.who; font.pixelSize: 15; color: win.soft }
                    Item {
                        id: bubble
                        y: over.visible ? 22 : 0
                        x: line.mine ? talkPlate.east(line.at) - width - 34 : talkPlate.west(line.at) + 34
                        width: Math.min(560, bubbleText.implicitWidth + 54)
                        height: bubbleText.height + 24
                        SlantBox { anchors.fill: parent; slant: 14; round: 9; metal: false; color: line.mine ? Theme.accentOnDark : Qt.rgba(1, 1, 1, 0.14); color2: line.mine ? Qt.darker(Theme.accentOnDark, 1.18) : color; opacity: line.modelData.state === "sending" ? 0.65 : 1 }
                        Small { id: bubbleText; x: 27; y: 12; width: bubble.width - 52; wrapMode: Text.Wrap; elide: Text.ElideNone; font.pixelSize: 18; color: "#ffffff"; text: line.modelData.text !== "" ? line.modelData.text : line.modelData.pics > 0 ? "Picture (open it on your phone)" : " " }
                    }
                    Small {
                        id: under
                        // the time under the last one of a few in a row, and anything that went wrong
                        readonly property var next: line.index > 0 ? win.talk.list[win.talk.list.length - line.index] : null
                        visible: line.modelData.state !== "" || !next || next.mine !== line.mine || next.time - line.modelData.time > 600000
                        y: bubble.y + bubble.height + 2
                        x: line.mine ? bubble.x + bubble.width - width - 14 : bubble.x + 8
                        font.pixelSize: 14
                        color: line.modelData.state === "failed" || line.modelData.state === "unsure" ? "#f0b49a" : win.soft
                        text: ({ sending: "Sending", failed: "Not sent. Try again from your phone.", unsure: "Your phone hasn't said it's sent. Check it there." })[line.modelData.state] || win.when(line.modelData.time)
                    }
                }
            }

            // the box you write in. Who it goes to is set when you start: a new message from
            // someone else can't change it under your hands.
            Item {
                id: writer
                readonly property var first: win.chats.length > 0 ? win.chats[0] : null
                property var locked: null
                readonly property var to: win.open !== "" ? { kind: "say", id: win.open, name: win.talk.name }
                    : win.tab === "notes" ? (win.note ? { kind: "answer", id: win.note.id, name: win.note.title } : null)
                    : locked ? locked : first ? { kind: "say", id: first.id, name: first.name } : null
                // what you wrote for one person never goes to another: pick someone else and the box starts empty
                readonly property string toKey: to ? to.kind + " " + to.id : ""
                onToKeyChanged: box.text = ""
                visible: win.there && to !== null
                x: talkPlate.west(y + 25) + 26
                y: talkPlate.height - 74
                width: talkPlate.width - talkPlate.slant - 52
                height: 50
                function send() {
                    var t = box.text.trim(), who = to;
                    if (t === "" || !who) return;
                    win.ask({ c: who.kind, id: who.id, text: t });
                    box.text = "";
                    if (win.open === "") { box.focus = false; keys.forceActiveFocus(); if (who.kind === "say") win.openTalk(who.id); }
                }
                SlantBox { anchors.fill: parent; slant: 18; round: 7; metal: false; color: Qt.rgba(1, 1, 1, box.activeFocus ? 0.16 : 0.10); edge: box.activeFocus ? Theme.pal.light : Qt.rgba(1, 1, 1, 0.24) }
                TextInput {
                    id: box
                    anchors.fill: parent
                    anchors.leftMargin: 34
                    anchors.rightMargin: 74 + (toWhom.visible ? toWhom.width + 14 : 0)
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    color: win.ink
                    selectionColor: Theme.accent
                    selectedTextColor: "#ffffff"
                    font.family: Theme.font
                    font.pixelSize: 18
                    maximumLength: 2000
                    Accessible.name: writerHint.text
                    onActiveFocusChanged: if (activeFocus) { if (win.open === "" && win.tab === "messages") writer.locked = writer.to; } else if (text === "") writer.locked = null
                    onAccepted: writer.send()
                    Keys.onEscapePressed: { text = ""; writer.locked = null; if (win.open !== "") win.back(); else keys.forceActiveFocus(); }
                }
                Small { id: writerHint; anchors.fill: box; verticalAlignment: Text.AlignVCenter; visible: box.text === ""; color: win.soft; font.pixelSize: 18; text: writer.to ? (win.open !== "" ? "Message " : "Reply to ") + writer.to.name : "" }
                // who it's going to, while you write from the list
                Small { id: toWhom; anchors.right: sendArea.left; anchors.verticalCenter: parent.verticalCenter; visible: box.text !== "" && win.open === ""; width: Math.min(implicitWidth, 220); font.pixelSize: 16; color: Theme.pal.light; text: writer.to ? "To " + writer.to.name : "" }
                MouseArea {
                    id: sendArea
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    width: 48
                    height: parent.height
                    enabled: box.text.trim() !== ""
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: writer.send()
                    Icon { anchors.centerIn: parent; facet: "send"; size: 22; tint: sendArea.containsMouse ? Theme.pal.light : "#ffffff"; opacity: sendArea.enabled ? 1 : 0.5 }
                }
            }
        }

        // ── what's playing on it ──
        Plate {
            id: songPlate
            visible: !win.iphone
            turn: 3
            x: 936
            y: 338
            width: 830
            height: 210
            high: "#d98a5f"
            low: "#a0522d"
            rim: Qt.rgba(1, 1, 1, 0.4)
            readonly property bool any: win.there && win.song.title !== ""
            Pic {
                visible: songPlate.any && win.song.art !== "" && ok
                x: 4
                y: 4
                width: 330
                height: 202
                slant: 112
                file: songPlate.any ? win.song.art : ""
            }
            SlantBox { visible: !songPlate.any || win.song.art === ""; x: 4; y: 4; width: 280; height: 202; slant: 112; round: 9; metal: false; color: Qt.rgba(0, 0, 0, 0.16) }
            Icon { visible: !songPlate.any || win.song.art === ""; x: 116; y: 77; facet: "music"; size: 56; tint: "#ffffff"; opacity: songPlate.any ? 1 : 0.7 }
            Words { x: 344; y: 40; width: 400; text: songPlate.any ? win.song.title : "Nothing playing"; font.pixelSize: 26; color: "#ffffff" }
            Small { x: 326; y: 78; width: 400; color: "#ffe9dc"; text: songPlate.any ? (win.song.artist !== "" ? win.song.artist + ", " : "") + "on your phone" : "Music on your phone shows here" }
            Row {
                visible: songPlate.any
                x: 292
                y: 128
                Repeater {
                    model: [["back", "Previous", "Song before"], [win.song.playing ? "pause" : "play", "PlayPause", win.song.playing ? "Pause" : "Play"], ["next", "Next", "Next song"]]
                    MouseArea {
                        id: songKey
                        required property var modelData
                        width: 62
                        height: 52
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        Accessible.role: Accessible.Button
                        Accessible.name: modelData[2]
                        onClicked: win.ask({ c: "song", do: modelData[1] })
                        Icon { anchors.centerIn: parent; facet: songKey.modelData[0]; size: songKey.containsMouse ? 33 : 29; tint: "#ffffff" }
                    }
                }
            }
        }

        // ── files, clipboard, settings, and the place to drop things ──
        Plate {
            id: toolsPlate
            turn: 4
            x: win.iphone ? 402 : 748
            y: win.iphone ? 0 : 566
            width: win.iphone ? 998 : 900
            height: win.iphone ? 320 : 334
            Row {
                id: tools
                x: toolsPlate.west(82) - 4
                y: 28
                spacing: -10
                readonly property var list: (win.iphone ? [] : [["Phone files", "folder", "browse", "Opening your phone's files"]])
                    .concat([["Clipboard", "clipboard", "clipboard", "Clipboard sent"]])
                    .concat(win.others.length > 0 ? [[win.others[0].name, "phone", "switch", ""]] : [])
                    .concat([["Settings", "settings", "settings", ""]])
                Repeater {
                    model: tools.list
                    Tile {
                        required property var modelData
                        width: (toolsPlate.width - toolsPlate.slant - 24 + 10 * (tools.list.length - 1)) / tools.list.length
                        text: modelData[0]
                        icon: modelData[1]
                        enabled: win.there || modelData[2] === "settings" || modelData[2] === "switch"
                        onClicked: {
                            if (modelData[2] === "settings") { win.shut(); Ui.openSettings("phone"); }
                            else if (modelData[2] === "switch") { var o = win.others[0].id; win.shut(); Phone.toggle(o); }
                            else win.act(modelData[2], modelData[3]);
                        }
                    }
                }
            }
            Key { visible: win.iphone; icon: "close"; text: ""; x: parent.width - width - 14; y: 8; onClicked: win.shut(); Accessible.name: "Close" }
            Item {
                id: dropSpot
                x: toolsPlate.west(228) - 38
                y: 152
                width: toolsPlate.width - toolsPlate.slant + 58 - 20
                height: toolsPlate.height - y - 26
                SlantBox { anchors.fill: parent; slant: Math.round(parent.height * 0.55); round: 10; metal: false; color: dropper.containsDrag ? Theme.picked : dropArea.containsMouse && win.there ? Theme.over(0.09) : Theme.over(0.04); edge: dropper.containsDrag ? Theme.accent : Theme.over(0.28) }
                Small {
                    anchors.centerIn: parent
                    width: parent.width - 130
                    horizontalAlignment: Text.AlignHCenter
                    color: win.word !== "" ? Theme.text : Theme.dim
                    text: win.word !== "" ? win.word : !win.there ? "Your phone isn't nearby" : dropper.containsDrag ? "Let go to send it" : "Drop a file here to send it"
                }
                MouseArea { id: dropArea; anchors.fill: parent; enabled: win.there; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.act("send-pick") }
            }
        }
    }

    // a file let go anywhere on the window goes to the phone
    DropArea {
        id: dropper
        anchors.fill: parent
        enabled: win.there
        keys: ["text/uri-list"]
        onDropped: drop => {
            var files = [];
            for (var i = 0; i < drop.urls.length && files.length < 20; i++) {
                var u = String(drop.urls[i]);
                if (u.indexOf("file://") === 0) files.push(decodeURIComponent(u.slice(7)));
            }
            if (files.length === 0) return;
            drop.accept(Qt.CopyAction);
            files.forEach(f => Phone.act(["send", win.ph.id, f]));
            win.tell(files.length === 1 ? "Sending " + files[0].split("/").pop() : "Sending " + files.length + " files");
        }
    }
}
