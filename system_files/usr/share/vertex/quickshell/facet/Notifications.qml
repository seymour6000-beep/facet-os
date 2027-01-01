import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Notifications

// Alloy 3.0 (Niri): the shell is the notification service.
// 2.7: they come in as a deck of cards in the corner (NoteCard.qml): the newest in front, with
// its picture, its buttons, a box to answer in and a bar that counts down its 5 seconds; the
// others behind it with their names showing, and a click on one brings it forward. The pointer
// on them pauses them all, and shows more of a long message. Never during a game or Do not
// disturb. Only the cards take clicks; the rest of the screen stays yours.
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
            app: NotifyPics.app(n),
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
        // you're answering the front one: a new one waits behind it
        if (typing && list.length > 0) list.splice(1, 0, n); else list.unshift(n);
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
    property bool typing: false              // you're writing an answer: nothing leaves
    property int tick: 0
    function leftOf(n) { return (n && timeLeft[n.id] !== undefined) ? timeLeft[n.id] : life; }
    Timer {
        interval: 200
        repeat: true
        running: root.shown && !root.held && !root.typing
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
            for (var j = 0; j < list.length; j++) root.leave(list[j]);
        }
    }
    // it slides out first, then it's gone (at once with less motion)
    property var going: []
    function leave(n) {
        if (!n || cards.indexOf(n) < 0 || going.indexOf(n) >= 0) return;
        if (Theme.reduceMotion) { gone(n); return; }
        going = going.concat([n]);
        if (!sweep.running) sweep.start();
    }
    function gone(n) { root.remove(n); n.expire(); }         // off the screen even if the app ignores it
    Timer { id: sweep; interval: 220; onTriggered: { var l = root.going; root.going = []; for (var i = 0; i < l.length; i++) if (root.cards.indexOf(l[i]) >= 0) root.gone(l[i]); } }
    readonly property bool answering: shown && deck.length > 0 && deck[0].hasInlineReply === true
    readonly property var deck: cards.filter(function (c) { return going.indexOf(c) < 0; })
    // more words in the same conversation while its card is up: its time starts again
    function fresh(n) { if (n && timeLeft[n.id] !== undefined) timeLeft[n.id] = life; }
    function bringForward(n) {
        var list = cards.filter(function (c) { return c !== n; });
        list.unshift(n);
        cards = list;
    }

    // press one of its buttons, then it's done. (It may close itself on the press: then it's
    // already gone, and the next one must not be closed in its place.)
    function act(n, action) { action.invoke(); finish(n); }
    function answer(n, text) { n.sendInlineReply(text); finish(n); }
    function finish(n) { if (n && cards.indexOf(n) >= 0) n.dismiss(); }

    function remove(n) {
        var list = cards.filter(function (c) { return c !== n; });
        if (list.length !== cards.length) cards = list;
        if (n) delete timeLeft[n.id];
        if (going.indexOf(n) >= 0) going = going.filter(function (c) { return c !== n; });
        // 4.0: closing the last one with × leaves the pointer "on" a strip that's
        // gone, and the next pop-up would then never leave by itself
        if (list.length === 0) held = false;
        if (list.length === 0) typing = false;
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
        inlineReplySupported: true            // 2.7: answer a message from its card
        extraHints: ["x-kde-display-appname", "x-kde-origin-name"]      // KDE Connect: say who, which app and which phone, each by itself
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
        if (!shown) typing = false;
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
        // Never the keyboard by itself: Niri gives it to a window that may have it the moment it
        // comes up, and what you were typing somewhere else would land in here. Only once
        // you're pointing at a card you can answer; a click on its box then takes it, and a
        // click anywhere else gives it back.
        WlrLayershell.keyboardFocus: root.answering && (root.typing || root.held && over.hovered) ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        mask: Region { item: stack }            // only the alerts take the pointer

        readonly property int floor: root.full ? Theme.gap : Theme.barHeight + Theme.gap
        // the front card, whose height the others stand on. (Asked of the cards, not told by them: a
        // new one that goes in second is at the front for a moment while it's being made.)
        readonly property var lead: { for (var i = 0; i < cardsOf.count; i++) { var c = cardsOf.itemAt(i); if (c && c.place === 0) return c; } return null; }
        readonly property real nowH: lead ? lead.needs : 0
        readonly property real nowSlope: lead ? lead.slope : 0
        onNowHChanged: if (nowH > 0) frontH = nowH
        onNowSlopeChanged: if (nowSlope > 0 || Theme.leanBy === 0) slope = nowSlope
        property real frontH: 200
        property real slope: Theme.leanBy > 0 ? 110 : 0
        readonly property real cardW: Math.min(Theme.leanBy > 0 ? 760 : 620, width - 130)
        readonly property int behind: Math.min(3, Math.max(0, root.deck.length - 1))
        BackgroundEffect.blurRegion: Theme.glass && visible && root.deck.length > 0 && !settle.running ? glassArea : null
        GlassShape { id: glassArea; left: stack.x; top: stack.y + stack.height - win.frontH; w: win.cardW; h: win.frontH; slant: win.slope }
        // (the glass is there once the card is: a new one is still sliding in)
        Timer { id: settle; interval: Theme.reduceMotion ? 1 : 340 }
        Connections { target: root; function onDeckChanged() { settle.restart(); } }

        Item {
            id: stack
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.bottomMargin: win.floor + 20         // 2.0: clear of the taskbar and the edge
            anchors.rightMargin: 24
            width: win.cardW + (Theme.leanBy > 0 ? 56 : 0)        // (leaning, the ones behind reach a little further right)
            height: win.frontH + 46 * win.behind
            // Pointing at them keeps them. A pointer that was just lying there when they came up, or
            // that's been left there, doesn't: they'd never go (1.0.1).
            property bool more: false
            readonly property bool closing: { for (var i = 0; i < cardsOf.count; i++) { var c = cardsOf.itemAt(i); if (c && c.closing) return true; } return false; }
            HoverHandler {
                id: over
                property point at: Qt.point(-1, -1)
                onHoveredChanged: { at = Qt.point(-1, -1); root.held = false; if (!hovered) stack.more = false; }
                onPointChanged: {
                    if (!hovered) return;
                    var p = over.point.scenePosition;
                    if (at.x >= 0 && Math.abs(p.x - at.x) + Math.abs(p.y - at.y) > 3) { root.held = true; left.restart(); }
                    if (at.x < 0 || root.held) at = Qt.point(p.x, p.y);
                }
            }
            Timer { id: left; interval: 15000; onTriggered: root.held = false }
            // more of a long message after a moment's pointing. Not while it's on a × (the card
            // grows upwards, so the × would move out from under it).
            Timer { interval: 450; running: root.held && !stack.more && !stack.closing; onTriggered: stack.more = true }

            Item {
                anchors.bottom: parent.bottom
                height: 0
                width: parent.width
                Repeater {
                    id: cardsOf
                    model: ScriptModel { values: root.cards }          // (keeps each card as the others come and go)
                    delegate: NoteCard {
                        id: note
                        required property var modelData
                        n: modelData
                        going: root.going.indexOf(modelData) >= 0
                        place: root.deck.indexOf(modelData)
                        full: win.cardW
                        frontH: front ? needs : win.frontH
                        extra: depth === 3 ? root.deck.length - 4 : 0
                        part: (root.tick, root.leftOf(modelData)) / root.life
                        reading: stack.more && front
                        onTypingChanged: if (front) root.typing = typing
                        onPicked: root.bringForward(modelData)
                        onShut: root.leave(modelData)
                        onPressed: action => root.act(modelData, action)
                        onAnswered: text => root.answer(modelData, text)
                        onOpened: {
                            var d = modelData.actions.filter(function (a) { return a.identifier === "default"; });
                            if (d.length > 0) d[0].invoke();
                            root.finish(modelData);
                        }
                        Connections { target: note.modelData; ignoreUnknownSignals: true; function onBodyChanged() { root.fresh(note.modelData); } }
                        Connections { target: root; function onShownChanged() { if (root.shown && note.front) note.enter(); } }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "notify"
        // smoke test: shows the design's sample cards without a real app
        function open(): void {
            Quickshell.execDetached(["notify-send", "-a", "Aphelion", "-i", "phone", "Pixel", "Battery at 20% — charge your phone"]);
            Quickshell.execDetached(["notify-send", "-a", "Gmail", "-i", "mail", "New email · Gmail", "Home Depot — Your order is ready for pickup"]);
            Quickshell.execDetached(["notify-send", "-a", "Aphelion", "-i", "camera-photo", "-A", "open=Open", "-A", "show=Show in Files", "Clip saved", "Last 30 seconds of Forza Horizon 5 → Videos › Clips"]);
        }
        // what a click on the box, some words and Enter do (smoke test)
        function reply(text: string): string { var n = root.deck.filter(function (c) { return c.hasInlineReply === true; })[0]; if (!n) return "no box"; root.answer(n, text); return "sent"; }
        function count(): string { return String(root.cards.length); }
        function close(): void {
            var list = root.cards.slice();
            for (var i = 0; i < list.length; i++) list[i].dismiss();
        }
    }
}
