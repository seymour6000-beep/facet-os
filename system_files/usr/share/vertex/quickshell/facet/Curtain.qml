import QtQuick

// The scene between signing in and your desktop: the start-up screen's own (its two pictures are
// boot-back.png and boot-block.png, from tools/make_alloy_boot.py). It fades away to show the
// sign-in screen and back again after the right password (`cover` 0 to 1). The desktop starts with
// the same scene still up (greeter/curtain.qml), and once everything is ready behind it, it runs
// down the screen under its metal rail until all that's left is your taskbar (`lift` 0 to 1).
Item {
    id: curtain
    property real cover: 1
    property real lift: 0
    property string name: ""
    property bool greeting: true             // "Welcome", under the band
    property bool running: true              // the lights move
    readonly property real s: Math.max(0.4, Math.min(height / 1440, width / 1700))
    readonly property real bar: Theme.barHeight + Theme.gap                 // where it ends up
    readonly property real edge: lift * (height - bar)                      // its top edge
    readonly property real top0: height / 2 - 720 * s                       // the scene, in the middle
    visible: cover > 0 && lift < 1
    opacity: cover

    Item {
        id: sheet
        y: curtain.edge
        width: parent.width
        height: parent.height - y
        clip: true
        Item {
            y: -sheet.y * 0.35               // what's on it goes slower than its edge
            width: curtain.width
            height: curtain.height
            Rectangle { anchors.fill: parent; anchors.bottomMargin: -curtain.height; color: "#0a1013" }
            Image {
                source: "boot-back.png"
                width: implicitWidth * k + 1
                height: implicitHeight * k + 1
                readonly property real k: Math.max(curtain.height / Math.max(1, implicitHeight), curtain.width / Math.max(1, implicitWidth))
                anchors.centerIn: parent
                smooth: true
            }
            Item {
                anchors.fill: parent
                opacity: Math.max(0, 1 - curtain.lift * 2.2)
                Rectangle {                  // the band
                    y: curtain.top0 + 754 * curtain.s
                    width: parent.width
                    height: 126 * curtain.s
                    gradient: Gradient { GradientStop { position: 0; color: "#e01d262c" } GradientStop { position: 1; color: "#e00e1317" } }
                    Rectangle { width: parent.width; height: 6 * curtain.s; gradient: Gradient { GradientStop { position: 0; color: "#c3ced4" } GradientStop { position: 1; color: "#46535b" } } }
                }
                Image {
                    source: "boot-block.png"
                    width: 1220 * curtain.s
                    height: 590 * curtain.s
                    smooth: true
                    mipmap: true
                    x: (parent.width - width) / 2
                    y: curtain.top0 + 290 * curtain.s
                }
                Image {                      // where the start-up screen has it, at the same size
                    source: "mark.png"
                    width: 468 * curtain.s
                    height: 324 * curtain.s
                    smooth: true
                    mipmap: true
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: curtain.top0 + 518 * curtain.s - height / 2
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: curtain.top0 + 714 * curtain.s - height / 2
                    text: "Alloy"
                    color: "#f4f6f7"
                    font.family: Theme.font
                    font.weight: Font.DemiBold
                    font.pixelSize: 56 * curtain.s
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: curtain.top0 + 922 * curtain.s
                    width: parent.width * 0.8
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    visible: curtain.greeting
                    text: curtain.name !== "" ? "Welcome, " + curtain.name : "Welcome"
                    textFormat: Text.PlainText
                    color: "#f4f6f7"
                    font.family: Theme.font
                    font.weight: Font.DemiBold
                    font.pixelSize: 54 * curtain.s
                }
                // the start-up screen's lights, with one running out from the block both ways
                Item {
                    id: row
                    readonly property int count: Math.max(1, Math.min(27, Math.floor((curtain.width / 2 - 640 * curtain.s) / (40 * curtain.s))))
                    property real at: 4
                    NumberAnimation on at {
                        running: curtain.running && curtain.visible && !Theme.reduceMotion
                        loops: Animation.Infinite
                        from: -4; to: row.count + 4
                        duration: 1300
                        easing.type: Easing.InOutSine
                    }
                    Repeater {
                        model: row.count * 2
                        delegate: Item {
                            id: lamp
                            required property int index
                            readonly property int n: index >> 1
                            x: curtain.width / 2 + (index % 2 ? 606 + n * 40 : -646 - n * 40) * curtain.s
                            y: curtain.top0 + 813 * curtain.s
                            width: 40 * curtain.s
                            height: 14 * curtain.s
                            SlantBox { anchors.fill: parent; slant: 8 * curtain.s; round: 0; metal: false; color: Qt.rgba(1, 1, 1, 0.13) }
                            SlantBox { anchors.fill: parent; slant: 8 * curtain.s; round: 0; metal: false; color: "#a5e0ea"; color2: "#2f97aa"; opacity: Theme.reduceMotion ? 1 : Math.max(0, 1 - Math.abs(lamp.n - row.at) / 4) }
                        }
                    }
                }
            }
            // near the end it takes on the taskbar's own glass
            Rectangle {
                y: sheet.y * 1.35
                width: parent.width
                height: sheet.height
                opacity: Math.max(0, curtain.lift * 2 - 1)
                gradient: Gradient {
                    GradientStop { position: 0; color: Theme.deepTop }
                    GradientStop { position: 1; color: Theme.deepBottom }
                }
            }
        }
        Rectangle {
            visible: curtain.lift > 0
            width: parent.width
            height: 4
            gradient: Gradient { GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } }
        }
    }
}
