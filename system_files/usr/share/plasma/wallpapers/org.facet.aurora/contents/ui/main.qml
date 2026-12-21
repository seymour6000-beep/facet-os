import QtQuick
import org.kde.plasma.plasmoid
import org.kde.taskmanager as TaskManager

// Facet Aurora, animated: the static Facet Aurora picture underneath, with soft
// colour glows drifting and breathing over it and a faint band of light
// sweeping across. Very light on the GPU (a few textured layers moving), and it
// stops completely while any window is maximised or full screen (games).
WallpaperItem {
    id: root

    // Closest-shaped Vertex Glow picture for this screen (3.7.0; was Facet Aurora).
    readonly property var sizes: [
        [3440, 1440], [5120, 1440], [2560, 1080], [3840, 2160], [2560, 1600],
        [2048, 1536], [1440, 2560], [2160, 3840]
    ]
    readonly property string picture: {
        var r = width > 0 && height > 0 ? width / height : 16 / 9;
        var best = sizes[0], bestDiff = 1e9;
        for (var i = 0; i < sizes.length; i++) {
            var d = Math.abs(Math.log((sizes[i][0] / sizes[i][1]) / r));
            if (d < bestDiff) { bestDiff = d; best = sizes[i]; }
        }
        return "file:///usr/share/wallpapers/VertexGlow/contents/images/" + best[0] + "x" + best[1] + ".jpg";
    }

    property bool hold: false
    readonly property bool moving: !hold && root.visible

    Rectangle {
        anchors.fill: parent
        color: "#0b1226"
    }

    Image {
        anchors.fill: parent
        source: root.picture
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(root.width, root.height)
        asynchronous: true
        smooth: true
    }

    // Soft colour glows. Sizes and paths are relative to the screen, so any
    // shape works: 16:9, 21:9 ultrawide, 32:9, portrait.
    Item {
        id: glows
        anchors.fill: parent
        opacity: 0.85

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
                source: Qt.resolvedUrl("../images/" + modelData.img + ".png")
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
    }

    // A faint band of light that sweeps across now and then.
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

    // Pause while a window is maximised or full screen (games, videos).
    TaskManager.TasksModel {
        id: tasks
        filterMinimized: true
    }
    Repeater {
        id: watch
        model: tasks
        delegate: Item {
            required property var model
            readonly property bool big: model.IsMaximized === true || model.IsFullScreen === true
            visible: false
        }
    }
    Timer {
        interval: 1500
        running: true
        repeat: true
        onTriggered: {
            var any = false;
            for (var i = 0; i < watch.count; i++) {
                var it = watch.itemAt(i);
                if (it && it.big) { any = true; break; }
            }
            root.hold = any;
        }
    }
}
