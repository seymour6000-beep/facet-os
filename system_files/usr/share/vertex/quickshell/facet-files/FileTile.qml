import QtQuick

// Alloy Files (4.0): one file or folder, as a big tile (grid) or a row (list).
// Works for the folder itself (FolderListModel) and for search results (a list).
Item {
    id: tile
    required property int index
    required property var model
    property var files: null
    property bool gridMode: true

    // search results are a plain list; the folder is a FolderListModel (it has filePath)
    readonly property bool arr: model.filePath === undefined
    readonly property string name: arr ? model.modelData.name : (model.fileName || "")
    readonly property string path: arr ? model.modelData.path : (model.filePath || "")
    readonly property bool isDir: arr ? model.modelData.dir === true : model.fileIsDir === true
    readonly property real size: arr ? model.modelData.size : (model.fileSize || 0)
    readonly property var modified: arr ? new Date(model.modelData.mtime * 1000) : model.fileModified
    readonly property bool sel: files ? files.isSel(path) : false
    readonly property bool cutOut: files ? files.clip.cut && files.clip.paths.indexOf(path) >= 0 : false
    readonly property bool picture: files && !isDir ? files.isPicture(name) : false
    readonly property bool lit: files !== null && isDir && path !== "" && files.dropOn === path && over.containsDrag
    readonly property bool hidden: name.charAt(0) === "."

    readonly property bool roomy: width > 820          // the list's other columns fit
    SlantBox {          // the list: a plate behind the row
        visible: !tile.gridMode && (tile.sel || tile.lit || m.containsMouse)
        anchors.fill: parent
        flatLeft: true
        color: tile.lit ? Theme.accentLight : tile.sel ? Theme.picked : Theme.over(0.05)
    }
    Rectangle {
        id: bg
        visible: tile.gridMode
        anchors.fill: parent
        anchors.margins: tile.gridMode ? 4 : 1
        radius: Theme.cornerR(tile.gridMode ? 12 : 8, 2)
        color: tile.lit ? Theme.acc(0.35) : tile.sel ? Theme.acc(0.22) : (m.containsMouse ? Theme.hover : "transparent")
        border.width: tile.sel || tile.lit ? 1 : 0
        border.color: Theme.lit(0.5)
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    }

    // grid: icon (or picture) over the name
    Item {
        visible: tile.gridMode
        anchors.fill: parent
        opacity: tile.cutOut || tile.hidden ? 0.5 : 1
        Item {
            id: art
            width: 72
            height: 72
            anchors.horizontalCenter: parent.horizontalCenter
            y: 12
            Icon {
                anchors.centerIn: parent
                visible: !thumb.visible
                names: tile.files ? tile.files.iconsFor(tile.name, tile.isDir, tile.path) : []
                size: 64
            }
            Image {
                id: thumb
                anchors.fill: parent
                visible: tile.picture && status === Image.Ready
                source: tile.picture && tile.gridMode ? tile.files.fileUrl(tile.path) : ""
                sourceSize: Qt.size(144, 144)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: true
            }
        }
        Text {
            anchors.top: art.bottom
            anchors.topMargin: 8
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 16
            horizontalAlignment: Text.AlignHCenter
            text: tile.name
            textFormat: Text.PlainText
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 14
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            maximumLineCount: 2
            elide: Text.ElideRight
        }
    }

    // list: icon, name (and where, for search results), modified, kind, size
    Row {
        visible: !tile.gridMode
        anchors.fill: parent
        anchors.leftMargin: 24
        anchors.rightMargin: 26      // (the same as the headings over the columns)
        spacing: 12
        opacity: tile.cutOut || tile.hidden ? 0.5 : 1
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            names: tile.files ? tile.files.iconsFor(tile.name, tile.isDir, tile.path) : []
            size: 26
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: tile.roomy ? parent.width - 26 - 12 * 4 - 170 - 160 - 100 : parent.width - 26 - 12 - 20
            Text {
                width: parent.width
                text: tile.name
                textFormat: Text.PlainText
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 18
                font.weight: tile.sel ? Font.DemiBold : Font.Medium
                elide: Text.ElideMiddle
            }
            Text {
                visible: tile.arr
                width: parent.width
                text: tile.arr ? tile.model.modelData.in : ""
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 12
                elide: Text.ElideMiddle
            }
        }
        Text { visible: tile.roomy; anchors.verticalCenter: parent.verticalCenter; width: 170; text: tile.files && tile.modified ? tile.files.when(tile.modified) : ""; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
        Text { visible: tile.roomy; anchors.verticalCenter: parent.verticalCenter; width: 160; text: tile.files ? tile.files.kindOf(tile.name, tile.isDir) : ""; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14; elide: Text.ElideRight }
        Text { visible: tile.roomy; anchors.verticalCenter: parent.verticalCenter; width: 100; horizontalAlignment: Text.AlignRight; text: tile.isDir || !tile.files ? "" : tile.files.human(tile.size); color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
    }

    // 4.2: drag the selected files to a folder, a place in the sidebar, another Files
    // window or another app. Only their names travel; whoever gets them does the work,
    // and Files always asks "move or copy?" first.
    Item {
        id: ghost
        property var urls: []
        Drag.active: m.drag.active
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
        Drag.proposedAction: Qt.CopyAction
        Drag.mimeData: ({ "text/uri-list": ghost.urls.join("\r\n") + "\r\n" })
        Drag.imageSource: pill.shot
        Drag.hotSpot.x: 14
        Drag.hotSpot.y: 14
        Drag.onActiveChanged: if (tile.files) tile.files.dragging = Drag.active
        Drag.onDragFinished: if (tile.files) { tile.files.dragging = false; tile.files.dropOn = ""; }
    }
    // what follows the pointer: the name, or how many
    Rectangle {
        id: pill
        property string shot: ""
        property var kept: null            // the picture lives as long as this does
        property string label: ""
        visible: false
        width: Math.min(240, pillText.implicitWidth + 28)
        height: 30
        radius: Theme.cornerR(8, 2)
        color: Theme.light ? "#ffffff" : Theme.bandTab
        border.width: 1
        border.color: Theme.accent
        Text { id: pillText; x: 14; width: Math.min(212, implicitWidth); anchors.verticalCenter: parent.verticalCenter; text: pill.label; textFormat: Text.PlainText; elide: Text.ElideMiddle; color: Theme.text; font.family: Theme.font; font.pixelSize: 14 }
    }
    DropArea {
        id: over
        anchors.fill: parent
        enabled: tile.files !== null && tile.isDir && !tile.files.inTrash
        keys: ["text/uri-list"]
        onEntered: drag => {
            // a folder that's being dragged itself isn't a place to drop
            if (tile.files.dragging && tile.sel) { drag.accepted = false; return; }
            tile.files.dropOn = tile.path;
            drag.accept(Qt.CopyAction);
        }
        onExited: if (tile.files.dropOn === tile.path) tile.files.dropOn = ""
        onDropped: drop => {
            var p = mapToItem(tile.files.contentItem, drop.x, drop.y);
            drop.accept(Qt.CopyAction);
            tile.files.dropped(drop.urls, tile.path, tile.name, p.x, p.y);
        }
    }

    MouseArea {
        id: m
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        // (the list scrolls with the wheel; holding a file and moving drags the file)
        preventStealing: true
        drag.target: tile.files && !tile.files.inTrash && (pressedButtons & Qt.LeftButton) ? ghost : null
        drag.threshold: 10
        onPressed: mouse => {
            if (!tile.files || mouse.button !== Qt.LeftButton) return;
            // dragging something that isn't selected drags just that
            var ps = tile.sel ? tile.files.selPaths() : [tile.path];
            ghost.urls = ps.map(p => tile.files.fileUrl(p));
            pill.label = ps.length === 1 ? tile.name : ps.length + " items";
            pill.shot = "";
            pill.grabToImage(r => { pill.kept = r; pill.shot = r.url; });
        }
        onClicked: mouse => {
            if (!tile.files) return;
            if (mouse.button === Qt.RightButton) {
                if (!tile.sel) tile.files.pick(tile.index, tile.path, 0);
                var p = mapToItem(tile.files.contentItem, mouse.x, mouse.y);
                tile.files.menuFor = { x: p.x, y: p.y, path: tile.path, dir: tile.isDir };
                return;
            }
            tile.files.menuFor = null;
            tile.files.pick(tile.index, tile.path, mouse.modifiers);
        }
        onDoubleClicked: if (tile.files) tile.files.open(tile.path, tile.isDir)
    }
}
