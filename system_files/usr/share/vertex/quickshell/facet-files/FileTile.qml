import QtQuick

// Vertex Files (4.0): one file or folder, as a big tile (grid) or a row (list).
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
    readonly property bool hidden: name.charAt(0) === "."

    Rectangle {
        id: bg
        anchors.fill: parent
        anchors.margins: tile.gridMode ? 4 : 1
        radius: Theme.cornerR(tile.gridMode ? 12 : 8, 2)
        color: tile.sel ? Theme.acc(0.22) : (m.containsMouse ? Theme.hover : "transparent")
        border.width: tile.sel ? 1 : 0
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
            font.pixelSize: 12
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            maximumLineCount: 2
            elide: Text.ElideRight
        }
    }

    // list: icon, name (and where, for search results), modified, kind, size
    Row {
        visible: !tile.gridMode
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 12
        opacity: tile.cutOut || tile.hidden ? 0.5 : 1
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            names: tile.files ? tile.files.iconsFor(tile.name, tile.isDir, tile.path) : []
            size: 22
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 22 - 12 * 4 - 170 - 160 - 100
            Text {
                width: parent.width
                text: tile.name
                textFormat: Text.PlainText
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 13
                elide: Text.ElideMiddle
            }
            Text {
                visible: tile.arr
                width: parent.width
                text: tile.arr ? tile.model.modelData.in : ""
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 11
                elide: Text.ElideMiddle
            }
        }
        Text { anchors.verticalCenter: parent.verticalCenter; width: 170; text: tile.files && tile.modified ? tile.files.when(tile.modified) : ""; color: Theme.dim; font.family: Theme.font; font.pixelSize: 12 }
        Text { anchors.verticalCenter: parent.verticalCenter; width: 160; text: tile.files ? tile.files.kindOf(tile.name, tile.isDir) : ""; color: Theme.dim; font.family: Theme.font; font.pixelSize: 12; elide: Text.ElideRight }
        Text { anchors.verticalCenter: parent.verticalCenter; width: 100; horizontalAlignment: Text.AlignRight; text: tile.isDir || !tile.files ? "" : tile.files.human(tile.size); color: Theme.dim; font.family: Theme.font; font.pixelSize: 12 }
    }

    MouseArea {
        id: m
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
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
