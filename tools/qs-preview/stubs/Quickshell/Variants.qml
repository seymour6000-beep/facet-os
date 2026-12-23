import QtQuick
Item {
    id: v
    anchors.fill: parent
    property var model: []
    property Component delegate
    Repeater {
        model: v.model
        delegate: Loader {
            required property var modelData
            anchors.fill: parent
            sourceComponent: v.delegate
            onLoaded: { if (item && item.hasOwnProperty("modelData")) item.modelData = modelData; }
        }
    }
}
