import QtQuick

// A site's icon, or its first letter on a small Vertex tile when there isn't one yet.
Item {
    id: f
    property url source: ""
    property string url: ""
    property string title: ""
    property int size: 16
    width: size
    height: size
    readonly property string host: (/^[a-z]+:\/\/(?:www\.)?([^\/?#]+)/i.exec(url) || ["", ""])[1]
    Image {
        id: img
        anchors.fill: parent
        source: f.source != "" ? f.source : (f.url !== "" && f.url.indexOf("http") === 0 ? "image://favicon/" + f.url : "")
        sourceSize: Qt.size(f.size * 2, f.size * 2)
        smooth: true
        asynchronous: true
        visible: status === Image.Ready && implicitWidth > 1
    }
    CutRect {
        anchors.fill: parent
        visible: !img.visible
        cut: f.size * 0.3
        fill: Qt.hsla(((f.host.charCodeAt(0) || 0) * 37 % 60 + 220) / 360, 0.55, 0.45, 1)
        Text {
            anchors.centerIn: parent
            text: (f.host || f.title || "?").charAt(0).toUpperCase()
            color: "white"
            font.family: Theme.font
            font.pixelSize: Math.round(f.size * 0.6)
            font.weight: Font.Bold
        }
    }
}
