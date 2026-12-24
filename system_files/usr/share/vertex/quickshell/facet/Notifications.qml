import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Notifications

// Vertex 3.0 (Niri): the shell is the notification service.
// 3.11.0 "Light beam" (Greg picked it from five mock-ups): a thin beam of light
// across the top of the screen while anything is showing; the newest alert hangs
// from it as one wide strip in the middle (thumbnail, title, buttons, a bar that
// counts down its 15 seconds); the others wait as small tabs to the right and
// fade, and a click on one brings it forward. Every one leaves 15 seconds after
// it arrived (3.10.1); the pointer on the strip or a tab pauses them all. Never
// during a game or Do not disturb. Only the strip and tabs take clicks; the rest
// of the top of the screen stays yours.
Scope {
    id: root

    property var cards: []          // newest first, at most 4 shown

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
    // the pointer is on the strip or a tab.
    readonly property int life: 15000
    property var timeLeft: ({})
    property bool held: false
    property int tick: 0
    function leftOf(n) { return (n && timeLeft[n.id] !== undefined) ? timeLeft[n.id] : life; }
    Timer {
        interval: 200
        repeat: true
        running: root.cards.length > 0 && !root.held && !root.quiet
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

    PanelWindow {
        id: win
        visible: root.cards.length > 0 && !root.quiet && Ui.splashDone
        anchors {
            top: true
            left: true
            right: true
        }
        implicitHeight: 150
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "vertex-notifications"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        // only the strip and the tabs take the pointer
        mask: Region {
            item: strip
            Region { item: tabs }
        }

        readonly property var front: root.cards.length > 0 ? root.cards[0] : null
        readonly property bool urgent: front && front.urgency === NotificationUrgency.Critical
        readonly property var acts: front ? front.actions.filter(function (a) { return a.identifier !== "default"; }) : []

        // ── the beam: a soft glow and a thin line across the whole top ──
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            height: 70
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28) }
                GradientStop { position: 1; color: "transparent" }
            }
        }
        Rectangle {
            id: beam
            anchors.left: parent.left
            anchors.right: parent.right
            height: 3
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.2; color: win.urgent ? Theme.warn : Theme.accent }
                GradientStop { position: 0.5; color: Qt.lighter(win.urgent ? Theme.warn : Theme.accent, 1.5) }
                GradientStop { position: 0.8; color: win.urgent ? Theme.warn : Theme.accent2 }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
        // a spark running along it
        Rectangle {
            id: comet
            y: -5
            width: 260
            height: 13
            radius: 6.5
            opacity: 0.85
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.7; color: Qt.rgba(1, 1, 1, 0.55) }
                GradientStop { position: 1.0; color: "transparent" }
            }
            NumberAnimation on x {
                running: win.visible && !Theme.reduceMotion
                loops: Animation.Infinite
                from: -comet.width
                to: win.width
                duration: 2600
                easing.type: Easing.InOutSine
            }
        }

        // ── the newest alert, hanging from the beam ──
        Item {
            id: strip
            readonly property int slope: 40
            width: Math.min(1500, win.width - 2 * tabs.width - 120)
            height: 104
            x: Math.round((win.width - width) / 2)
            y: win.visible ? 3 : -height
            Behavior on y { NumberAnimation { duration: Theme.reduceMotion ? 0 : 260; easing.type: Easing.OutCubic } }
            HoverHandler { id: stripHover; onHoveredChanged: root.held = hovered || tabsHover.hovered }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: 1
                    strokeColor: Theme.edge
                    fillGradient: LinearGradient {
                        x1: 0; y1: 0; x2: 0; y2: strip.height
                        GradientStop { position: 0; color: Theme.light ? Qt.rgba(1, 1, 1, 0.98) : Theme.themeName === "dark" ? Qt.rgba(0.09, 0.11, 0.19, 0.97) : Theme.win }
                        GradientStop { position: 1; color: Theme.themeName === "dark" ? Qt.rgba(0.05, 0.07, 0.12, 0.96) : Theme.panelStrong }
                    }
                    startX: 0; startY: 0
                    PathLine { x: strip.width; y: 0 }
                    PathLine { x: strip.width - strip.slope; y: strip.height }
                    PathLine { x: strip.slope; y: strip.height }
                    PathLine { x: 0; y: 0 }
                }
                // 4.0: the beam runs down both slanted edges and fades
                ShapePath {
                    strokeWidth: 1.5
                    fillColor: "transparent"
                    strokeColor: win.urgent ? Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, 0.7) : Theme.lit(0.65)
                    startX: 0; startY: 0
                    PathLine { x: strip.slope; y: strip.height }
                }
                ShapePath {
                    strokeWidth: 1.5
                    fillColor: "transparent"
                    strokeColor: win.urgent ? Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, 0.7) : Theme.lit2(0.65)
                    startX: strip.width; startY: 0
                    PathLine { x: strip.width - strip.slope; y: strip.height }
                }
                // light from the beam above, across the top half
                ShapePath {
                    strokeWidth: 0
                    strokeColor: "transparent"
                    fillGradient: LinearGradient {
                        x1: 0; y1: 0; x2: 0; y2: strip.height * 0.6
                        GradientStop { position: 0; color: win.urgent ? Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, 0.12) : Theme.acc(0.16) }
                        GradientStop { position: 1; color: Theme.acc(0) }
                    }
                    startX: 0; startY: 0
                    PathLine { x: strip.width; y: 0 }
                    PathLine { x: strip.width - strip.slope * 0.6; y: strip.height * 0.6 }
                    PathLine { x: strip.slope * 0.6; y: strip.height * 0.6 }
                    PathLine { x: 0; y: 0 }
                }
            }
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
                    n.dismiss();
                }
            }

            // 4.0: a new alert drops in from the beam
            Connections {
                target: win
                function onFrontChanged() { if (win.front && !Theme.reduceMotion) arrive.restart(); }
            }
            ParallelAnimation {
                id: arrive
                NumberAnimation { target: content; property: "opacity"; from: 0; to: 1; duration: Theme.motionNormal; easing.type: Easing.OutCubic }
                NumberAnimation { target: content; property: "y"; from: -14; to: 0; duration: Theme.motionNormal; easing.type: Easing.OutCubic }
            }
            Row {
                id: content
                x: strip.slope + 28
                width: strip.width - 2 * (strip.slope + 28)
                height: parent.height - 3
                spacing: 20

                // thumbnail (wide) or the app's icon
                Item {
                    id: picBox
                    width: pic.picture ? 150 : 52
                    height: pic.picture ? 84 : 52
                    anchors.verticalCenter: parent.verticalCenter
                    Rectangle {
                        anchors.fill: parent
                        visible: !pic.picture
                        color: Theme.over(0.06)
                        border.width: 1
                        border.color: Theme.edge
                    }
                    Rectangle {      // a thin lit frame around the thumbnail
                        anchors.fill: parent
                        anchors.margins: -1
                        z: 2
                        visible: pic.picture && pic.ok
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.lit(0.35)
                    }
                    NotifyPic {
                        id: pic
                        anchors.centerIn: parent
                        width: picture ? parent.width : 26
                        height: picture ? parent.height : 26
                        fillMode: picture ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                        sourceSize: picture ? Qt.size(300, 168) : Qt.size(52, 52)
                        sources: NotifyPics.candidates(win.front)
                    }
                    Icon {
                        anchors.centerIn: parent
                        visible: !pic.ok
                        facet: "bell"
                        size: 22
                    }
                }

                Column {
                    width: content.width - picBox.width - actRow.width - closeBtn.width - 3 * content.spacing
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5
                    Text {
                        width: parent.width
                        text: win.front ? ((win.front.appName || "Vertex") + " · now") : ""
                        color: win.urgent ? Theme.warn : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 13
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                    Text {
                        width: parent.width
                        text: win.front ? (win.front.summary || win.front.appName) : ""
                        textFormat: Text.PlainText
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 21
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        visible: text !== ""
                        text: win.front ? win.front.body : ""
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 14
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        textFormat: Text.PlainText
                    }
                }

                Row {
                    id: actRow
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Repeater {
                        model: win.acts.slice(0, 3)
                        delegate: FButton {
                            required property var modelData
                            required property int index
                            text: modelData.text
                            primary: index === 0
                            onClicked: { modelData.invoke(); if (win.front) win.front.dismiss(); }
                        }
                    }
                }
                IconButton {
                    id: closeBtn
                    anchors.verticalCenter: parent.verticalCenter
                    facet: "close"
                    onClicked: if (win.front) win.front.dismiss()
                }
            }

            // its 15 seconds, running out left to right
            Rectangle {
                x: strip.slope
                y: strip.height - 3
                width: strip.width - 2 * strip.slope
                height: 3
                color: Theme.over(0.07)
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
        }

        // ── the others, waiting to the right as tabs that fade ──
        Row {
            id: tabs
            x: strip.x + strip.width + 24
            y: 3
            spacing: 14
            height: 64
            width: Math.max(1, implicitWidth)
            HoverHandler { id: tabsHover; onHoveredChanged: root.held = hovered || stripHover.hovered }
            Repeater {
                model: root.cards.slice(1, 4)
                delegate: Item {
                    id: tab
                    required property var modelData
                    required property int index
                    width: Math.min(380, tabText.implicitWidth + 104)
                    height: 64
                    opacity: [0.92, 0.6, 0.32][index]
                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeWidth: 1
                            strokeColor: Theme.edge
                            fillColor: Theme.themeName === "dark" ? Qt.rgba(0.05, 0.07, 0.12, 0.9) : Theme.panelStrong
                            startX: 0; startY: 0
                            PathLine { x: tab.width; y: 0 }
                            PathLine { x: tab.width - 22; y: tab.height }
                            PathLine { x: 22; y: tab.height }
                            PathLine { x: 0; y: 0 }
                        }
                    }
                    NotifyPic {
                        id: tabPic
                        x: 34
                        anchors.verticalCenter: parent.verticalCenter
                        width: 22
                        height: 22
                        sourceSize: Qt.size(44, 44)
                        fillMode: Image.PreserveAspectCrop
                        sources: NotifyPics.candidates(tab.modelData)
                    }
                    Icon {
                        x: 34
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !tabPic.ok
                        facet: "bell"
                        size: 18
                    }
                    Text {
                        id: tabText
                        x: 66
                        width: parent.width - 100
                        anchors.verticalCenter: parent.verticalCenter
                        text: tab.modelData ? (tab.modelData.summary || tab.modelData.appName) : ""
                        textFormat: Text.PlainText
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 14
                        elide: Text.ElideRight
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.bringForward(tab.modelData)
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
