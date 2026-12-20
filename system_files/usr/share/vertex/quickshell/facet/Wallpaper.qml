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
    property var items: []
    property string selected: ""
    readonly property string helper: "/usr/libexec/facet/desktop-items.py"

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

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            root.selected = "";
            if (mouse.button === Qt.RightButton)
                Ui.openMenu(Menus.desktop(), mouse.x, root.screen, mouse.y);
            else
                Ui.closeAll();
        }
    }

    Grid {
        id: grid
        x: 20
        y: 20
        flow: Grid.TopToBottom
        rows: Math.max(1, Math.floor((root.height - Theme.barHeight2 - 40) / 118))
        spacing: 8

        Repeater {
            model: root.items
            delegate: Item {
                id: tile
                required property var modelData
                readonly property bool sel: root.selected === modelData.path
                width: 104
                height: 110

                Rectangle {
                    anchors.fill: parent
                    color: tile.sel ? Theme.lit(0.22) : (hov.hovered ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                    border.width: tile.sel ? 1 : 0
                    border.color: Theme.edgeLit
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
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        root.selected = tile.modelData.path;
                        if (mouse.button === Qt.RightButton) {
                            var pt = mapToItem(null, mouse.x, mouse.y);
                            Ui.openMenu(root.itemMenu(tile.modelData), pt.x, root.screen, pt.y);
                        } else {
                            Ui.closeAll();
                        }
                    }
                    onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) root.openItem(tile.modelData); }
                }
            }
        }
    }
}
