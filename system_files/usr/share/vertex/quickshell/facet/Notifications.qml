import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Notifications

// Alloy 3.0 (Niri): the shell is the notification service.
// The newest alert is a plate of metal that slides out of the taskbar above the clock
// (Greg asked for one in the Cut taskbar's shape), with its picture, its buttons and a
// grey bar that counts down its 5 seconds; the others wait as strips above it, and a click on one brings it forward. The pointer on it pauses them
// all, and shows more of a long message. Never during a game or Do not disturb. Only the
// card takes clicks; the rest of the screen stays yours.
Scope {
    id: root

    property var cards: []          // newest first, at most 6

    // 3.5.0: Settings > Notifications. Apps you turned off ("muted") don't pop up
    // or go into the list; every app that sends one is remembered so it can be
    // listed there.
    property var muted: []
    property var seen: []
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet"
    FileView {
        path: root.stateDir + "/notify-muted"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.muted = text().split("\n").filter(function (l) { return l.trim() !== ""; })
        onLoadFailed: root.muted = []
    }
    FileView {
        id: seenFile
        path: root.stateDir + "/notify-apps"
        onLoaded: root.seen = text().split("\n").filter(function (l) { return l.trim() !== ""; })
    }
    function remember(app) {
        if (!app || seen.indexOf(app) >= 0 || app.length > 80) return;
        var l = seen.concat([app]).slice(-60);
        seen = l;
        seenFile.setText(l.join("\n") + "\n");
    }

    // 3.10.1: where the last few pop-ups' pictures came from (app, picture and
    // icon names only; never the text), so a missing thumbnail can be traced.
    FileView { id: picLog; path: root.stateDir + "/notify-pictures.json" }
    property var picTrail: []
    function notePicture(n) {
        var t = picTrail.concat([{ app: n.appName || "", entry: n.desktopEntry || "", image: String(n.image || "").substring(0, 300),
                                   appIcon: String(n.appIcon || "").substring(0, 200), urgent: n.urgency === NotificationUrgency.Critical }]).slice(-5);
        picTrail = t;
        picLog.setText(JSON.stringify(t, null, 1) + "\n");
    }

    property int stampSeq: 0
    function add(n) {
        remember(n.appName || "");
        notePicture(n);
        if (n.appName && muted.indexOf(n.appName) >= 0) {
            n.dismiss();
            return;
        }
        // 3.3.0: kept in the history too (even during Do not disturb or a game)
        stampSeq += 1;
        Ui.addHistory({
            stamp: Date.now() + "-" + stampSeq,
            app: n.appName || "",
            summary: n.summary || n.appName || "",
            body: n.body || "",
            icon: (NotifyPics.candidates(n)[0] || { src: "" }).src,
            icons: NotifyPics.candidates(n),
            time: Date.now()
        });
        // 4.0: during a game or Do not disturb it only goes in the list (before, up
        // to six old ones popped up the moment the game closed)
        if (quiet) return;
        n.tracked = true;
        var l0 = timeLeft; l0[n.id] = life; timeLeft = l0;
        var list = cards.slice();
        list.unshift(n);
        while (list.length > 6) {
            var old = list.pop();
            if (old) old.dismiss();
        }
        cards = list;
        n.closed.connect(function () { root.remove(n); });
    }
    // 3.11.0: each alert's time left (ms), counted down together; paused while
    // the pointer is on the card, or a panel is open over it.
    readonly property int life: 5000
    property var timeLeft: ({})
    property bool held: false
    property int tick: 0
    function leftOf(n) { return (n && timeLeft[n.id] !== undefined) ? timeLeft[n.id] : life; }
    Timer {
        interval: 200
        repeat: true
        running: root.shown && !root.held
        onTriggered: {
            var l = root.timeLeft, list = [];
            for (var i = 0; i < root.cards.length; i++) {
                var c = root.cards[i];
                var v = (l[c.id] !== undefined ? l[c.id] : root.life) - 200;
                l[c.id] = v;
                if (v <= 0) list.push(c);
            }
            root.timeLeft = l;
            root.tick += 1;
            for (var j = 0; j < list.length; j++) { root.remove(list[j]); list[j].expire(); }
        }
    }
    function bringForward(n) {
        var list = cards.filter(function (c) { return c !== n; });
        list.unshift(n);
        cards = list;
    }

    // press one of its buttons, then it's done. (It may close itself on the press: then it's
    // already gone, and the next one must not be closed in its place.)
    function act(n, action) { action.invoke(); finish(n); }
    function finish(n) { if (n && cards.indexOf(n) >= 0) n.dismiss(); }

    function remove(n) {
        var list = cards.filter(function (c) { return c !== n; });
        if (list.length !== cards.length) cards = list;
        if (n) delete timeLeft[n.id];
        // 4.0: closing the last one with × leaves the pointer "on" a strip that's
        // gone, and the next pop-up would then never leave by itself
        if (list.length === 0) held = false;
    }

    // Do not disturb (Settings / control deck) and game mode keep pop-ups away.
    property bool quiet: false
    // the ones showing go too (they're in the calendar's list), or they'd come back, old, afterwards
    onQuietChanged: {
        if (!quiet) return;
        var list = cards;
        cards = [];
        for (var i = 0; i < list.length; i++) list[i].expire();
    }
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet/dnd"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.quiet = true
        onLoadFailed: root.quiet = false
    }

    NotificationServer {
        id: server
        keepOnReload: false
        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: false
        imageSupported: true
        persistenceSupported: false
        onNotification: n => root.add(n)
    }

    // a panel or menu is lifted out of the taskbar: pop-ups wait until it closes
    readonly property bool waiting: Ui.liftOpen
    readonly property bool shown: cards.length > 0 && !quiet && !waiting
    onShownChanged: {
        Ui.notifyOpen = shown;           // brings a hidden taskbar back, for the line it rises from
        if (!shown) held = false;
    }
    // a video or game fills the screen: there's no taskbar to rise from, so it's a separate card
    readonly property bool full: { var t = ToplevelManager.toplevels.values; for (var i = 0; i < t.length; i++) if (t[i].fullscreen && t[i].activated) return true; return false; }

    PanelWindow {
        id: win
        visible: root.shown
        anchors {
            bottom: true
            left: true
            right: true
        }
        implicitHeight: 640
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "vertex-notifications"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region { item: stack }            // only the alerts take the pointer

        readonly property var front: root.cards.length > 0 ? root.cards[0] : null
        readonly property bool urgent: front !== null && front.urgency === NotificationUrgency.Critical
        readonly property var acts: front ? front.actions.filter(function (a) { return a.identifier !== "default"; }) : []
        readonly property color tone: urgent ? Theme.warn : Theme.accentLight

        // ── Alloy: a plate of metal that slides out of the taskbar above the clock, with the
        // taskbar's slanted cut. Its dark end turns yellow, rust or teal by what it's about. ──
        readonly property string look: {
            if (!front) return "";
            var t = ((front.appIcon || "") + " " + (front.image || "")).toLowerCase();
            // (Environment Canada's warnings come from facet-weather, urgent or not)
            return urgent || front.appName === "Weather" ? "warning" : /batter/.test(t) ? "battery" : /update/.test(t) ? "update" : "";
        }
        readonly property color plate: look === "warning" ? "#e8b72e" : look === "battery" ? "#a8431f" : look === "update" ? "#0e5561" : Theme.deepTop
        readonly property color plateInk: look === "warning" ? "#1c2328" : "#ffffff"
        readonly property int floor: root.full ? Theme.gap : Theme.barHeight + Theme.gap

        Item {
            id: stack
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.bottomMargin: win.floor
            width: card.width
            height: card.height + queue.height
            // Pointing at them keeps them. A pointer that was just lying there when they came up, or
            // that's been left there, doesn't: they'd never go (1.0.1).
            HoverHandler {
                id: over
                property point at: Qt.point(-1, -1)
                onHoveredChanged: { at = Qt.point(-1, -1); root.held = false; if (!hovered) card.more = false; }
                onPointChanged: {
                    if (!hovered) return;
                    var p = over.point.scenePosition;
                    if (at.x >= 0 && Math.abs(p.x - at.x) + Math.abs(p.y - at.y) > 3) { root.held = true; left.restart(); }
                    if (at.x < 0 || root.held) at = Qt.point(p.x, p.y);
                }
            }
            Timer { id: left; interval: 15000; onTriggered: root.held = false }

            // the ones waiting (up to five), as slim strips above it: click one to bring it forward
            Column {
                id: queue
                anchors.bottom: card.top
                anchors.right: parent.right
                bottomPadding: root.cards.length > 1 ? 2 : 0
                spacing: 2
                Repeater {
                    model: root.cards.slice(1, 6).reverse()
                    delegate: Item {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property int step: Math.min(5, root.cards.length - 1) - index      // 1 = the lowest
                        readonly property real slant: Math.round(height * 0.55)
                        anchors.right: parent ? parent.right : undefined
                        width: card.width - card.slant - Math.round((step - 1) * 46 * 0.55)
                        height: 44
                        Shape {
                            anchors.fill: parent
                            antialiasing: true
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeWidth: 1
                                strokeColor: Theme.edge
                                fillColor: rowMouse.containsMouse || rowClose.hovered ? Qt.tint(Theme.panel, Theme.hover) : Theme.panel
                                PathPolyline { path: [Qt.point(row.slant, 0), Qt.point(row.width + 2, 0), Qt.point(row.width + 2, row.height), Qt.point(0, row.height), Qt.point(row.slant, 0)] }
                            }
                        }
                        NotifyPic {
                            id: rowPic
                            x: 44
                            anchors.verticalCenter: parent.verticalCenter
                            width: 20
                            height: 20
                            sourceSize: Qt.size(40, 40)
                            fillMode: Image.PreserveAspectCrop
                            sources: NotifyPics.candidates(row.modelData)
                        }
                        Icon { x: 45; anchors.verticalCenter: parent.verticalCenter; visible: !rowPic.ok; facet: "bell"; size: 17; tint: Theme.dim }
                        Text {
                            x: 78
                            width: parent.width - x - 52
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData ? (row.modelData.summary || row.modelData.appName) : ""
                            textFormat: Text.PlainText
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 16
                            elide: Text.ElideRight
                        }
                        MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.bringForward(row.modelData) }
                        Item {
                            id: rowClose
                            readonly property bool hovered: rowCloseMouse.containsMouse
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            width: 40
                            height: parent.height
                            Icon { anchors.centerIn: parent; facet: "close"; size: 13; tint: rowClose.hovered ? Theme.text : Theme.faint }
                            MouseArea { id: rowCloseMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (row.modelData) row.modelData.dismiss() }
                        }
                    }
                }
            }

            Item {
                id: card
                readonly property int plateW: 96
                readonly property real slant: Math.min(130, Math.round(height * 0.55))
                // the words start right of the plate at its top, where it reaches furthest in
                readonly property real wordsX: slant + plateW + 24
                width: Math.min(win.width, 660)
                height: Math.max(150, words.implicitHeight + (win.acts.length > 0 ? 62 : 0) + 44)
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                transform: Translate { id: slide; y: -x / 4 * Theme.leanBy }      // Alloy: in from the side, dropping a little as it comes
                Behavior on height { NumberAnimation { duration: Theme.motionNormal; easing.type: Easing.OutCubic } }

                // more of a long message after a moment's pointing. Not while it's on the × (the card
                // grows upwards, so the × would move out from under it).
                property bool more: false
                Timer { interval: 450; running: root.held && !card.more && !closeBtn.hovered; onTriggered: card.more = true }
                Connections {
                    target: root
                    function onShownChanged() { if (root.shown && !Theme.reduceMotion) arrive.restart(); }
                }
                Connections {
                    target: win
                    function onFrontChanged() { if (win.front && !Theme.reduceMotion) arrive.restart(); }
                }
                ParallelAnimation {
                    id: arrive
                    NumberAnimation { target: slide; property: "x"; from: 420; to: 0; duration: 340; easing.type: Easing.OutQuint }
                    NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: Theme.motionFast; easing.type: Easing.OutCubic }
                }

                Shape {
                    anchors.fill: parent
                    antialiasing: true
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: 1
                        strokeColor: Theme.edge
                        fillGradient: LinearGradient {
                            y1: 0
                            y2: card.height
                            GradientStop { position: 0; color: Theme.light ? Qt.lighter(Theme.panelStrong, 1.03) : Qt.lighter(Theme.sheetTop, 1.12) }
                            GradientStop { position: 1; color: Theme.light ? Qt.darker(Theme.panel, 1.09) : Theme.sheetBottom }
                        }
                        PathPolyline { path: [Qt.point(card.slant, 0), Qt.point(card.width + 2, 0), Qt.point(card.width + 2, card.height), Qt.point(0, card.height), Qt.point(card.slant, 0)] }
                    }
                    ShapePath {
                        strokeWidth: 0
                        strokeColor: "transparent"
                        fillColor: win.plate
                        PathPolyline { path: [Qt.point(card.slant, 0), Qt.point(card.slant + card.plateW, 0), Qt.point(card.plateW, card.height), Qt.point(0, card.height), Qt.point(card.slant, 0)] }
                    }
                }
                Grain { anchors.fill: parent; slantLeft: card.slant; strength: Theme.grainOn(Theme.panel) * 0.7; sheen: 0 }
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        var n = win.front;
                        if (!n) return;
                        if (mouse.button === Qt.LeftButton) {
                            var d = n.actions.filter(function (a) { return a.identifier === "default"; });
                            if (d.length > 0) d[0].invoke();
                        }
                        root.finish(n);
                    }
                }
                // on the plate: the app's icon, or a bell (a wide picture goes beside the words)
                Item {
                    x: card.slant / 2 + card.plateW / 2 - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    height: 34
                    readonly property string own: win.look === "warning" ? "warning" : win.look === "update" ? "update" : ""
                    NotifyPic {
                        id: pic
                        anchors.fill: parent
                        visible: !picture && parent.own === ""
                        sourceSize: Qt.size(68, 68)
                        fillMode: Image.PreserveAspectFit
                        sources: NotifyPics.candidates(win.front)
                    }
                    Icon { anchors.centerIn: parent; visible: parent.own !== "" || !pic.ok || pic.picture; facet: parent.own || "bell"; size: 30; tint: win.plateInk; exact: true }
                }

                Column {
                    id: words
                    x: card.wordsX
                    y: 18
                    width: card.width - x - 26
                    spacing: 4
                    Row {
                        width: parent.width
                        spacing: 16
                        Rectangle {
                            visible: wide.picture && wide.ok
                            width: 142
                            height: 80
                            color: Theme.field
                            clip: true
                            NotifyPic {
                                id: wide
                                anchors.fill: parent
                                sourceSize: Qt.size(284, 160)
                                fillMode: Image.PreserveAspectCrop
                                sources: NotifyPics.candidates(win.front)
                            }
                        }
                        Column {
                            width: parent.width - (wide.picture && wide.ok ? 158 : 0) - 34
                            spacing: 3
                            Text {
                                width: parent.width
                                text: win.front ? (win.front.summary || win.front.appName) : ""
                                textFormat: Text.PlainText
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 19
                                font.weight: Font.DemiBold
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                visible: text !== ""
                                text: win.front ? win.front.body : ""
                                textFormat: Text.PlainText
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 16
                                wrapMode: Text.Wrap
                                maximumLineCount: card.more ? 5 : 2        // point at it to read more
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                text: win.front ? (win.front.appName || "Alloy") : ""
                                color: Theme.faint
                                font.family: Theme.font
                                font.pixelSize: 14
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                        }
                    }
                }
                IconButton {
                    id: closeBtn
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    y: 8
                    facet: "close"
                    onClicked: if (win.front) win.front.dismiss()
                }
                Row {
                    visible: win.acts.length > 0
                    x: card.wordsX
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 20
                    spacing: 8
                    Repeater {
                        model: win.acts.slice(0, 3)
                        delegate: FButton {
                            required property var modelData
                            required property int index
                            text: modelData.text
                            primary: index === 0
                            onClicked: root.act(win.front, modelData)
                        }
                    }
                }
                // its 5 seconds, running out: a plain grey bar
                Rectangle {
                    x: card.plateW
                    anchors.bottom: parent.bottom
                    height: 4
                    width: (card.width - x) * Math.max(0, Math.min(1, (root.tick, root.leftOf(win.front)) / root.life))
                    color: Theme.faint
                    Behavior on width { NumberAnimation { duration: 200 } }
                }
            }
        }
    }

    IpcHandler {
        target: "notify"
        // smoke test: shows the design's sample cards without a real app
        function open(): void {
            Quickshell.execDetached(["notify-send", "-a", "Alloy", "-i", "phone", "Pixel", "Battery at 20% — charge your phone"]);
            Quickshell.execDetached(["notify-send", "-a", "Gmail", "-i", "mail", "New email · Gmail", "Home Depot — Your order is ready for pickup"]);
            Quickshell.execDetached(["notify-send", "-a", "Alloy", "-i", "camera-photo", "-A", "open=Open", "-A", "show=Show in Files", "Clip saved", "Last 30 seconds of Forza Horizon 5 → Videos › Clips"]);
        }
        function count(): string { return String(root.cards.length); }
        function close(): void {
            var list = root.cards.slice();
            for (var i = 0; i < list.length; i++) list[i].dismiss();
        }
    }
}
