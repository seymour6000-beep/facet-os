import QtQuick
Item {
    anchors.fill: parent
    property bool active: true
    property bool loading: false
    property var source
    property var item: null
    visible: active
}
