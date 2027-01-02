import QtCore
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Alloy 3.0 (Niri): the desktop background. On KDE, Plasma drew it (the
// org.facet.aurora wallpaper); on Niri the shell draws the very same thing on
// the bottom-most layer: the animated background (pauses while a window is
// maximised or full screen) or one of the still pictures, whichever you picked
// (facet-wallpaper keeps the choice in ~/.local/state/facet/wallpaper).
// 1.3: the pictures are 3D renders (Theme.wallpapers); the animated one is the northern
// lights, moving.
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
            root.mode = m === "on" ? "on" : m === "own" ? "own" : (Theme.wallpaperDir(m) !== "" ? m : Theme.oldWallpapers[m] || "alloy");
        }
        onLoadFailed: root.mode = "alloy"
    }

    readonly property string shown: mode
    readonly property color plateInk: Theme.sheetTop        // the plates the names are on: readable over any picture
    readonly property string picture: shown === "own" && Theme.ownPicture !== "" ? Theme.ownPicture
        : shown === "own" ? Theme.wallpaperFile(Theme.metalWall, width, height) : Theme.wallpaperFile(shown === "on" ? "aurora" : shown === "alloy" ? Theme.metalWall : shown, width, height)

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
    Binding { target: Theme; property: "inShell"; value: true }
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
    // Animated: the northern lights. Six renders of the same sky, a little further on each
    // time and back to the first, melting one into the next.
    readonly property string skyDir: "file:///usr/share/plasma/wallpapers/org.facet.aurora/contents/images/"
    Loader {
        id: sky
        anchors.fill: parent
        active: root.animated
        sourceComponent: Item {
            id: lights
            readonly property int count: 6
            property real at: 0              // 0..6, round and round
            NumberAnimation on at {
                running: true
                paused: !root.moving
                loops: Animation.Infinite
                from: 0; to: lights.count
                duration: 66000
            }
            Repeater {
                model: lights.count
                delegate: Image {
                    required property int index
                    // the one before stays solid underneath while this one comes in over it
                    readonly property real since: (lights.at - index + lights.count) % lights.count
                    anchors.fill: parent
                    source: root.skyDir + "sky-" + index + ".jpg"
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    visible: since < 2 && status === Image.Ready
                    opacity: Math.min(1, since)
                    z: since < 1 ? 2 : 1
                }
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
    readonly property int slant: Math.round(plateH * Theme.leanBy)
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
            while ((taken[c + "," + r] || railCovers(c, r)) && r < rows) { c++; if (c >= cols) { c = 0; r++; } }
            out[k] = [c, Math.min(r, rows - 1)];
            taken[c + "," + r] = true;
        }
        return out;
    }
    // 3.0: the Live desktop's plates have the first say about their place; an icon you put there
    // yourself stays, on top of them
    function railCovers(c, r) { return rail.item !== null && rail.item.covers(c * cellW, r * cellH, cellW, cellH); }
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
    // 3.6: looked at when something in it changes (it was every 3 seconds), and every 2 minutes
    // in case it's a kind of folder that doesn't say so
    FolderList {
        folder: StandardPaths.writableLocation(StandardPaths.DesktopLocation)
        showDirsFirst: false
        showHidden: false
        onStatusChanged: if (status === 1) lookSoon.restart()
        onCountChanged: lookSoon.restart()
    }
    Timer { id: lookSoon; interval: 250; onTriggered: if (list.running) restart(); else list.running = true }
    Timer {
        interval: 120000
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
        m.splice(1, 0, { label: "New folder", action: () => { Ui.run([root.helper, "newfolder"]); lookSoon.restart(); }, facet: "folder" });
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

    // 3.0: the Live desktop, on your main screen. By its file name: the desktop is fine without it.
    Loader {
        id: rail
        anchors.fill: parent
        active: Live.on && Quickshell.screens.length > 0 && root.screen !== null && root.screen.name === Quickshell.screens[0].name
        source: Qt.resolvedUrl("LiveRail.qml")
        onLoaded: { item.screen = root.screen; item.hold = Qt.binding(() => root.hold); }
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
