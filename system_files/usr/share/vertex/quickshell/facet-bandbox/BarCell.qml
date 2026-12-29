import QtQuick

// One bar of the chord chart: its number (click to loop it), the chords typed
// in it, a ▶ to play from here, and a glow while the band is on it.
Rectangle {
    id: cell
    property int bar: 0
    property string chords: ""
    property bool current: false        // the band is playing this bar
    property bool looped: false         // inside the loop range
    property string part: ""            // A or B, in a song that has parts
    property bool partStart: false      // the part begins on this bar
    property string problem: ""         // a chord that couldn't be read
    signal edited(string text)
    signal numberClicked(bool shift)
    signal playFrom()
    signal menuWanted(real mx, real my)
    signal goNext()
    signal goPrev()
    signal goUp()
    signal goDown()

    function focusInput() { input.forceActiveFocus(); input.selectAll(); }

    radius: Theme.cornerR(12, 4)
    color: current ? Theme.acc(0.30) : (looped ? Theme.acc2(0.16) : (hover.hovered ? Theme.over(0.08) : Theme.field))
    border.width: current || input.activeFocus || problem !== "" ? 2 : 1
    border.color: problem !== "" ? Theme.bad : (current ? Theme.accent : (input.activeFocus ? Theme.acc(0.7) : (looped ? Theme.acc2(0.45) : Theme.edge)))
    Behavior on color { ColorAnimation { duration: 90 } }

    HoverHandler { id: hover }

    // the B part has a coloured edge
    Rectangle {
        visible: cell.part === "B"
        x: 3
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: parent.height - 20
        radius: 1.5
        color: Theme.accent
    }
    SlantBox {
        visible: cell.partStart
        x: num.x + num.width + 5
        y: 6
        width: 26
        height: 20
        color: cell.part === "B" ? Theme.accent : Theme.picked
        Text {
            anchors.centerIn: parent
            text: cell.part
            color: cell.part === "B" ? "white" : Theme.text
            font.family: Theme.font
            font.pixelSize: 13
            font.weight: Font.Bold
        }
    }

    // bar number: click to loop this bar, shift-click (or a second click) for a range
    Rectangle {
        id: num
        x: 6
        y: 6
        width: numText.implicitWidth + 12
        height: 20
        radius: Theme.cornerR(6, 2)
        color: numMouse.containsMouse ? Theme.over(0.14) : (cell.looped ? Theme.acc2(0.35) : "transparent")
        Text {
            id: numText
            anchors.centerIn: parent
            text: cell.bar + 1
            color: cell.current ? Theme.text : Theme.dim
            font.family: Theme.mono
            font.pixelSize: 12
        }
        MouseArea {
            id: numMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => cell.numberClicked((mouse.modifiers & Qt.ShiftModifier) !== 0)
        }
    }

    // play from this bar
    Rectangle {
        visible: hover.hovered
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 6
        width: 22
        height: 20
        radius: Theme.cornerR(6, 2)
        color: playMouse.containsMouse ? Theme.accent : Theme.over(0.10)
        Text {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 1
            text: "▶"
            color: "white"
            font.pixelSize: 11
        }
        MouseArea {
            id: playMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: cell.playFrom()
        }
    }

    TextInput {
        id: input
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.top: num.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 4
        verticalAlignment: TextInput.AlignVCenter
        text: cell.chords
        color: Theme.text
        selectionColor: Theme.accent
        font.family: Theme.font
        font.pixelSize: 20
        font.weight: Font.DemiBold
        clip: true
        maximumLength: 60
        onTextEdited: cell.edited(text)
        onActiveFocusChanged: if (!activeFocus && text !== cell.chords) cell.edited(text)
        Keys.onTabPressed: cell.goNext()
        Keys.onBacktabPressed: cell.goPrev()
        Keys.onReturnPressed: cell.goNext()
        Keys.onEnterPressed: cell.goNext()
        Keys.onUpPressed: cell.goUp()
        Keys.onDownPressed: cell.goDown()

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === "" && !input.activeFocus
            text: "·"
            color: Theme.faint
            font: input.font
        }
    }

    // right-click: parts, copy and paste, insert and delete
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: mouse => cell.menuWanted(mouse.x, mouse.y)
    }

    Text {
        visible: cell.problem !== "" && hover.hovered
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.margins: 6
        text: "Can't read " + cell.problem
        color: Theme.bad
        font.family: Theme.font
        font.pixelSize: 11
    }
}
