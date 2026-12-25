import QtQuick

// 5.3: an app's own picture from Flathub, with a plain one until it's there.
Item {
    id: ic
    property string source: ""
    property int size: 56
    width: size
    height: size
    Icon { anchors.fill: parent; visible: pic.status !== Image.Ready; size: ic.size; names: ["software-store", "application-x-executable"]; opacity: 0.45 }
    Image { id: pic; anchors.fill: parent; source: ic.source; sourceSize: Qt.size(ic.size * 2, ic.size * 2); fillMode: Image.PreserveAspectFit; asynchronous: true; smooth: true; mipmap: true }
}
