import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Vertex 3.0 (Niri): the desktop background. On KDE, Plasma drew it (the
// org.facet.aurora wallpaper); on Niri the shell draws the very same thing on
// the bottom-most layer: the animated Facet Aurora (pauses while a window is
// maximised or full screen), the still Facet Aurora, or the Vertex 2 Ridgeline,
// whichever you picked (facet-wallpaper keeps the choice in
// ~/.local/state/facet/wallpaper).
// 3.0.1: also the desktop itself: your desktop icons (~/Desktop, in columns from
// the top left like KDE), double-click to open, right-click an icon for Open /
// Show in Files / Move to Trash, right-click the background for the Vertex
// desktop menu. Click empty space to clear the selection.
PanelWindow {
    id: root

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "#0b1226"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "vertex-wallpaper"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    property string mode: "on"          // on | off | ridgeline
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet/wallpaper"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            var m = text().trim();
            root.mode = (m === "off" || m === "ridgeline") ? m : "on";
        }
        onLoadFailed: root.mode = "on"
    }

    readonly property var sizes: [
        [3440, 1440], [5120, 1440], [2560, 1080], [3840, 2160], [2560, 1600],
        [2048, 1536], [1440, 2560], [2160, 3840]
    ]
    readonly property string picture: {
        if (mode === "ridgeline") {
            var r0 = width > 0 && height > 0 ? width / height : 16 / 9;
            return "file:///usr/share/wallpapers/VertexRidgeline/contents/images/"
                + (r0 > 2.1 ? "3440x1440" : (height > 1800 ? "3840x2160" : (height > 1200 ? "2560x1440" : "1920x1080"))) + ".jpg";
        }
        var r = width > 0 && height > 0 ? width / height : 16 / 9;
        var best = sizes[0], bestDiff = 1e9;
        for (var i = 0; i < sizes.length; i++) {
            var d = Math.abs(Math.log((sizes[i][0] / sizes[i][1]) / r));
            if (d < bestDiff) { bestDiff = d; best = sizes[i]; }
        }
        return "file:///usr/share/wallpapers/FacetAurora/contents/images/" + best[0] + "x" + best[1] + ".png";
    }

    // Pause the animation while any window is maximised or full screen (games).
    readonly property bool hold: {
        var tl = ToplevelManager.toplevels.values;
        for (var i = 0; i < tl.length; i++)
            if (tl[i].maximized || tl[i].fullscreen)
                return true;
        return false;
    }
    readonly property bool animated: mode === "on"
    readonly property bool moving: animated && !hold && !Theme.reduceMotion

    Image {
        anchors.fill: parent
        source: root.picture
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(root.width, root.height)
        asynchronous: true
        smooth: true
    }

    readonly property string glowDir: "file:///usr/share/plasma/wallpapers/org.facet.aurora/contents/images/"

    Item {
        anchors.fill: parent
        opacity: 0.85
        visible: root.animated

        Repeater {
            model: [
                { img: "blue",    s: 0.95, x0: -0.15, y0: -0.25, x1: 0.20, y1: 0.05, t: 47000, b: 9000 },
                { img: "violet",  s: 0.85, x0: 0.55,  y0: -0.20, x1: 0.30, y1: 0.15, t: 59000, b: 11000 },
                { img: "cyan",    s: 0.60, x0: 0.10,  y0: 0.45,  x1: 0.45, y1: 0.35, t: 67000, b: 13000 },
                { img: "magenta", s: 0.70, x0: 0.75,  y0: 0.40,  x1: 0.55, y1: 0.55, t: 53000, b: 10000 }
            ]
            delegate: Image {
                id: glow
                required property var modelData
                readonly property real side: Math.max(root.width, root.height) * modelData.s
                width: side
                height: side
                source: root.glowDir + modelData.img + ".png"
                smooth: true
                asynchronous: true
                x: root.width * modelData.x0
                y: root.height * modelData.y0

                SequentialAnimation on x {
                    loops: Animation.Infinite
                    paused: !root.moving
                    NumberAnimation { to: root.width * glow.modelData.x1; duration: glow.modelData.t; easing.type: Easing.InOutSine }
                    NumberAnimation { to: root.width * glow.modelData.x0; duration: glow.modelData.t; easing.type: Easing.InOutSine }
                }
                SequentialAnimation on y {
                    loops: Animation.Infinite
                    paused: !root.moving
                    NumberAnimation { to: root.height * glow.modelData.y1; duration: glow.modelData.t * 0.8; easing.type: Easing.InOutSine }
                    NumberAnimation { to: root.height * glow.modelData.y0; duration: glow.modelData.t * 0.8; easing.type: Easing.InOutSine }
                }
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    paused: !root.moving
                    NumberAnimation { to: 0.55; duration: glow.modelData.b; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: glow.modelData.b; easing.type: Easing.InOutSine }
                }
            }
        }

        Rectangle {
            id: band
            width: root.width * 0.35
            height: root.height * 2.2
            y: -root.height * 0.6
            x: -width
            rotation: 18
            opacity: 0.7
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.045) }
                GradientStop { position: 1.0; color: "transparent" }
            }
            SequentialAnimation on x {
                loops: Animation.Infinite
                paused: !root.moving
                NumberAnimation { from: -band.width; to: root.width + band.width; duration: 38000; easing.type: Easing.InOutQuad }
                PauseAnimation { duration: 22000 }
            }
        }
    }

    // 3.2.0: snow at Christmas, fireworks at New Year (paused under games)
    Seasonal {
        anchors.fill: parent
        season: Theme.season
        running: !root.hold
    }

    // ---------------------------------------------------------------- desktop icons
    // 3.4.0: drag an icon anywhere; it settles into the nearest free spot on
    // the desktop's grid and stays there (~/.local/state/facet/desktop-spots.json).
    // New icons take the first free spot, in columns from the top left.
    property var items: []
    property string selected: ""
    property var spots: ({})              // file name -> [column, row]
    readonly property string helper: "/usr/libexec/facet/desktop-items.py"
    readonly property string spotsPath: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet/desktop-spots.json"
    readonly property int cellW: 112
    readonly property int cellH: 118
    readonly property int cols: Math.max(1, Math.floor((width - 40) / cellW))
    readonly property int rows: Math.max(1, Math.floor((height - Theme.barHeight2 - 40) / cellH))

    function key(it) { return it.path.substring(it.path.lastIndexOf("/") + 1); }
    // where every icon goes: its saved spot if it has one (and it's on screen
    // and free), otherwise the next free spot
    readonly property var placed: {
        var taken = {}, out = {}, i, k, sp;
        for (i = 0; i < items.length; i++) {
            k = key(items[i]);
            sp = spots[k];
            if (sp && sp[0] < cols && sp[1] < rows && !taken[sp[0] + "," + sp[1]]) {
                out[k] = sp;
                taken[sp[0] + "," + sp[1]] = true;
            }
        }
        var c = 0, r = 0;
        for (i = 0; i < items.length; i++) {
            k = key(items[i]);
            if (out[k]) continue;
            while (taken[c + "," + r] && c < cols) { r++; if (r >= rows) { r = 0; c++; } }
            out[k] = [Math.min(c, cols - 1), r];
            taken[c + "," + r] = true;
        }
        return out;
    }
    function moveTo(it, px, py) {
        var c = Math.max(0, Math.min(cols - 1, Math.round((px - 20) / cellW)));
        var r = Math.max(0, Math.min(rows - 1, Math.round((py - 20) / cellH)));
        var k = key(it), cur = placed[k];
        var sp = JSON.parse(JSON.stringify(spots));
        // dropped on another icon: they swap places
        for (var other in placed) {
            if (other !== k && placed[other][0] === c && placed[other][1] === r)
                sp[other] = cur;
        }
        sp[k] = [c, r];
        spots = sp;
        spotsFile.setText(JSON.stringify(sp));
    }
    FileView {
        id: spotsFile
        path: root.spotsPath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { root.spots = JSON.parse(text()) || {}; } catch (e) { root.spots = {}; }
        }
    }

    Process {
        id: list
        command: [root.helper]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var l = JSON.parse(text);
                    if (JSON.stringify(l) !== JSON.stringify(root.items)) root.items = l;
                } catch (e) {}
            }
        }
    }
    // the desktop folder is checked every few seconds for new or removed files
    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!list.running) list.running = true
    }

    function openItem(it) {
        Quickshell.execDetached(it.dir ? ["facet-open", "files", it.path] : ["kioclient", "exec", it.path]);
    }
    function itemMenu(it) {
        return [
            { title: it.name },
            { label: "Open", action: () => root.openItem(it), facet: "folder" },
            { label: "Show in Files", action: () => Ui.run(["facet-open", "files", it.path.substring(0, it.path.lastIndexOf("/"))]), facet: "files" },
            { label: "Move to Trash", action: () => { Ui.run([root.helper, "trash", it.path]); root.selected = ""; }, facet: "close" }
        ];
    }
    function desktopMenu() {
        var m = Menus.desktop().slice();
        // 3.4.0: New folder, right under the heading
        m.splice(1, 0, { label: "New folder", action: () => { Ui.run([root.helper, "newfolder"]); list.running = true; }, facet: "folder" });
        return m;
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            root.selected = "";
            if (mouse.button === Qt.RightButton)
                Ui.openMenu(root.desktopMenu(), mouse.x, root.screen, mouse.y);
            else
                Ui.closeAll();
        }
    }

    Repeater {
        model: root.items
        delegate: Item {
            id: tile
            required property var modelData
            readonly property bool sel: root.selected === modelData.path
            readonly property var spot: root.placed[root.key(modelData)] || [0, 0]
            readonly property real homeX: 20 + spot[0] * root.cellW
            readonly property real homeY: 20 + spot[1] * root.cellH
            width: 104
            height: 110
            x: homeX
            y: homeY
            z: dragArea.drag.active ? 10 : 1
            Behavior on x { enabled: !dragArea.drag.active; NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: !dragArea.drag.active; NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.fill: parent
                color: tile.sel ? Theme.lit(0.22) : (hov.hovered ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                border.width: tile.sel ? 1 : 0
                border.color: Theme.edgeLit
                opacity: dragArea.drag.active ? 0.8 : 1
            }
            HoverHandler { id: hov }
            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 8
                size: 52
                names: [tile.modelData.icon, tile.modelData.dir ? "folder" : "text-x-generic", "application-x-executable"]
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 66
                width: parent.width - 8
                text: tile.modelData.name
                color: "#ffffff"
                font.family: Theme.font
                font.pixelSize: 13
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                style: Text.Raised
                styleColor: Qt.rgba(0, 0, 0, 0.6)
            }
            MouseArea {
                id: dragArea
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                drag.target: tile
                drag.threshold: 8
                onPressed: mouse => {
                    root.selected = tile.modelData.path;
                    Ui.closeAll();
                }
                onReleased: mouse => {
                    if (drag.active) {
                        root.moveTo(tile.modelData, tile.x, tile.y);
                        tile.x = Qt.binding(function () { return tile.homeX; });
                        tile.y = Qt.binding(function () { return tile.homeY; });
                    }
                }
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        var pt = mapToItem(null, mouse.x, mouse.y);
                        Ui.openMenu(root.itemMenu(tile.modelData), pt.x, root.screen, pt.y);
                    }
                }
                onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) root.openItem(tile.modelData); }
            }
        }
    }
}
