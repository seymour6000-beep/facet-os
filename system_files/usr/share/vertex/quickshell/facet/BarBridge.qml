import QtQuick

// Alloy's taskbar, "Bridge" (2.4, Greg picked it from seven mock-ups): one strip of dark glass
// under a polished metal rail, with Start in your accent at the left end. The clock stands
// on it on a block of metal (BridgeBlock.qml), in the middle or at either end.
Item {
    id: glass
    property real startW: 128            // where Start's plate ends, at the top
    readonly property real slant: Math.round(height * Theme.leanBy)
    readonly property bool soft: GraphicsInfo.api === GraphicsInfo.Software
    property bool lit: false             // the pointer is on Start, or Start is open

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.glassDeep }
            GradientStop { position: 1; color: Theme.glassDeep2 }
        }
    }
    Grain { visible: Theme.glass && !glass.soft; anchors.fill: parent; strength: 0; sheen: Theme.gloss * 0.5 }
    SlantBox { x: 5; y: 3; width: glass.startW; height: glass.height - 3; slant: glass.slant; flatLeft: true; round: 0; metal: false; color: Qt.rgba(0.02, 0.05, 0.07, 0.25) }
    SlantBox {
        y: 3
        width: glass.startW
        height: glass.height - 3
        slant: glass.slant
        flatLeft: true
        round: 0
        color: glass.lit ? Qt.lighter(Theme.accentOnDark, 1.14) : Theme.accentOnDark
        color2: Qt.darker(Theme.accentOnDark, 1.3)
    }
    // the rail
    Rectangle { width: parent.width; height: 4; gradient: Gradient { GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } } }
}
