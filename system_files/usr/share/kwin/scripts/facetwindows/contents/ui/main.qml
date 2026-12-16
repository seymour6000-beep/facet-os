// Vertex taskbar windows (1.7.1). Runs inside KWin, which is the only place that
// can see every window, draw live previews (minimized windows too) and close them.
//  - tells the windows service (org.facet.Windows) which windows are open
//    (ids and app names only, no titles), so the taskbar knows what to offer;
//  - waits on the service for taskbar requests: peek (show previews above an
//    icon), unpeek, activate, close, closeall. Only windows that exist are touched.
import QtQuick
import org.kde.plasma.core as PlasmaCore
import org.kde.kwin

Item {
    id: root

    property var shownIds: []
    property real peekX: 0
    property real peekY: 0
    property bool shown: false
    property bool popHovered: false
    onShownChanged: if (!shown) popHovered = false
    property string lastSent: ""

    function tasks() {
        var l = Workspace.stackingOrder, out = [];
        for (var i = 0; i < l.length; i++) {
            var w = l[i];
            if (w && w.normalWindow && !w.skipTaskbar)
                out.push(w);
        }
        return out;
    }
    function byId(id) {
        var l = tasks();
        for (var i = 0; i < l.length; i++)
            if (String(l[i].internalId) === id)
                return l[i];
        return null;
    }
    function snapshot() {
        var l = tasks(), out = [];
        for (var i = 0; i < l.length; i++)
            out.push({ id: String(l[i].internalId), app: String(l[i].desktopFileName || ""),
                       cls: String(l[i].resourceClass || ""), min: l[i].minimized === true,
                       active: Workspace.activeWindow === l[i] });
        return JSON.stringify(out);
    }
    function pushList() {
        var s = snapshot();
        if (s === lastSent && !forceSend)
            return;
        forceSend = false;
        lastSent = s;
        update.arguments = [s];
        update.call();
    }
    property bool forceSend: true

    function handle(text) {
        if (!text)
            return;
        var c;
        try { c = JSON.parse(text); } catch (e) { return; }
        var ids = String(c.ids || "").split(",").filter(x => x.length > 0);
        if (c.a === "peek") {
            var ok = [];
            for (var i = 0; i < ids.length && ok.length < 6; i++)
                if (byId(ids[i]))
                    ok.push(ids[i]);
            if (ok.length === 0)
                return;
            hideTimer.stop();
            shownIds = ok;
            peekX = c.x;
            peekY = c.y;
            shown = true;
            console.log("facetwindows: peek " + ok.length);
        } else if (c.a === "unpeek") {
            if (!popHovered)
                hideTimer.restart();
        } else if (c.a === "activate") {
            var w = byId(ids[0] || "");
            if (w) {
                w.minimized = false;
                Workspace.activeWindow = w;
            }
            shown = false;
        } else if (c.a === "close" || c.a === "closeall") {
            for (var j = 0; j < ids.length; j++) {
                var x = byId(ids[j]);
                if (x)
                    x.closeWindow();
            }
            // Closed from the previews: keep showing the app's other windows.
            var left = shownIds.filter(v => ids.indexOf(v) < 0);
            shownIds = left;
            if (left.length === 0 || c.a === "closeall") {
                shown = false;
                popHovered = false;
            }
        }
    }

    // Keep the service's list fresh (cheap: a handful of windows).
    Timer {
        interval: 700
        running: true
        repeat: true
        onTriggered: root.pushList()
    }
    Connections {
        target: Workspace
        function onWindowAdded() { Qt.callLater(root.pushList); }
        function onWindowRemoved() { Qt.callLater(root.pushList); }
        function onWindowActivated() { Qt.callLater(root.pushList); }
    }

    DBusCall {
        id: update
        service: "org.facet.Windows"
        path: "/org/facet/Windows"
        dbusInterface: "org.facet.Windows"
        method: "Update"
        onFailed: root.forceSend = true
    }
    // Long poll: the service answers as soon as the taskbar asks for something
    // (or with nothing after ~20 s); then we ask again.
    DBusCall {
        id: next
        service: "org.facet.Windows"
        path: "/org/facet/Windows"
        dbusInterface: "org.facet.Windows"
        method: "Next"
        onFinished: function (rv) {
            try {
                root.handle(rv && rv.length > 0 ? String(rv[0]) : "");
            } catch (e) {
                console.warn("facetwindows: " + e);
            }
            Qt.callLater(next.call);
        }
        onFailed: retry.start()
    }
    Timer {
        id: retry
        interval: 3000
        onTriggered: { root.forceSend = true; root.pushList(); next.call(); }
    }
    Component.onCompleted: { console.log("facetwindows: started"); pushList(); next.call(); }

    Timer {
        id: hideTimer
        interval: 350
        onTriggered: if (!root.popHovered) root.shown = false
    }

    // The previews, above the taskbar icon, in Vertex's glass colours.
    Instantiator {
        active: root.shown
        delegate: PlasmaCore.Dialog {
        id: pop
        location: PlasmaCore.Types.Floating
        backgroundHints: PlasmaCore.Types.NoBackground
        flags: Qt.ToolTip | Qt.X11BypassWindowManagerHint
        visible: true
        readonly property int tw: 240
        readonly property int th: 150
        readonly property rect area: Workspace.virtualScreenGeometry
        x: Math.max(area.x + 8, Math.min(area.x + area.width - card.width - 8, root.peekX - card.width / 2))
        y: root.peekY - card.height - 8
        Component.onCompleted: console.log("facetwindows: previews shown")

        mainItem: Rectangle {
            id: card
            width: root.shownIds.length * (pop.tw + 10) + 14
            height: pop.th + 48
            radius: 14
            color: Qt.rgba(0.06, 0.08, 0.14, 0.94)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.12)
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 8
                width: 3
                radius: 2
                gradient: Gradient {
                    GradientStop { position: 0; color: "#5c8cff" }
                    GradientStop { position: 1; color: "#8c5cf5" }
                }
            }
            HoverHandler {
                id: popHover
                onHoveredChanged: {
                    root.popHovered = hovered;
                    if (!hovered) hideTimer.restart(); else hideTimer.stop();
                }
            }
            Row {
                x: 12
                y: 8
                spacing: 10
                Repeater {
                    model: root.shownIds
                    delegate: Item {
                        id: tile
                        required property string modelData
                        property var win: null
                        Component.onCompleted: win = root.byId(modelData)
                        width: pop.tw
                        height: pop.th + 32
                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            color: tileHover.hovered ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
                        }
                        HoverHandler { id: tileHover }
                        Text {
                            x: 6
                            y: 4
                            width: parent.width - 34
                            text: tile.win ? tile.win.caption : ""
                            color: "#eef1f8"
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                        WindowThumbnail {
                            x: 4
                            y: 26
                            width: parent.width - 8
                            height: pop.th
                            wId: tile.modelData
                        }
                        TapHandler {
                            onTapped: root.handle(JSON.stringify({ a: "activate", ids: tile.modelData }))
                        }
                        Rectangle {
                            id: closeBtn
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 2
                            width: 22
                            height: 22
                            radius: 11
                            visible: tileHover.hovered
                            color: closeHover.hovered ? "#e5484d" : Qt.rgba(1, 1, 1, 0.12)
                            Text {
                                anchors.centerIn: parent
                                text: "×"
                                color: "white"
                                font.pixelSize: 15
                            }
                            HoverHandler { id: closeHover }
                            TapHandler {
                                onTapped: root.handle(JSON.stringify({ a: "close", ids: tile.modelData }))
                            }
                        }
                    }
                }
            }
        }
    }
    }
}
