import QtQuick
import QtQuick.Shapes

// 5.2: a game controller drawn in light, with what's pressed lit up (Settings > Controllers).
Item {
    id: pad
    property var down: []
    property var axes: ({})
    implicitWidth: 440
    implicitHeight: 250
    function on(b) { return down.indexOf(b) >= 0; }
    function ax(n) { return axes[n] || 0; }

    component Key: Rectangle {
        property bool lit: false
        property string label: ""
        width: 34; height: 34; radius: width / 2
        color: lit ? Theme.accent : Theme.over(0.05)
        border.width: 1.5
        border.color: lit ? Theme.accentLight : Theme.edge
        Text { anchors.centerIn: parent; text: parent.label; color: parent.lit ? "#ffffff" : Theme.dim; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold }
    }
    component Stick: Rectangle {
        property real px: 0
        property real py: 0
        property bool lit: false
        width: 74; height: 74; radius: 37
        color: Theme.over(0.04)
        border.width: 1.5
        border.color: lit ? Theme.accentLight : Theme.edge
        Rectangle {
            width: 40; height: 40; radius: 20
            x: 17 + parent.px * 17
            y: 17 + parent.py * 17
            color: parent.lit ? Theme.accent2 : Math.abs(parent.px) + Math.abs(parent.py) > 0.15 ? Theme.accent : Theme.over(0.14)
        }
    }
    component Trigger: Rectangle {
        property real v: 0
        property string label: ""
        width: 70; height: 18; radius: Theme.cornerR(7, 2)
        color: Theme.over(0.05)
        border.width: 1
        border.color: v > 0.05 ? Theme.accentLight : Theme.edge
        clip: true
        Rectangle { width: parent.width * Math.max(0, Math.min(1, parent.v)); height: parent.height; color: Theme.accent }
        Text { anchors.centerIn: parent; text: parent.label; color: Theme.text; font.family: Theme.font; font.pixelSize: 10; font.weight: Font.DemiBold }
    }

    // the body
    Shape {
        anchors.fill: parent
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 2
            strokeColor: Theme.lit(0.55)
            fillColor: Theme.over(0.03)
            startX: 110; startY: 52
            PathCubic { x: 330; y: 52; control1X: 170; control1Y: 42; control2X: 270; control2Y: 42 }
            PathCubic { x: 428; y: 214; control1X: 392; control1Y: 58; control2X: 426; control2Y: 150 }
            PathCubic { x: 320; y: 198; control1X: 428; control1Y: 262; control2X: 356; control2Y: 232 }
            PathCubic { x: 120; y: 198; control1X: 290; control1Y: 186; control2X: 150; control2Y: 186 }
            PathCubic { x: 12; y: 214; control1X: 84; control1Y: 232; control2X: 12; control2Y: 262 }
            PathCubic { x: 110; y: 52; control1X: 14; control1Y: 150; control2X: 48; control2Y: 58 }
        }
    }
    Trigger { x: 82; y: 0; label: "LT"; v: Math.max(pad.ax("lt"), pad.on("lt") ? 1 : 0) }
    Trigger { x: 288; y: 0; label: "RT"; v: Math.max(pad.ax("rt"), pad.on("rt") ? 1 : 0) }
    Trigger { x: 82; y: 22; label: "LB"; v: pad.on("lb") ? 1 : 0 }
    Trigger { x: 288; y: 22; label: "RB"; v: pad.on("rb") ? 1 : 0 }
    Stick { x: 62; y: 68; px: pad.ax("lx"); py: pad.ax("ly"); lit: pad.on("ls") }
    Stick { x: 248; y: 116; px: pad.ax("rx"); py: pad.ax("ry"); lit: pad.on("rs") }
    // the D-pad
    Repeater {
        model: [["up", 0, -1], ["down", 0, 1], ["left", -1, 0], ["right", 1, 0]]
        delegate: Rectangle {
            required property var modelData
            readonly property bool lit: pad.on(modelData[0]) || (modelData[1] !== 0 && pad.ax("dx") * modelData[1] > 0.5) || (modelData[2] !== 0 && pad.ax("dy") * modelData[2] > 0.5)
            x: 144 + modelData[1] * 23
            y: 131 + modelData[2] * 23
            width: 22; height: 22; radius: 5
            color: lit ? Theme.accent : Theme.over(0.07)
            border.width: 1
            border.color: lit ? Theme.accentLight : Theme.edge
        }
    }
    Key { x: 338; y: 122; label: "A"; lit: pad.on("a") }
    Key { x: 370; y: 92; label: "B"; lit: pad.on("b") }
    Key { x: 306; y: 92; label: "X"; lit: pad.on("x") }
    Key { x: 338; y: 62; label: "Y"; lit: pad.on("y") }
    Key { x: 178; y: 86; width: 22; height: 22; lit: pad.on("back") }
    Key { x: 240; y: 86; width: 22; height: 22; lit: pad.on("start") }
    Key { x: 207; y: 60; width: 28; height: 28; lit: pad.on("guide") }
}
