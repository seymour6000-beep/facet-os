import QtQuick
import Quickshell
import Quickshell.Wayland

// 3.3: the PC doctor: what it found on a big plate, and every check beside it.
PanelWindow {
    id: win
    visible: Doctor.open
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-doctor"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property int fullW: 2640
    readonly property int fullH: 940
    readonly property real fit: Math.min(1, (width - 60) / fullW, (height - Theme.barHeight - 60) / fullH)
    readonly property int n: Doctor.bad.length
    readonly property bool first: Doctor.checks.length === 0
    Component.onCompleted: keys.forceActiveFocus()
    onVisibleChanged: if (visible) keys.forceActiveFocus()

    component Words: Text { textFormat: Text.PlainText; color: "#ffffff"; font.family: Theme.font; font.pixelSize: 38; font.weight: Font.Bold; elide: Text.ElideRight }
    component Small: Words { font.pixelSize: 29; font.weight: Font.Medium; color: "#dfe7ea" }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0.03, 0.06, 0.08, 0.42) }
    MouseArea { anchors.fill: parent; onClicked: Doctor.open = false }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Doctor.open = false
        Keys.onUpPressed: list.flick(0, 1600)
        Keys.onDownPressed: list.flick(0, -1600)
        Keys.onReturnPressed: Doctor.fixAll()
        Keys.onEnterPressed: Doctor.fixAll()
    }

    Item {
        width: win.fullW
        height: win.fullH
        scale: win.fit
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round((parent.height - Theme.barHeight - height) / 2)
        MouseArea { anchors.fill: parent }

        GlassPlate {
            id: face
            width: 1240; height: 940
            kind: win.n > 0 ? "copper" : "dark"
            Words { x: face.west(y + 20) + 60; y: 90; width: 760; text: win.first ? "Checking" : win.n === 0 ? "All good" : win.n === 1 ? "1 thing" : win.n + " things"; font.pixelSize: 120 }
            Words { x: face.west(y + 20) + 60; y: 226; width: 760; text: win.first ? "your PC" : win.n === 0 ? "here" : Doctor.easy.length === 0 ? "to look at" : "to fix"; font.pixelSize: 120 }
            Small {
                x: face.west(y + 20) + 60; y: 420; width: 820
                font.pixelSize: 38
                color: win.n > 0 ? "#ffe9dc" : "#dfe7ea"
                text: win.first ? "" : Doctor.fixing.length > 0 ? "Fixing it now" : Doctor.busy ? "Looking again" : win.n === 0 ? Doctor.checks.length + " checks, nothing wrong" : (Doctor.checks.length - win.n) + " other checks are fine"
            }
            SlantKey { x: face.west(y + height) + 70; y: 620; height: 104; visible: Doctor.easy.length > 0; enabled: Doctor.fixing.length === 0; icon: "check"; text: Doctor.easy.length === 1 ? "Fix it" : Doctor.easy.length === win.n && win.n === 2 ? "Fix them both" : "Fix " + Doctor.easy.length + " of them"; onClicked: Doctor.fixAll() }
            SlantKey { x: face.west(y + height) + 70; y: 762; height: 82; dark: true; icon: "restart"; enabled: !Doctor.busy && Doctor.fixing.length === 0; text: "Check again"; onClicked: { Doctor.fixed = []; Doctor.look(); } }
        }

        GlassPlate {
            id: all
            x: 792; width: 1848; height: 940
            kind: "dark"
            ListView {
                cacheBuffer: 0      // see Launcher.qml: rows made ahead, in the background, can take the desktop down
                id: list
                y: 34
                width: parent.width
                height: parent.height - 68
                clip: true
                model: Doctor.sorted
                spacing: 12
                boundsBehavior: Flickable.StopAtBounds
                delegate: Item {
                    id: row
                    required property var modelData
                    readonly property bool bad: modelData.state !== "ok"
                    readonly property bool doing: Doctor.fixing.indexOf(modelData.id) >= 0
                    width: list.width
                    height: 134
                    readonly property real into: all.west(34 + y - list.contentY + height)
                    SlantBox { id: back; x: row.into + 30; width: 1290; height: parent.height; slant: Math.round(height * 0.55); round: 10; metal: false; color: row.bad ? "#a4552e" : Qt.rgba(1, 1, 1, 0.1) }
                    Words { x: back.x + 104; y: 20; width: 800; text: row.modelData.name }
                    Small { x: back.x + 78; y: 74; width: 900; text: row.doing ? "Fixing it" : Doctor.fixed.indexOf(row.modelData.id) >= 0 && !row.bad ? "Fixed. " + row.modelData.says : row.modelData.says; color: row.bad ? "#ffe9dc" : "#dfe7ea" }
                    SlantKey { visible: row.bad; enabled: !row.doing; x: back.x + back.width - 70 - width; anchors.verticalCenter: parent.verticalCenter; height: 76; text: row.modelData.fix; onClicked: Doctor.go(row.modelData) }
                    Icon { visible: !row.bad; x: back.x + back.width - 120; anchors.verticalCenter: parent.verticalCenter; facet: "check"; size: 40; tint: Theme.pal.light }
                }
            }
        }
    }
}
