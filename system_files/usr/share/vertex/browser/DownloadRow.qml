import QtQuick
import QtWebEngine
import "store.js" as Store

// One download: name, how far along it is, and Open / Show in folder / Cancel.
Item {
    id: row
    property var item
    readonly property var d: item ? item.download : null
    readonly property bool live: !!d && item.state === "progress"
    height: 58

    function size(n) {
        if (!n || n < 0) return "";
        if (n < 1024 * 1024) return Math.max(1, Math.round(n / 1024)) + " KB";
        if (n < 1024 * 1024 * 1024) return (n / 1048576).toFixed(1) + " MB";
        return (n / 1073741824).toFixed(2) + " GB";
    }
    function folderOf(p) { return p.slice(0, p.lastIndexOf("/")); }

    CutRect { anchors.fill: parent; cut: 9; fill: ma.containsMouse ? Theme.hover : "transparent" }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onDoubleClicked: if (row.item.state === "done") Qt.openUrlExternally(Store.fileUrl(row.item.path)) }
    VIcon { x: 12; name: row.item.state === "done" ? "doc-new" : "download"; size: 22; anchors.verticalCenter: parent.verticalCenter; opacity: row.item.state === "cancelled" || row.item.state === "failed" ? 0.4 : 0.9 }
    Column {
        x: 46
        width: parent.width - x - btns.width - 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
        Text {
            width: parent.width
            text: row.item.name
            textFormat: Text.PlainText
            elide: Text.ElideMiddle
            color: row.item.state === "cancelled" || row.item.state === "failed" ? Theme.faint : Theme.text
            font.family: Theme.font; font.pixelSize: 13
            font.strikeout: row.item.state === "cancelled"
        }
        Rectangle {
            visible: row.live
            width: parent.width; height: 3
            color: Qt.rgba(1, 1, 1, 0.08)
            Rectangle {
                height: parent.height
                width: row.d && row.d.totalBytes > 0 ? parent.width * row.d.receivedBytes / row.d.totalBytes : parent.width * 0.2
                gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Theme.accent } GradientStop { position: 1; color: Theme.accent2 } }
            }
        }
        Text {
            text: row.live ? (row.size(row.d.receivedBytes) + (row.d.totalBytes > 0 ? " of " + row.size(row.d.totalBytes) : "") + (row.d.isPaused ? " · paused" : ""))
                 : row.item.state === "done" ? "Done" + (row.item.time ? " · " + new Date(row.item.time).toLocaleDateString(Qt.locale(), "MMM d") : "")
                 : row.item.state === "cancelled" ? "Cancelled" : row.item.state === "failed" ? "Didn't finish" : ""
            color: Theme.faint; font.family: Theme.font; font.pixelSize: 11
        }
    }
    Row {
        id: btns
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        IconBtn { visible: row.item.state === "done"; icon: "external"; iconSize: 15; tip: "Open"; onClicked: Qt.openUrlExternally(Store.fileUrl(row.item.path)) }
        IconBtn { visible: row.item.state === "done"; icon: "folder"; iconSize: 15; tip: "Show in folder"; onClicked: Qt.openUrlExternally(Store.fileUrl(row.folderOf(row.item.path))) }
        IconBtn { visible: row.live; icon: row.live && row.d.isPaused ? "play" : "pause"; iconSize: 15; tip: row.live && row.d.isPaused ? "Resume" : "Pause"; onClicked: row.d.isPaused ? row.d.resume() : row.d.pause() }
        IconBtn { visible: row.live; icon: "close"; iconSize: 13; tip: "Cancel"; onClicked: row.d.cancel() }
    }
}
