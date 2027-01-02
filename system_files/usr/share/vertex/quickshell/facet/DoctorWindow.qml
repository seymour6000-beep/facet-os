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

    readonly property int fullW: 2424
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
            width: 880; height: 940
            kind: "dark"
            Words { x: face.west(y + 20) + 60; y: 90; width: 760; text: win.first ? "Checking" : win.n === 0 ? "All good" : win.n === 1 ? "1 thing" : win.n + " things"; font.pixelSize: 120; color: win.n > 0 ? "#f2c078" : "#ffffff" }
            Words { x: face.west(y + 20) + 60; y: 226; width: 760; text: win.first ? "your PC" : win.n === 0 ? "here" : Doctor.easy.length === 0 ? "to look at" : "to fix"; font.pixelSize: 120 }
            Small {
                x: face.west(y + 20) + 60; y: 420; width: 820
                font.pixelSize: 38
                color: "#dfe7ea"
                text: win.first ? "" : Doctor.fixing.length > 0 ? "Fixing it now" : Doctor.busy ? "Looking again" : win.n === 0 ? Doctor.checks.length + " checks, nothing wrong" : (Doctor.checks.length - win.n) + " other checks are fine"
            }
            SlantKey { x: 60; y: 620; height: 104; visible: Doctor.easy.length > 0; main: true; enabled: Doctor.fixing.length === 0; icon: "check"; text: Doctor.easy.length === 1 ? "Fix it" : Doctor.easy.length === win.n && win.n === 2 ? "Fix them both" : "Fix " + Doctor.easy.length + " of them"; onClicked: Doctor.fixAll() }
            SlantKey { x: 60; y: 762; height: 82; dark: true; icon: "restart"; enabled: !Doctor.busy && Doctor.fixing.length === 0; text: "Check again"; onClicked: { Doctor.fixed = []; Doctor.look(); } }
        }

        GlassPlate {
            id: all
            x: 904; width: 1520; height: 940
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
                    SlantBox { id: back; x: row.into + 30; width: parent.width - 60; height: parent.height; round: 18; metal: false; color: row.bad ? Qt.rgba(0.95, 0.66, 0.32, 0.16) : Qt.rgba(1, 1, 1, 0.055); edge: row.bad ? Qt.rgba(0.95, 0.75, 0.47, 0.5) : "transparent" }
                    Words { x: back.x + 40; y: 20; width: 800; text: row.modelData.name }
                    Small { x: back.x + 40; y: 74; width: 900; text: row.doing ? "Fixing it" : Doctor.fixed.indexOf(row.modelData.id) >= 0 && !row.bad ? "Fixed. " + row.modelData.says : row.modelData.says; color: row.bad ? "#f6ddb9" : "#dfe7ea" }
                    SlantKey { visible: row.bad; enabled: !row.doing; main: true; x: back.x + back.width - 32 - width; anchors.verticalCenter: parent.verticalCenter; height: 76; text: row.modelData.fix; onClicked: Doctor.go(row.modelData) }
                    Icon { visible: !row.bad; x: back.x + back.width - 84; anchors.verticalCenter: parent.verticalCenter; facet: "check"; size: 40; tint: Theme.pal.light }
                }
            }
        }
    }
}
