import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io

// Facet Photos (1.3.0): your pictures in a grid that fills any screen width,
// and a viewer with zoom, turn, slideshow, set as background and move to Trash.
FloatingWindow {
    id: win

    property string startPath: ""

    readonly property string home: Quickshell.env("HOME") || "/"
    readonly property var places: [
        { label: "Pictures",    path: home + "/Pictures",             facet: "photo" },
        { label: "Screenshots", path: home + "/Pictures/Screenshots", facet: "screenshot" },
        { label: "Clips",       path: home + "/Videos/Clips",         facet: "video" },
        { label: "Downloads",   path: home + "/Downloads",            facet: "folder" },
        { label: "Desktop",     path: home + "/Desktop",              facet: "folder" }
    ]

    property string folder: home + "/Pictures"
    property string placeRoot: home + "/Pictures"
    property int index: -1                  // image open in the viewer, -1 = grid
    property bool fullscreen: false
    property bool slideshow: false
    property real zoom: 1
    property int turn: 0
    property string pendingFile: ""

    readonly property bool viewing: index >= 0
    property int listRev: 0                 // bumps when the folder's contents change
    readonly property string currentPath: { listRev; return viewing ? (photos.get(index, "filePath") || "") : ""; }
    readonly property string currentName: { listRev; return viewing ? (photos.get(index, "fileName") || "") : ""; }
    property string shownPath: ""           // the picture you opened, to stay on it when others come and go

    title: viewing ? currentName + " — Vertex Photos" : "Vertex Photos"
    implicitWidth: 1400
    implicitHeight: 860
    color: "#0a0d17"

    // Closing the window ends the app (checked twice: on the signal and by a timer).
    onVisibleChanged: if (!visible && !fullscreen) Qt.quit()
    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: if (!win.visible && !win.fullscreen) Qt.quit()
    }

    Component.onCompleted: {
        var p = startPath.indexOf("file://") === 0 ? decodeURIComponent(startPath.substring(7)) : startPath;
        if (p === "") return;
        var dot = p.lastIndexOf(".");
        // facet-photos ends a folder with "/"
        if (dot > p.lastIndexOf("/") && p.length - dot <= 6) {
            pendingFile = p;
            folder = p.substring(0, p.lastIndexOf("/")) || "/";
        } else {
            folder = p.length > 1 && p.charAt(p.length - 1) === "/" ? p.substring(0, p.length - 1) : p;
        }
        placeRoot = folder;
    }

    function openFolder(path, isPlace) {
        index = -1;
        slideshow = false;
        folder = path;
        if (isPlace) placeRoot = path;
    }
    function upFolder() {
        var p = folder.substring(0, folder.lastIndexOf("/"));
        openFolder(p === "" ? "/" : p, false);
    }
    function toUrl(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/"); }
    function isImage(i) { return i >= 0 && i < photos.count && !photos.get(i, "fileIsDir"); }
    function firstImage() {
        for (var i = 0; i < photos.count; i++) if (isImage(i)) return i;
        return -1;
    }
    function step(d) {
        if (photos.count === 0) return;
        var i = index;
        for (var n = 0; n < photos.count; n++) {
            i = (i + d + photos.count) % photos.count;
            if (isImage(i)) { show(i); return; }
        }
    }
    function show(i) {
        index = i;
        shownPath = currentPath;
        zoom = 1;
        turn = 0;
        picture.panX = 0;
        picture.panY = 0;
        stage.forceActiveFocus();
    }
    function closeViewer() {
        slideshow = false;
        setFullscreen(false);
        index = -1;
        grid.forceActiveFocus();
    }
    function setFullscreen(on) {
        fullscreen = on;
        fsWin.visible = on;
        stage.parent = on ? fsWin.host : body;
        stage.forceActiveFocus();
    }
    function zoomBy(f) {
        zoom = Math.max(1, Math.min(8, zoom * f));
        if (zoom === 1) { picture.panX = 0; picture.panY = 0; }
    }
    function notify(msg) {
        toast.show(msg);
        if (fullscreen) stageToast.show(msg);
    }
    function trashCurrent() {
        if (!viewing) return;
        trash.command = ["gio", "trash", "--", currentPath];
        trash.running = true;
    }

    FolderListModel {
        id: photos
        folder: win.toUrl(win.folder)
        showDirsFirst: true
        showDotAndDotDot: false
        showHidden: false
        caseSensitive: false
        sortField: FolderListModel.Time
        nameFilters: ["*.jpg", "*.jpeg", "*.jfif", "*.png", "*.webp", "*.gif", "*.bmp", "*.avif", "*.heic", "*.heif",
                      "*.jxl", "*.tif", "*.tiff", "*.svg", "*.tga", "*.ico", "*.qoi", "*.exr", "*.hdr"]
        onStatusChanged: {
            if (status !== FolderListModel.Ready) return;
            if (win.pendingFile !== "") {
                var i = indexOf(win.toUrl(win.pendingFile));
                win.pendingFile = "";
                if (i >= 0) win.show(i);
            }
        }
        onCountChanged: {
            if (!win.viewing) return;
            // a new picture (they sort by time) moves the others along: stay on yours
            var at = indexOf(win.toUrl(win.shownPath));
            if (at >= 0) win.index = at;
            win.listRev++;
            if (at >= 0) return;
            // after a delete the next picture slides into the same place
            if (win.isImage(win.index)) win.show(win.index);
            else {
                var i = Math.min(win.index, count - 1);
                while (i >= 0 && !win.isImage(i)) i--;
                if (i < 0) win.closeViewer(); else win.show(i);
            }
        }
    }

    Process {
        id: trash
        onExited: code => win.notify(code === 0 ? "Moved to Trash — you can restore it from Trash in Files"
                                                : "Couldn't move that picture to Trash")
    }

    Process {
        id: paper
        // on Niri the shell draws the background, and only knows Vertex's own pictures
        readonly property bool niri: Quickshell.env("VERTEX_COMPOSITOR") === "niri"
        onExited: code => win.notify(code === 0 && !niri ? "Set as your background"
                                   : niri ? "Your own pictures can't be the background yet — pick one in Settings › Appearance"
                                          : "Couldn't set that picture as your background")
    }

    Timer {
        interval: 4000
        repeat: true
        running: win.slideshow && win.viewing
        onTriggered: win.step(1)
    }

    FullHost { id: fsWin }

    // CI smoke test (FACET_MEDIA_TEST=1): walk through the viewer once and report.
    Timer {
        property int n: 0
        interval: 1500
        repeat: true
        running: Quickshell.env("FACET_MEDIA_TEST") === "1"
        onTriggered: {
            n++;
            if (n === 2) win.setFullscreen(true);
            if (n === 3) { win.zoomBy(2); win.turn = 90; win.step(1); }
            if (n === 4) win.setFullscreen(false);
            if (n === 5) {
                console.info("FACET-PHOTOS viewing=" + win.viewing + " count=" + photos.count + " image=" + picture.status + " name=" + win.currentName);
                win.closeViewer();
                running = false;
            }
        }
    }

    Item {
        id: body
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: "#111830" }
                GradientStop { position: 1; color: "#0a0d17" }
            }
        }

        // ---- places ----
        Column {
            id: side
            x: 18
            y: 18
            width: 210
            spacing: 4

            Row {
                spacing: 10
                Icon { facet: "photo"; size: 24; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    text: "Photos"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                }
            }
            Item { width: 1; height: 10 }

            Repeater {
                model: win.places
                Rectangle {
                    required property var modelData
                    readonly property bool here: win.placeRoot === modelData.path
                    width: side.width
                    height: 40
                    radius: Theme.cornerR(12, 4)
                    color: here ? Theme.pressed : (placeMouse.containsMouse ? Theme.hover : "transparent")
                    Behavior on color { ColorAnimation { duration: Theme.anim } }
                    Rectangle {
                        visible: parent.here
                        width: 3
                        height: 18
                        radius: 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.accent
                    }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 14
                        spacing: 12
                        Icon { facet: modelData.facet; size: 18; anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            text: modelData.label
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 14
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    MouseArea {
                        id: placeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.openFolder(modelData.path, true)
                    }
                }
            }
        }

        // ---- header ----
        Row {
            id: head
            x: side.x + side.width + 24
            y: 18
            height: 40
            spacing: 10

            IconButton {
                visible: win.folder !== win.placeRoot && win.folder !== "/"
                facet: "back"
                onClicked: win.upFolder()
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: win.folder.substring(win.folder.lastIndexOf("/") + 1) || "/"
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 18
                font.weight: Font.DemiBold
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: photos.count === 1 ? "1 item" : photos.count + " items"
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 13
            }
        }
        IconButton {
            anchors.right: parent.right
            anchors.rightMargin: 18
            y: 18
            facet: "slideshow"
            visible: win.firstImage() >= 0
            onClicked: { var i = win.firstImage(); if (i >= 0) { win.show(i); win.slideshow = true; } }
        }

        // ---- grid ----
        GridView {
            id: grid
            anchors {
                left: head.left
                right: parent.right
                top: head.bottom
                bottom: parent.bottom
                topMargin: 14
                rightMargin: 12
            }
            clip: true
            focus: true
            model: photos
            // tiles near 220 px; the count of columns follows the window (ultrawide friendly)
            readonly property int cols: Math.max(2, Math.floor(width / 220))
            cellWidth: Math.floor(width / cols)
            cellHeight: cellWidth
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: true
            Keys.onReturnPressed: {
                if (currentIndex < 0) return;
                if (photos.get(currentIndex, "fileIsDir")) win.openFolder(photos.get(currentIndex, "filePath"), false);
                else win.show(currentIndex);
            }
            Keys.onPressed: event => { if (event.key === Qt.Key_Backspace) win.upFolder(); }

            delegate: Item {
                id: tile
                required property int index
                required property string fileName
                required property string filePath
                required property bool fileIsDir
                required property url fileUrl
                width: grid.cellWidth
                height: grid.cellHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 5
                    radius: Theme.cornerR(12, 4)
                    clip: true
                    color: Theme.field
                    scale: tileMouse.pressed ? 0.97 : (tileMouse.containsMouse ? 1.02 : 1)
                    Behavior on scale { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }

                    Image {
                        anchors.fill: parent
                        visible: !tile.fileIsDir
                        source: tile.fileIsDir ? "" : tile.fileUrl
                        sourceSize.width: 360
                        sourceSize.height: 360
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        autoTransform: true
                        cache: true
                    }
                    Column {
                        visible: tile.fileIsDir
                        anchors.centerIn: parent
                        spacing: 8
                        Icon { facet: "folder"; size: 44; anchors.horizontalCenter: parent.horizontalCenter }
                        Text {
                            width: tile.width - 30
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: tile.fileName
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 13
                        }
                    }
                    // above the picture, or it would hide which one is picked
                    Rectangle {
                        readonly property bool picked: grid.currentIndex === tile.index && grid.activeFocus
                        anchors.fill: parent
                        color: "transparent"
                        radius: parent.radius
                        border.width: picked ? 2 : 1
                        border.color: picked ? Theme.accent : Theme.edge
                    }
                }
                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        grid.currentIndex = tile.index;
                        if (tile.fileIsDir) win.openFolder(tile.filePath, false);
                        else win.show(tile.index);
                    }
                }
            }
        }

        Column {
            anchors.centerIn: grid
            visible: photos.status !== FolderListModel.Loading && photos.count === 0
            spacing: 10
            Icon { facet: "photo"; size: 48; anchors.horizontalCenter: parent.horizontalCenter }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "No pictures here yet"
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 15
            }
        }

        Toast { id: toast }
    }

    // ---- viewer (moves to the full-screen layer and back) ----
    Item {
        id: stage
        parent: body
        anchors.fill: parent
        visible: win.viewing
        z: 10
        focus: win.viewing

        Keys.onPressed: event => {
            switch (event.key) {
            case Qt.Key_Right: case Qt.Key_Down: case Qt.Key_PageDown: win.step(1); break;
            case Qt.Key_Left: case Qt.Key_Up: case Qt.Key_PageUp: win.step(-1); break;
            case Qt.Key_Escape: if (win.fullscreen) win.setFullscreen(false); else win.closeViewer(); break;
            case Qt.Key_F: case Qt.Key_F11: win.setFullscreen(!win.fullscreen); break;
            case Qt.Key_Space: win.slideshow = !win.slideshow; break;
            case Qt.Key_Delete: win.trashCurrent(); break;
            case Qt.Key_Plus: case Qt.Key_Equal: win.zoomBy(1.25); break;
            case Qt.Key_Minus: win.zoomBy(0.8); break;
            case Qt.Key_0: win.zoom = 1; break;
            case Qt.Key_R: win.turn = (win.turn + 90) % 360; break;
            default: return;
            }
            event.accepted = true;
        }

        Rectangle { anchors.fill: parent; color: "#05070d" }

        Item {
            id: area
            anchors.fill: parent
            clip: true

            Image {
                id: picture
                readonly property bool sideways: win.turn % 180 !== 0
                width: sideways ? area.height : area.width
                height: sideways ? area.width : area.height
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: panX
                anchors.verticalCenterOffset: panY
                property real panX: 0
                property real panY: 0
                source: win.viewing ? win.toUrl(win.currentPath) : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                autoTransform: true
                smooth: true
                mipmap: true
                scale: win.zoom
                rotation: win.turn
                Behavior on scale { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                Behavior on rotation { NumberAnimation { duration: Theme.motionNormal; easing.type: Easing.OutBack } }
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
            }

            MouseArea {
                anchors.fill: parent
                property real sx: 0
                property real sy: 0
                cursorShape: win.zoom > 1 ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
                onPressed: mouse => { sx = mouse.x - picture.panX; sy = mouse.y - picture.panY; }
                onPositionChanged: mouse => {
                    if (!pressed || win.zoom <= 1) return;
                    picture.panX = mouse.x - sx;
                    picture.panY = mouse.y - sy;
                }
                onDoubleClicked: {
                    if (win.zoom > 1) { win.zoom = 1; picture.panX = 0; picture.panY = 0; }
                    else win.zoom = 2.5;
                }
                onWheel: wheel => win.zoomBy(wheel.angleDelta.y > 0 ? 1.15 : 1 / 1.15)
            }
            Connections {
                target: win
                function onZoomChanged() { if (win.zoom === 1) { picture.panX = 0; picture.panY = 0; } }
                function onShownPathChanged() { picture.panX = 0; picture.panY = 0; }
            }

            Text {
                anchors.centerIn: parent
                visible: picture.status === Image.Error
                text: "Vertex Photos can't open this picture"
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 15
            }
        }

        // big side arrows
        IconButton {
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: 52
            implicitHeight: 52
            color: Qt.rgba(0.05, 0.07, 0.12, hovered ? 0.85 : 0.5)      // seen on bright pictures too
            facet: "back"
            iconSize: 24
            onClicked: win.step(-1)
        }
        IconButton {
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: 52
            implicitHeight: 52
            color: Qt.rgba(0.05, 0.07, 0.12, hovered ? 0.85 : 0.5)
            facet: "next"
            iconSize: 24
            onClicked: win.step(1)
        }

        // name + close
        Text {
            x: 22
            y: 20
            width: parent.width - 100
            elide: Text.ElideMiddle
            text: win.currentName
            textFormat: Text.PlainText
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 15
            style: Text.Raised
            styleColor: "#000000"
        }
        IconButton {
            anchors.right: parent.right
            anchors.rightMargin: 16
            y: 12
            color: Qt.rgba(0.05, 0.07, 0.12, hovered ? 0.85 : 0.5)
            facet: "close"
            onClicked: win.closeViewer()
        }

        // tool strip
        Glass {
            id: strip
            strong: true
            revealed: win.viewing
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 22
            width: tools.implicitWidth + 20
            height: 56
            radius: 28

            Row {
                id: tools
                anchors.centerIn: parent
                spacing: 4
                IconButton { facet: "zoom-out"; onClicked: win.zoomBy(0.8) }
                Text {
                    width: 52
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: Math.round(win.zoom * 100) + "%"
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 13
                }
                IconButton { facet: "zoom-in"; onClicked: win.zoomBy(1.25) }
                IconButton { facet: "rotate"; onClicked: win.turn = (win.turn + 90) % 360 }
                IconButton { facet: win.slideshow ? "pause" : "slideshow"; active: win.slideshow; onClicked: win.slideshow = !win.slideshow }
                IconButton {
                    facet: "background"
                    onClicked: {
                        if (paper.running) return;
                        paper.command = ["facet-media", "wallpaper", win.currentPath];
                        paper.running = true;
                    }
                }
                IconButton {
                    facet: "files"
                    onClicked: Quickshell.execDetached(["dolphin", "--select", win.currentPath])
                }
                IconButton { facet: "trash"; onClicked: win.trashCurrent() }
                IconButton { facet: win.fullscreen ? "fullscreen-exit" : "fullscreen"; onClicked: win.setFullscreen(!win.fullscreen) }
            }
        }

        Toast { id: stageToast; visible: win.fullscreen && opacity > 0 }
    }
}
