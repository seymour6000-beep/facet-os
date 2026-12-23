import QtQuick
// preview stand-in: a layer-shell panel drawn as an Item in the preview window
Item {
    id: pw
    property var screen: null
    property PanelAnchors panelAnchors: PanelAnchors {}
    property PanelMargins panelMargins: PanelMargins {}
    property color color: "transparent"
    property var mask
    readonly property Item contentItem: pw
    readonly property real sw: PreviewEnv.screenW
    readonly property real sh: PreviewEnv.screenH
    z: 10
    width: panelAnchors.left && panelAnchors.right ? sw - panelMargins.left - panelMargins.right : implicitWidth
    height: panelAnchors.top && panelAnchors.bottom ? sh - panelMargins.top - panelMargins.bottom : implicitHeight
    x: panelAnchors.left ? panelMargins.left : panelAnchors.right ? sw - width - panelMargins.right : (sw - width) / 2
    y: panelAnchors.top ? panelMargins.top : panelAnchors.bottom ? sh - height - panelMargins.bottom : (sh - height) / 2
    parent: PreviewEnv.root
    Rectangle { anchors.fill: parent; color: pw.color; z: -100 }
}
