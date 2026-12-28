import QtQuick

// The dark metal sheet between signing in and your desktop. On the sign-in screen it's the
// sheet your name is on: with the right password it slides out over the whole screen
// (`cover` 0 to 1), showing the mark and the plates of the boot screen. The desktop starts
// with the same sheet still up (greeter/curtain.qml), and once everything is ready behind it,
// it slides off to the right along the same slant (`lift` 0 to 1).
Item {
    id: curtain
    property real cover: 1
    property real lift: 0
    property real from: 0                    // where its edge starts (the sign-in sheet's width)
    property string name: ""
    property bool greeting: true             // "Welcome", under the mark
    property bool running: true              // the plates move
    readonly property real s: Math.max(0.5, height / 1440)
    readonly property real lean: 400 * s
    readonly property real near: lift * (width + lean + 46 * s)                      // its left edge
    readonly property real far: from + (width + lean + 46 * s - from) * cover        // its right one
    visible: cover > 0 && lift < 1
    clip: true

    // the light edge, on whichever side is moving
    SlantBox {
        x: -curtain.lean + curtain.near - 46 * curtain.s
        width: curtain.far + curtain.lean - curtain.near + 92 * curtain.s
        height: curtain.height
        slant: curtain.lean
        color: Theme.bandTab
    }
    SlantBox {
        x: -curtain.lean + curtain.near
        width: curtain.far + curtain.lean - curtain.near
        height: curtain.height
        slant: curtain.lean
        color: Theme.plateTop
        color2: Theme.plateBottom
    }

    Item {
        width: parent.width
        height: parent.height
        x: curtain.lift * curtain.width * 0.25
        opacity: Math.max(0, Math.min(1, (curtain.cover - 0.55) / 0.45)) * Math.max(0, 1 - curtain.lift * 2.6)
        Image {                              // where the start-up screen has it, at the same size
            id: mark
            source: "mark.png"
            width: 468 * curtain.s
            height: 324 * curtain.s
            smooth: true
            mipmap: true
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.36 - height / 2
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: mark.y + mark.height + 34 * curtain.s
            width: parent.width * 0.8
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            visible: curtain.greeting
            text: curtain.name !== "" ? "Welcome, " + curtain.name : "Welcome"
            textFormat: Text.PlainText
            color: Theme.plateText
            font.family: Theme.font
            font.weight: Font.DemiBold
            font.pixelSize: 54 * curtain.s
        }
        // the boot screen's row of plates, with a light running along it
        Item {
            id: row
            readonly property int count: 22
            property real at: 4
            width: count * 32 * curtain.s
            height: 26 * curtain.s
            x: (parent.width - width) / 2 - 4 * curtain.s
            y: 1000 * curtain.s
            NumberAnimation on at {
                running: curtain.running && curtain.visible && !Theme.reduceMotion
                loops: Animation.Infinite
                from: -4; to: row.count + 4
                duration: 1500
                easing.type: Easing.InOutSine
            }
            Repeater {
                model: row.count
                delegate: Item {
                    id: plate
                    required property int index
                    x: index * 32 * curtain.s
                    width: 40 * curtain.s
                    height: row.height
                    SlantBox { anchors.fill: parent; metal: false; color: Qt.alpha(Theme.plateDim, 0.2) }
                    SlantBox { anchors.fill: parent; metal: false; color: "#dd8a58"; opacity: Theme.reduceMotion ? 1 : Math.max(0, 1 - Math.abs(plate.index - row.at) / 4) }
                }
            }
        }
    }
}
