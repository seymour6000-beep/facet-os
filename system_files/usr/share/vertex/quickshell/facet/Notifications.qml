import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Notifications

// Vertex 3.0 (Niri): notification pop-ups at the top right, in the Vertex 2
// design (docs/v2/screens/08-notify.jpg). On KDE, Plasma showed them; on Niri
// the shell is the notification service. Cards stack down from the top right,
// go away by themselves after 15 seconds (3.10.1, every one, urgent too), pause
// while the pointer is on them,
// and never show during a game (Do not disturb is respected too).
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
        n.tracked = true;
        var list = cards.slice();
        list.unshift(n);
        while (list.length > 6) {
            var old = list.pop();
            if (old) old.dismiss();
        }
        cards = list;
        n.closed.connect(function () { root.remove(n); });
    }
    function remove(n) {
        var list = cards.filter(function (c) { return c !== n; });
        if (list.length !== cards.length) cards = list;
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
            right: true
        }
        implicitWidth: 560
        implicitHeight: stack.implicitHeight + 40
        color: "transparent"
        exclusionMode: ExclusionMode.Normal
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "vertex-notifications"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Column {
            id: stack
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.rightMargin: 24
            anchors.topMargin: 24
            spacing: 14

            Repeater {
                model: root.cards.slice(0, 4)
                delegate: Prism {
                    id: card
                    required property var modelData
                    readonly property var n: modelData
                    readonly property bool urgent: n && n.urgency === NotificationUrgency.Critical
                    readonly property var acts: n ? n.actions.filter(function (a) { return a.identifier !== "default"; }) : []
                    width: 520
                    height: body.implicitHeight + 44
                    strong: true
                    revealOrigin: Item.TopRight

                    // the coloured edge: blue-violet, amber for urgent ones
                    Rectangle {
                        x: 0
                        y: Theme.cut
                        width: 3
                        height: parent.height - Theme.cut
                        gradient: Gradient {
                            GradientStop { position: 0; color: card.urgent ? Theme.warn : Theme.accent }
                            GradientStop { position: 1; color: card.urgent ? Theme.warn : Theme.accent2 }
                        }
                    }

                    Timer {
                        // 3.10.1 (Greg): every pop-up goes after 15 seconds, urgent
                        // ones and ones the app asks to keep (Chrome/YouTube) too;
                        // the pointer on it pauses it. It stays in the list.
                        running: !hover.hovered
                        interval: 15000
                        onTriggered: {
                            if (!card.n) return;
                            var gone = card.n;
                            root.remove(gone);
                            gone.expire();
                        }
                    }
                    HoverHandler { id: hover }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (!card.n) return;
                            if (mouse.button === Qt.LeftButton) {
                                var d = card.n.actions.filter(function (a) { return a.identifier === "default"; });
                                if (d.length > 0) d[0].invoke();
                            }
                            card.n.dismiss();
                        }
                    }

                    Row {
                        id: body
                        x: 26
                        y: 22
                        width: parent.width - 52
                        spacing: 16

                        // the app's picture (a video thumbnail, shown wide) or its
                        // icon in a small dark tile
                        Rectangle {
                            id: tile
                            width: pic.picture ? 112 : 44
                            height: pic.picture ? 63 : 44
                            color: Qt.rgba(1, 1, 1, 0.06)
                            border.width: 1
                            border.color: Theme.edge
                            clip: true
                            NotifyPic {
                                id: pic
                                anchors.centerIn: parent
                                width: picture ? parent.width - 2 : 24
                                height: picture ? parent.height - 2 : 24
                                fillMode: picture ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                                sourceSize: picture ? Qt.size(224, 126) : Qt.size(48, 48)
                                sources: NotifyPics.candidates(card.n)
                            }
                            Icon {
                                anchors.centerIn: parent
                                visible: !pic.ok
                                facet: "bell"
                                size: 20
                            }
                        }

                        Column {
                            width: parent.width - tile.width - 16
                            spacing: 6

                            Item {
                                width: parent.width
                                height: title.implicitHeight
                                Text {
                                    id: title
                                    width: parent.width - 50
                                    text: card.n ? (card.n.summary || card.n.appName) : ""
                                    color: Theme.text
                                    font.family: Theme.font
                                    font.pixelSize: 16
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: title.verticalCenter
                                    text: "now"
                                    color: Theme.faint
                                    font.family: Theme.font
                                    font.pixelSize: 12
                                }
                            }
                            Text {
                                width: parent.width
                                visible: text !== ""
                                text: card.n ? card.n.body : ""
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 14
                                wrapMode: Text.Wrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                            Item { width: 1; height: card.acts.length > 0 ? 6 : 0 }
                            Row {
                                visible: card.acts.length > 0
                                spacing: 8
                                Repeater {
                                    model: card.acts.slice(0, 3)
                                    delegate: FButton {
                                        required property var modelData
                                        required property int index
                                        text: modelData.text
                                        primary: index === 0
                                        onClicked: { modelData.invoke(); if (card.n) card.n.dismiss(); }
                                    }
                                }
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
