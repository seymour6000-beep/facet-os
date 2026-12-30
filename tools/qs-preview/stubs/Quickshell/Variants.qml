import QtQuick
Item {
    id: v
    anchors.fill: parent
    property var model: []
    property Component delegate
    Repeater { model: v.model; delegate: v.delegate }        // (hands over a required modelData, as Quickshell does)
}
