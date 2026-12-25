import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Notifications

// Vertex 3.0 (Niri): the shell is the notification service.
// 5.4 "Rise" (Greg picked it from four mock-ups; before it, 3.11's beam along the top):
// the newest one lifts out of the taskbar's line of light above the clock, with its
// picture, its buttons and a line that counts down its 15 seconds; the others wait in
// a list under it, and a click on one brings it forward. The pointer on it pauses them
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
    readonly property int life: 15000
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
        mask: Region { item: card }             // only the card takes the pointer

        readonly property var front: root.cards.length > 0 ? root.cards[0] : null
        readonly property bool urgent: front !== null && front.urgency === NotificationUrgency.Critical
        readonly property var acts: front ? front.actions.filter(function (a) { return a.identifier !== "default"; }) : []
        readonly property color tone: urgent ? Theme.warn : Theme.accentLight

        // ── 5.4 "Rise": it lifts out of the taskbar's line of light, above the clock ──
        LiftCard {
            id: card
            strong: true
            revealed: root.shown
            revealOrigin: Item.BottomRight
            // (5.5: on a smaller screen Settings may be lifted right there: a separate card on top of it)
            liftable: !root.full && !(Ui.settingsLift && win.width < 2600)
            width: Math.min(win.width - 2 * Theme.gap, 580)
            height: body.implicitHeight + 42
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.bottomMargin: (root.full ? 0 : Theme.barHeight + Theme.gap) + gap
            anchors.rightMargin: lifted ? 34 : Theme.gap
            radius: 20
            Behavior on height { NumberAnimation { duration: Theme.motionNormal; easing.type: Easing.OutCubic } }

            // more of a long message after a moment's pointing. Not while it's on the × (the card
            // grows upwards, so the × would move out from under it).
            property bool more: false
            HoverHandler { id: over; onHoveredChanged: { root.held = hovered; if (!hovered) card.more = false; } }
            Timer { interval: 450; running: over.hovered && !card.more && !closeBtn.hovered; onTriggered: card.more = true }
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
            // another one takes the front: it comes in from the line
            Connections {
                target: win
                function onFrontChanged() { if (win.front && !Theme.reduceMotion) arrive.restart(); }
            }
            ParallelAnimation {
                id: arrive
                NumberAnimation { target: head; property: "opacity"; from: 0; to: 1; duration: Theme.motionNormal; easing.type: Easing.OutCubic }
                NumberAnimation { target: nudge; property: "y"; from: 14; to: 0; duration: Theme.motionNormal; easing.type: Easing.OutCubic }
            }

            Column {
                id: body
                x: 22
                y: 18
                width: parent.width - 44
                spacing: 12

                // the newest one
                Item {
                    id: head
                    width: parent.width
                    height: Math.max(picBox.height, words.implicitHeight, 40)
                    transform: Translate { id: nudge }
                    // its picture (wide) or the app's icon
                    Item {
                        id: picBox
                        width: pic.picture ? 142 : 46
                        height: pic.picture ? 80 : 46
                        Rectangle {
                            anchors.fill: parent
                            visible: !pic.picture
                            radius: Theme.cornerR(12, 2)
                            color: Theme.over(0.06)
                            border.width: 1
                            border.color: Theme.edge
                        }
                        NotifyPic {
                            id: pic
                            anchors.centerIn: parent
                            width: picture ? parent.width : 26
                            height: picture ? parent.height : 26
                            fillMode: picture ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                            sourceSize: picture ? Qt.size(284, 160) : Qt.size(52, 52)
                            sources: NotifyPics.candidates(win.front)
                        }
                        Rectangle {      // a thin lit frame around the picture
                            anchors.fill: parent
                            visible: pic.picture && pic.ok
                            color: "transparent"
                            border.width: 1
                            border.color: Theme.lit(0.3)
                        }
                        Icon { anchors.centerIn: parent; visible: !pic.ok; facet: "bell"; size: 22; tint: win.tone }
                    }
                    Column {
                        id: words
                        x: picBox.width + 16
                        width: parent.width - x - closeBtn.width - 6
                        spacing: 4
                        Text {
                            width: parent.width
                            text: win.front ? ((win.front.appName || "Vertex") + " · now") : ""
                            color: win.urgent ? Theme.warn : Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 12
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                        Text {
                            width: parent.width
                            text: win.front ? (win.front.summary || win.front.appName) : ""
                            textFormat: Text.PlainText
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 17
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
                            font.pixelSize: 13
                            wrapMode: Text.Wrap
                            maximumLineCount: card.more ? 5 : 2        // point at it to read more
                            elide: Text.ElideRight
                        }
                    }
                    IconButton {
                        id: closeBtn
                        anchors.right: parent.right
                        anchors.rightMargin: -8
                        y: -8
                        facet: "close"
                        onClicked: if (win.front) win.front.dismiss()
                    }
                }
                Row {
                    visible: win.acts.length > 0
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

                // its 15 seconds, running out; also what parts it from the ones waiting
                Rectangle {
                    width: parent.width
                    height: 2
                    color: Theme.over(0.08)
                    Rectangle {
                        height: parent.height
                        width: parent.width * Math.max(0, Math.min(1, (root.tick, root.leftOf(win.front)) / root.life))
                        Behavior on width { NumberAnimation { duration: 200 } }
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: win.urgent ? Theme.warn : Theme.accent }
                            GradientStop { position: 1; color: win.urgent ? Theme.warn : Theme.accent2 }
                        }
                    }
                }

                // the others (up to five): click one to bring it forward
                Column {
                    visible: root.cards.length > 1
                    width: parent.width
                    spacing: 2
                    Repeater {
                        model: root.cards.slice(1, 6)
                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            width: parent.width
                            height: 40
                            radius: Theme.cornerR(9, 2)
                            color: rowMouse.containsMouse || rowClose.hovered ? Theme.hover : "transparent"
                            NotifyPic {
                                id: rowPic
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: 20
                                height: 20
                                sourceSize: Qt.size(40, 40)
                                fillMode: Image.PreserveAspectCrop
                                sources: NotifyPics.candidates(row.modelData)
                            }
                            Icon { x: 11; anchors.verticalCenter: parent.verticalCenter; visible: !rowPic.ok; facet: "bell"; size: 17; tint: Theme.dim }
                            Text {
                                x: 42
                                width: parent.width - x - who.width - 58
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData ? (row.modelData.summary || row.modelData.appName) : ""
                                textFormat: Text.PlainText
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 14
                                elide: Text.ElideRight
                            }
                            Text {
                                id: who
                                anchors.right: parent.right
                                anchors.rightMargin: 44
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(120, implicitWidth)
                                text: row.modelData ? row.modelData.appName : ""
                                textFormat: Text.PlainText
                                color: Theme.faint
                                font.family: Theme.font
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                            MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.bringForward(row.modelData) }
                            Item {
                                id: rowClose
                                readonly property bool hovered: rowCloseMouse.containsMouse
                                anchors.right: parent.right
                                width: 40
                                height: parent.height
                                Icon { anchors.centerIn: parent; facet: "close"; size: 13; tint: rowClose.hovered ? Theme.text : Theme.faint }
                                MouseArea { id: rowCloseMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (row.modelData) row.modelData.dismiss() }
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "notify"
        // smoke test: shows the design's sample cards without a real app
        function open(): void {
            Quickshell.execDetached(["notify-send", "-a", "Vertex", "-i", "phone", "Pixel", "Battery at 20% — charge your phone"]);
            Quickshell.execDetached(["notify-send", "-a", "Gmail", "-i", "mail", "New email · Gmail", "Home Depot — Your order is ready for pickup"]);
            Quickshell.execDetached(["notify-send", "-a", "Vertex", "-i", "camera-photo", "-A", "open=Open", "-A", "show=Show in Files", "Clip saved", "Last 30 seconds of Forza Horizon 5 → Videos › Clips"]);
        }
        function close(): void {
            var list = root.cards.slice();
            for (var i = 0; i < list.length; i++) list[i].dismiss();
        }
    }
}
