import QtQuick

// Settings > Taskbar > Style: every taskbar as a small picture of itself. Click one to have it.
Flow {
    id: list
    signal picked(string value)
    spacing: 12
    readonly property int across: Math.max(1, Math.floor((width + spacing) / 212))
    Repeater {
        model: Theme.barStyles
        delegate: Item {
            id: tile
            required property var modelData
            readonly property bool on: Theme.barStyle === modelData.id
            readonly property bool floats: Theme.barFloats(modelData.id)
            width: Math.floor((list.width - (list.across - 1) * list.spacing) / list.across)
            height: 150
            SlantBox { anchors.fill: parent; round: 14; metal: false; color: tile.on ? Theme.here : hit.containsMouse ? Theme.over(0.11) : Theme.over(0.05); edge: tile.on ? Theme.accentLight : Theme.over(0.13) }
            Item {      // a screen
                id: small
                x: 10; y: 10
                width: parent.width - 20
                height: 78
                clip: true
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.soft(7)
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#041722" }
                        GradientStop { position: 0.62; color: "#2f7f99" }
                        GradientStop { position: 0.64; color: "#0a2a38" }
                        GradientStop { position: 1; color: "#03121a" }
                    }
                }
                readonly property var spots: tile.modelData.id === "floating" ? [{ x: 5, w: width - 10 }]
                    : tile.modelData.id === "dock" ? [{ x: 5, w: 20 }, { x: width / 2 - 42, w: 84 }, { x: width - 57, w: 52 }]
                    : [{ x: 5, w: 74 }, { x: width / 2 - 21, w: 42 }, { x: width - 47, w: 42 }]
                Loader {
                    y: parent.height - height
                    width: parent.width
                    height: 20
                    sourceComponent: tile.modelData.id === "line" ? bridge : plain
                    Component { id: plain; BarBack { mini: true; look: tile.modelData.id; plates: small.spots } }
                    Component { id: bridge; BarBridge { x0: width / 2 - 44; x1: width / 2 + 44; rise: 9; slope: 15; strength: 0.5 } }
                }
                // Start, the apps, the clock, the rest
                Rectangle { x: 11; y: parent.height - 14; width: 8; height: 8; radius: 4; color: Theme.glow }
                Row {
                    x: tile.modelData.id === "dock" ? (parent.width - width) / 2 : 27
                    y: parent.height - 13
                    spacing: 5
                    Repeater { model: tile.modelData.id === "dock" ? 6 : 4; Rectangle { required property int index; width: 6; height: 6; radius: 1.5; color: Theme.plateText; opacity: 0.85 } }
                }
                Rectangle { x: tile.modelData.id === "dock" ? parent.width - 35 : (parent.width - width) / 2; y: parent.height - (tile.modelData.id === "line" ? 17 : 13); width: 24; height: 6; radius: 1.5; color: Theme.plateText }
                Row { x: parent.width - (tile.modelData.id === "dock" ? 51 : 37); y: parent.height - 12; spacing: 4; Repeater { model: tile.modelData.id === "dock" ? 1 : 3; Rectangle { required property int index; width: 5; height: 5; radius: 1.5; color: Theme.plateDim } } }
            }
            Text { x: 14; y: 95; text: tile.modelData.label; color: Theme.text; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.DemiBold }
            Text { x: 14; y: 116; width: parent.width - 24; text: tile.modelData.blurb; color: Theme.dim; font.family: Theme.font; font.pixelSize: 13; elide: Text.ElideRight }
            Icon { anchors.right: parent.right; anchors.rightMargin: 14; y: 97; visible: tile.on; facet: "check"; size: 16; tint: Theme.accentLight }
            MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: list.picked(tile.modelData.id) }
        }
    }
}
