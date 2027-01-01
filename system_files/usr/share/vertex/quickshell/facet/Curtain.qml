import QtQuick

// The scene between signing in and your desktop: the start-up screen's own (its picture is
// boot-back.png, from tools/make_aphelion_boot.py). It fades away to show the sign-in screen and
// back again after the right password (`cover` 0 to 1). The desktop starts with the same scene
// still up (greeter/curtain.qml), and once everything is ready behind it, the sky clears and the
// line of light sinks from the horizon until it's the top of your taskbar (`lift` 0 to 1).
Item {
    id: curtain
    property real cover: 1
    property real lift: 0
    property string name: ""
    property bool greeting: true             // "Welcome", under the line
    property bool running: true              // the light moves
    readonly property real s: Math.max(0.4, Math.min(height / 1440, width / 1700))
    readonly property real bar: Theme.barHeight + Theme.gap                 // where it ends up
    readonly property real k: Math.max(height / 720, width / 1720)          // the picture covers the screen
    readonly property real line0: height / 2 + 0.055 * 720 * k              // its horizon
    readonly property real edge: line0 + lift * (height - bar - line0)
    visible: cover > 0 && lift < 1
    opacity: cover

    component Scene: Image {
        source: "boot-back.png"
        width: 1720 * curtain.k
        height: 720 * curtain.k
        x: (curtain.width - width) / 2
        smooth: true
    }

    // the sky, with the mark
    Item {
        width: parent.width
        height: curtain.edge
        clip: true
        opacity: Math.max(0, 1 - curtain.lift * 1.7)
        Rectangle { anchors.fill: parent; color: "#03080c" }
        Scene { y: (curtain.height - height) / 2 }
        Image {                              // where the start-up screen has it, at the same size
            source: "mark.png"
            width: 374.4 * curtain.s
            height: 280 * curtain.s
            smooth: true
            mipmap: true
            anchors.horizontalCenter: parent.horizontalCenter
            y: curtain.line0 - 400 * curtain.s - height / 2
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: curtain.line0 - 186 * curtain.s - height / 2
            text: "Aphelion"
            color: "#eaf8fb"
            font.family: Theme.font
            font.weight: Font.Medium
            font.pixelSize: 60 * curtain.s
        }
    }
    // the water, which turns into the taskbar's glass on the way down
    Item {
        id: sheet
        y: curtain.edge
        width: parent.width
        height: parent.height - y
        clip: true
        Scene { y: (curtain.height - height) / 2 - sheet.y }
        Rectangle {
            anchors.fill: parent
            opacity: curtain.lift
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.deepTop }
                GradientStop { position: 1; color: Theme.deepBottom }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 110 * curtain.s
            width: parent.width * 0.8
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            visible: curtain.greeting
            opacity: Math.max(0, 1 - curtain.lift * 3)
            text: curtain.name !== "" ? "Welcome, " + curtain.name : "Welcome"
            textFormat: Text.PlainText
            color: "#eaf8fb"
            font.family: Theme.font
            font.weight: Font.Medium
            font.pixelSize: 54 * curtain.s
        }
    }
    LightLine { y: curtain.edge; width: parent.width }
    // a light that runs out along the line both ways while you wait
    Item {
        id: run
        y: curtain.edge
        property real at: 0
        visible: curtain.running && !Theme.reduceMotion && curtain.lift === 0
        NumberAnimation on at { running: run.visible && curtain.visible; loops: Animation.Infinite; from: 0; to: 1; duration: 1900; easing.type: Easing.InOutSine }
        Repeater {
            model: 2
            Rectangle {
                required property int index
                width: 300 * curtain.s
                height: 5 * curtain.s
                y: -height / 2
                x: curtain.width / 2 - width / 2 + (index ? 1 : -1) * run.at * curtain.width / 2
                opacity: Math.min(1, run.at * 6, (1 - run.at) * 4)
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "#00e2fbff" }
                    GradientStop { position: 0.5; color: "#e2fbff" }
                    GradientStop { position: 1; color: "#00e2fbff" }
                }
            }
        }
    }
}
