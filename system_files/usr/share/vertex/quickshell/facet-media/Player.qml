import QtQuick
import QtMultimedia
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io

// Facet Player (1.3.0): videos and music. Hardware decoding through Qt Multimedia
// (FFmpeg), a calm glass control strip that fades away while you watch, full
// screen, subtitles that are inside the file, recent files and drag-and-drop.
FloatingWindow {
    id: win

    property string startPath: ""

    readonly property string home: Quickshell.env("HOME") || "/"
    property string libRoot: home + "/Videos"
    property string libFolder: home + "/Videos"
    property string current: ""             // path of what's playing
    property bool fullscreen: false
    property bool controlsShown: true
    property var recent: []

    readonly property bool loaded: current !== ""
    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    readonly property bool failed: loaded && player.error !== MediaPlayer.NoError
    readonly property string currentName: current.substring(current.lastIndexOf("/") + 1)

    title: loaded ? currentName + " — Vertex Player" : "Vertex Player"
    implicitWidth: 1280
    implicitHeight: 760
    color: "#05070d"

    onVisibleChanged: if (!visible && !fullscreen) Qt.quit()
    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: if (!win.visible && !win.fullscreen) Qt.quit()
    }

    // 4.0: a playing video keeps the screen on (music doesn't)
    Loader {
        id: awake
        source: Qt.resolvedUrl("KeepAwake.qml")
        onLoaded: { item.window = win; item.enabled = Qt.binding(() => win.playing && player.hasVideo && win.visible); }
    }

    Component.onCompleted: {
        recentProc.running = true;
        if (startPath !== "") open(startPath);
    }

    function isAudio(fname) {
        var ext = String(fname).split(".").pop().toLowerCase();
        return ["mp3", "flac", "ogg", "opus", "m4a", "aac", "wav", "wma"].indexOf(ext) >= 0;
    }
    function toUrl(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/"); }
    function open(p) {
        p = String(p);
        if (p.indexOf("file://") === 0) p = decodeURIComponent(p.substring(7));
        if (p === "") return;
        if (p.length > 1 && p.charAt(p.length - 1) === "/") {       // a folder: show what's in it
            libRoot = libFolder = p.substring(0, p.length - 1);
            return;
        }
        current = p;
        player.source = toUrl(p);
        player.play();
        Quickshell.execDetached(["facet-media", "recent-add", p]);
        poke();
        stage.forceActiveFocus();
    }
    function closeMedia() {
        player.stop();
        player.source = "";
        current = "";
        setFullscreen(false);
        recentProc.running = true;
    }
    function toggle() {
        if (!loaded) return;
        if (playing) player.pause(); else player.play();
        poke();
    }
    function seekBy(ms) {
        if (!player.seekable) return;
        player.position = Math.max(0, Math.min(player.duration, player.position + ms));
        poke();
    }
    function setVolume(v) {
        audio.volume = Math.max(0, Math.min(1, v));
        if (audio.volume > 0) audio.muted = false;
        poke();
    }
    function cycleSubtitles() {
        var n = player.subtitleTracks.length;
        if (n === 0) return;
        player.activeSubtitleTrack = player.activeSubtitleTrack + 1 >= n ? -1 : player.activeSubtitleTrack + 1;
        poke();
    }
    function setFullscreen(on) {
        fullscreen = on;
        fsWin.visible = on;
        stage.parent = on ? fsWin.host : body;
        stage.forceActiveFocus();
        poke();
    }
    function poke() {
        controlsShown = true;
        hideControls.restart();
    }
    function clock(ms) {
        var t = Math.max(0, Math.floor(ms / 1000));
        var h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60, s = t % 60;
        return (h > 0 ? h + ":" + (m < 10 ? "0" : "") : "") + m + ":" + (s < 10 ? "0" : "") + s;
    }

    MediaPlayer {
        id: player
        audioOutput: AudioOutput { id: audio }
        videoOutput: video
        onMediaStatusChanged: if (mediaStatus === MediaPlayer.EndOfMedia) win.poke()
    }

    Process {
        id: recentProc
        command: ["facet-media", "recent"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.recent = JSON.parse(this.text); } catch (e) { win.recent = []; }
            }
        }
    }

    Timer {
        id: hideControls
        interval: 2600
        onTriggered: if (win.playing && !stripHover.hovered) win.controlsShown = false
    }

    FolderListModel {
        id: lib
        folder: win.toUrl(win.libFolder)
        showDirsFirst: true
        showDotAndDotDot: false
        caseSensitive: false
        sortField: FolderListModel.Time
        nameFilters: ["*.mp4", "*.mkv", "*.webm", "*.mov", "*.avi", "*.m4v", "*.ts", "*.flv", "*.wmv", "*.mpg", "*.mpeg",
                      "*.mp3", "*.flac", "*.ogg", "*.opus", "*.m4a", "*.aac", "*.wav", "*.wma"]
    }

    FullHost { id: fsWin }

    // CI smoke test (FACET_MEDIA_TEST=1): play, go full screen and back, report.
    Timer {
        property int n: 0
        interval: 1500
        repeat: true
        running: Quickshell.env("FACET_MEDIA_TEST") === "1"
        onTriggered: {
            n++;
            if (n === 2) win.setFullscreen(true);
            if (n === 3) { win.seekBy(1000); win.setVolume(0.5); }
            if (n === 4) win.setFullscreen(false);
            if (n === 5) {
                console.info("FACET-PLAYER loaded=" + win.loaded + " video=" + player.hasVideo + " pos=" + player.position
                             + " dur=" + player.duration + " error=" + player.error + " " + player.errorString
                             + " recent=" + win.recent.length);
                running = false;
            }
        }
    }

    Item {
        id: body
        anchors.fill: parent

        // ---- library (shown when nothing is playing) ----
        Item {
            anchors.fill: parent
            visible: !win.loaded

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0; color: "#111830" }
                    GradientStop { position: 1; color: "#0a0d17" }
                }
            }

            Row {
                id: libHead
                x: 24
                y: 20
                spacing: 12
                Icon { facet: "play"; size: 24; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Player"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                }
                Item { width: 18; height: 1 }
                Repeater {
                    model: [
                        { label: "Videos", path: win.home + "/Videos", facet: "video" },
                        { label: "Music",  path: win.home + "/Music",  facet: "music" },
                        { label: "Clips",  path: win.home + "/Videos/Clips", facet: "screenshot" }
                    ]
                    Rectangle {
                        required property var modelData
                        readonly property bool here: win.libRoot === modelData.path
                        anchors.verticalCenter: parent.verticalCenter
                        width: tabRow.implicitWidth + 28
                        height: 36
                        radius: Theme.cornerR(18, 5)
                        color: here ? Theme.pressed : (tabMouse.containsMouse ? Theme.hover : "transparent")
                        border.width: here ? 1 : 0
                        border.color: Theme.edge
                        Row {
                            id: tabRow
                            anchors.centerIn: parent
                            spacing: 8
                            Icon { facet: modelData.facet; size: 16; anchors.verticalCenter: parent.verticalCenter }
                            Text {
                                text: modelData.label
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 14
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                        MouseArea {
                            id: tabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { win.libRoot = modelData.path; win.libFolder = modelData.path; }
                        }
                    }
                }
            }

            // recent files
            Column {
                id: recentCol
                x: 24
                anchors.top: libHead.bottom
                anchors.topMargin: 22
                width: 340
                spacing: 4
                visible: win.recent.length > 0
                Text {
                    text: "Recent"
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 13
                    bottomPadding: 6
                }
                Repeater {
                    model: win.recent.slice(0, 12)
                    Rectangle {
                        required property string modelData
                        width: recentCol.width
                        height: 38
                        radius: Theme.cornerR(12, 4)
                        color: recentMouse.containsMouse ? Theme.hover : "transparent"
                        Row {
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10
                            Icon {
                                facet: win.isAudio(modelData) ? "music" : "video"
                                size: 16
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                width: recentCol.width - 46
                                elide: Text.ElideMiddle
                                text: modelData.substring(modelData.lastIndexOf("/") + 1)
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 13
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                        MouseArea {
                            id: recentMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.open(modelData)
                        }
                    }
                }
            }

            // folder contents
            Item {
                anchors {
                    left: recentCol.visible ? recentCol.right : parent.left
                    leftMargin: 24
                    right: parent.right
                    rightMargin: 24
                    top: libHead.bottom
                    topMargin: 22
                    bottom: parent.bottom
                    bottomMargin: 18
                }

                Row {
                    id: crumbs
                    spacing: 8
                    height: 32
                    IconButton {
                        visible: win.libFolder !== win.libRoot
                        implicitWidth: 32
                        implicitHeight: 32
                        facet: "back"
                        iconSize: 16
                        onClicked: win.libFolder = win.libFolder.substring(0, win.libFolder.lastIndexOf("/"))
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: win.libFolder.substring(win.libFolder.lastIndexOf("/") + 1)
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 13
                    }
                }

                GridView {
                    id: libGrid
                    anchors.fill: parent
                    anchors.topMargin: 40
                    clip: true
                    model: lib
                    readonly property int cols: Math.max(1, Math.floor(width / 300))
                    cellWidth: Math.floor(width / cols)
                    cellHeight: 56
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: Item {
                        id: row
                        required property string fileName
                        required property string filePath
                        required property bool fileIsDir
                        width: libGrid.cellWidth
                        height: libGrid.cellHeight
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 4
                            radius: Theme.cornerR(12, 4)
                            color: rowMouse.containsMouse ? Theme.hover : Theme.field
                            border.width: 1
                            border.color: Theme.edge
                            Row {
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 12
                                Icon {
                                    facet: row.fileIsDir ? "folder" : (win.isAudio(row.fileName) ? "music" : "video")
                                    size: 20
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    width: libGrid.cellWidth - 60
                                    elide: Text.ElideMiddle
                                    textFormat: Text.PlainText
                                    text: row.fileName
                                    color: Theme.text
                                    font.family: Theme.font
                                    font.pixelSize: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }
                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (row.fileIsDir) win.libFolder = row.filePath;
                                else win.open(row.filePath);
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 40
                    wrapMode: Text.WordWrap
                    visible: lib.status !== FolderListModel.Loading && lib.count === 0
                    horizontalAlignment: Text.AlignHCenter
                    text: "Nothing here yet.\nDrop a video or song anywhere on this window to play it."
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 15
                    lineHeight: 1.3
                }
            }
        }

        DropArea {
            anchors.fill: parent
            onDropped: drop => { if (drop.hasUrls && drop.urls.length > 0) win.open(drop.urls[0].toString()); }
        }
    }

    // ---- the picture and its controls (moves to the full-screen layer and back) ----
    Item {
        id: stage
        parent: body
        anchors.fill: parent
        visible: win.loaded
        focus: win.loaded

        Keys.onPressed: event => {
            switch (event.key) {
            case Qt.Key_Space: case Qt.Key_K: case Qt.Key_MediaTogglePlayPause: win.toggle(); break;
            case Qt.Key_Right: win.seekBy(5000); break;
            case Qt.Key_Left: win.seekBy(-5000); break;
            case Qt.Key_L: win.seekBy(10000); break;
            case Qt.Key_J: win.seekBy(-10000); break;
            case Qt.Key_Up: win.setVolume(audio.volume + 0.05); break;
            case Qt.Key_Down: win.setVolume(audio.volume - 0.05); break;
            case Qt.Key_M: audio.muted = !audio.muted; win.poke(); break;
            case Qt.Key_S: win.cycleSubtitles(); break;
            case Qt.Key_F: case Qt.Key_F11: win.setFullscreen(!win.fullscreen); break;
            case Qt.Key_Escape: if (win.fullscreen) win.setFullscreen(false); else win.closeMedia(); break;
            default: return;
            }
            event.accepted = true;
        }

        Rectangle { anchors.fill: parent; color: "black" }

        VideoOutput {
            id: video
            anchors.fill: parent
            fillMode: VideoOutput.PreserveAspectFit
            visible: player.hasVideo
        }

        // music: a quiet card instead of a black screen
        Column {
            anchors.centerIn: parent
            visible: !player.hasVideo && !win.failed
            spacing: 16
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 200
                height: 200
                radius: Theme.cornerR(36, 10)
                gradient: Gradient {
                    GradientStop { position: 0; color: Theme.accent }
                    GradientStop { position: 1; color: Theme.accent2 }
                }
                rotation: win.playing ? 0 : -4
                Behavior on rotation { NumberAnimation { duration: Theme.motionSlow; easing.type: Easing.OutBack } }
                Icon { anchors.centerIn: parent; facet: "music"; size: 84 }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, stage.width - 80)
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
                text: win.currentName
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 18
            }
        }

        // couldn't play
        Column {
            anchors.centerIn: parent
            visible: win.failed
            spacing: 12
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Vertex Player can't play this file"
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 18
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(560, stage.width - 60)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: player.errorString
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 13
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                Rectangle {
                    width: vlcText.implicitWidth + 32
                    height: 40
                    radius: Theme.cornerR(20, 5)
                    color: vlcMouse.containsMouse ? Theme.accent : Theme.acc(0.75)
                    Text {
                        id: vlcText
                        anchors.centerIn: parent
                        text: "Open in VLC"
                        color: "white"
                        font.family: Theme.font
                        font.pixelSize: 14
                    }
                    MouseArea {
                        id: vlcMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Quickshell.execDetached(["flatpak", "run", "org.videolan.VLC", win.current]);
                            win.closeMedia();
                        }
                    }
                }
                IconButton {
                    facet: "files"
                    onClicked: Quickshell.execDetached(["dolphin", "--select", win.current])
                }
                IconButton { facet: "close"; onClicked: win.closeMedia() }
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: win.controlsShown ? Qt.ArrowCursor : Qt.BlankCursor
            onPositionChanged: win.poke()
            onClicked: win.toggle()
            onDoubleClicked: { win.toggle(); win.setFullscreen(!win.fullscreen); }     // undo the first click's pause
            onWheel: wheel => win.setVolume(audio.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))
        }

        // title + close
        Item {
            anchors.fill: parent
            opacity: win.controlsShown ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.motionNormal } }

            Rectangle {
                width: parent.width
                height: 90
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.55) }
                    GradientStop { position: 1; color: "transparent" }
                }
            }
            Text {
                x: 22
                y: 20
                width: parent.width - 120
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: win.currentName
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 15
            }
            IconButton {
                anchors.right: parent.right
                anchors.rightMargin: 16
                y: 12
                facet: "close"
                onClicked: win.closeMedia()
            }

            Glass {
                id: strip
                strong: true
                revealed: win.loaded
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 22
                width: Math.min(parent.width - 40, 980)
                height: 64
                radius: 32

                HoverHandler { id: stripHover }

                Row {
                    id: leftTools
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    IconButton { facet: "back-10"; onClicked: win.seekBy(-10000) }
                    IconButton {
                        implicitWidth: 46
                        implicitHeight: 46
                        facet: win.playing ? "pause" : "play"
                        iconSize: 22
                        onClicked: win.toggle()
                    }
                    IconButton { facet: "forward-10"; onClicked: win.seekBy(10000) }
                }

                Text {
                    id: posText
                    anchors.left: leftTools.right
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.clock(player.position)
                    color: Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: 12
                }
                FSlider {
                    id: seek
                    anchors.left: posText.right
                    anchors.leftMargin: 12
                    anchors.right: durText.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    value: player.duration > 0 ? player.position / player.duration : 0
                    onMoved: v => { if (player.seekable) player.position = v * player.duration; win.poke(); }
                }
                Text {
                    id: durText
                    anchors.right: rightTools.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.clock(player.duration)
                    color: Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: 12
                }

                Row {
                    id: rightTools
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    IconButton {
                        facet: audio.muted || audio.volume === 0 ? "vol-muted" : (audio.volume < 0.34 ? "vol-0" : (audio.volume < 0.67 ? "vol-1" : "vol-2"))
                        onClicked: { audio.muted = !audio.muted; win.poke(); }
                    }
                    FSlider {
                        width: 90
                        anchors.verticalCenter: parent.verticalCenter
                        value: audio.muted ? 0 : audio.volume
                        onMoved: v => win.setVolume(v)
                    }
                    IconButton {
                        visible: player.subtitleTracks.length > 0
                        facet: "subtitles"
                        active: player.activeSubtitleTrack >= 0
                        onClicked: win.cycleSubtitles()
                    }
                    IconButton { facet: "folder"; onClicked: win.closeMedia() }
                    IconButton { facet: win.fullscreen ? "fullscreen-exit" : "fullscreen"; onClicked: win.setFullscreen(!win.fullscreen) }
                }
            }
        }
    }
}
