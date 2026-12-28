import QtQuick
import org.kde.plasma.plasmoid
import org.kde.taskmanager as TaskManager

// The northern lights, moving: six renders of the same sky, each a little further on and
// back to the first, melting one into the next (the same as on Niri, Wallpaper.qml). It stops
// completely while any window is maximised or full screen (games).
WallpaperItem {
    id: root

    property bool hold: false
    readonly property bool moving: !hold && root.visible
    readonly property int count: 6
    property real at: 0

    Rectangle {
        anchors.fill: parent
        color: "#04141a"
    }
    NumberAnimation on at {
        paused: !root.moving
        loops: Animation.Infinite
        from: 0; to: root.count
        duration: 66000
    }
    Repeater {
        model: root.count
        delegate: Image {
            required property int index
            readonly property real since: (root.at - index + root.count) % root.count
            anchors.fill: parent
            source: Qt.resolvedUrl("../images/sky-" + index + ".jpg")
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            visible: since < 2 && status === Image.Ready
            opacity: Math.min(1, since)
            z: since < 1 ? 2 : 1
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
