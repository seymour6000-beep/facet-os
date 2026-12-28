import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Alloy 3.0 (Niri): the desktop background. On KDE, Plasma drew it (the
// org.facet.aurora wallpaper); on Niri the shell draws the very same thing on
// the bottom-most layer: the animated background (pauses while a window is
// maximised or full screen) or one of the still pictures, whichever you picked
// (facet-wallpaper keeps the choice in ~/.local/state/facet/wallpaper).
// 3.7.0: the new wallpaper set (Theme.wallpapers); the animated one drifts over
// Alloy Glow. Choices from before 3.7.0 ("off", "ridgeline") show Alloy Prism.
// 3.0.1: also the desktop itself: your desktop files (~/Desktop), as slanted
// plates in a strip along the top edge, double-click to open, right-click an icon for Open /
// Show in Files / Move to Trash, right-click the background for the Alloy
// desktop menu. Click empty space to clear the selection.
PanelWindow {
    id: root

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: Theme.metalMid
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "vertex-wallpaper"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    property string mode: "alloy"          // on | a picture id from Theme.wallpapers
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet/wallpaper"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            var m = text().trim();
            root.mode = m === "on" ? "on" : m === "own" ? "own" : (Theme.wallpaperDir(m) !== "" ? m : "alloy");
        }
        onLoadFailed: root.mode = "alloy"
    }

    readonly property string shown: mode
    readonly property color plateInk: Theme.sheetTop        // the plates the names are on: readable over any picture
    readonly property string picture: shown === "own" && Theme.ownPicture !== "" ? Theme.ownPicture
        : shown === "own" ? Theme.wallpaperFile(Theme.metalWall, width, height) : Theme.wallpaperFile(shown === "on" ? "glow" : shown === "alloy" ? Theme.metalWall : shown, width, height)

    // Pause the animation while any window is maximised or full screen (games).
    readonly property bool hold: {
        var tl = ToplevelManager.toplevels.values;
        for (var i = 0; i < tl.length; i++)
            if (tl[i].maximized || tl[i].fullscreen)
                return true;
        return false;
    }
    // 3.9.0: animated accents hold still at the same times
    Binding { target: Theme; property: "accentHold"; value: root.hold }
    readonly property bool animated: shown === "on"
    readonly property bool moving: animated && !hold && !Theme.reduceMotion

    // 1.1.1: the background is drawn: the sheet from signing in may slide away
    Timer { interval: 200; running: backdrop.status === Image.Ready || backdrop.status === Image.Error; onTriggered: Quickshell.execDetached(["/usr/libexec/facet/shell-ready"]) }
    Image {
        id: backdrop
        anchors.fill: parent
        source: root.picture
        autoTransform: true          // your own photos: the right way up
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(root.width, root.height)
        asynchronous: true
        smooth: true
    }
    // 1.1: Alloy's own backgrounds are brushed metal, each sheet its own way
    Loader {
        anchors.fill: parent
        active: /\/Alloy(Metal|Night|Copper|Steel)\//.test(root.picture)
        sourceComponent: Grain { strength: Theme.grain * 0.8; sheen: Theme.sheen * 0.3; folds: Theme.wallFolds(root.width, root.height) }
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

    // ---------------------------------------------------------------- desktop icons
    // 3.4.0: drag an icon anywhere; it settles into the nearest free spot on
    // the desktop's grid and stays there (~/.local/state/facet/desktop-strip.json).
    // New ones take the first free spot along the top.
    property var items: []
    property string selected: ""
    property var spots: ({})              // file name -> [column, row]
    readonly property string helper: "/usr/libexec/facet/desktop-items.py"
    readonly property string spotsPath: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet/desktop-strip.json"      // (Vertex's own, desktop-spots.json, is left as it was)
    readonly property int cellW: 206
    readonly property int cellH: 58
    readonly property int plateH: 54
    readonly property int slant: Math.round(plateH * 0.55)
    readonly property int cols: Math.max(1, Math.floor((width - slant) / cellW))
    readonly property int rows: Math.max(1, Math.floor((height - Theme.barHeight2) / cellH))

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
            while (taken[c + "," + r] && r < rows) { c++; if (c >= cols) { c = 0; r++; } }
            out[k] = [c, Math.min(r, rows - 1)];
            taken[c + "," + r] = true;
        }
        return out;
    }
    function moveTo(it, px, py) {
        var c = Math.max(0, Math.min(cols - 1, Math.round(px / cellW)));
        var r = Math.max(0, Math.min(rows - 1, Math.round(py / cellH)));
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
            readonly property real homeX: spot[0] * root.cellW
            readonly property real homeY: spot[1] * root.cellH
            width: root.cellW + root.slant - 4
            height: root.plateH
            x: homeX
            y: homeY
            z: dragArea.drag.active ? 10 : 1
            Behavior on x { enabled: !dragArea.drag.active; NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: !dragArea.drag.active; NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }

            SlantBox {
                anchors.fill: parent
                flatLeft: tile.spot[0] === 0 && !dragArea.drag.active
                color: tile.sel ? Theme.accent : Qt.rgba(root.plateInk.r, root.plateInk.g, root.plateInk.b, hov.hovered ? 0.98 : 0.80)
                opacity: dragArea.drag.active ? 0.8 : 1
            }
            HoverHandler { id: hov }
            Icon {
                id: pic
                x: tile.spot[0] === 0 ? 22 : root.slant + 14
                anchors.verticalCenter: parent.verticalCenter
                size: 26
                tint: tile.sel ? "#ffffff" : "transparent"
                names: [tile.modelData.icon, tile.modelData.dir ? "folder" : "text-x-generic", "application-x-executable"]
            }
            Text {
                anchors.left: pic.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: root.slant + 6
                anchors.verticalCenter: parent.verticalCenter
                text: tile.modelData.name
                textFormat: Text.PlainText
                color: tile.sel ? "#ffffff" : Theme.text
                font.family: Theme.font
                font.pixelSize: 19
                font.weight: Font.Medium
                elide: Text.ElideRight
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
