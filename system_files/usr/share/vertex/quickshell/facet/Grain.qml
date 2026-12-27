import QtQuick

// The brushing on Alloy's metal (grain.frag): lay it over a plate, with the same slants
// and cut corner as the plate. Without a graphics card the metal is plain.
ShaderEffect {
    id: grain
    property real strength: Theme.grain
    property real sheen: Theme.sheen
    property real corner: 0
    property real slantLeft: 0
    property real slantRight: 0
    property vector4d folds: Qt.vector4d(0, 0, 0, 0)
    property color ink: Theme.grainInk
    readonly property vector2d size: Qt.vector2d(width, height)
    readonly property vector2d slants: Qt.vector2d(slantLeft, slantRight)
    visible: GraphicsInfo.api !== GraphicsInfo.Software && width > 1 && height > 1
    blending: true
    fragmentShader: Qt.resolvedUrl("grain.frag.qsb")
}
