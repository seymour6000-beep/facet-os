import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Right-click menu for the taskbar (1.4.0): a small Facet glass card that
// springs up from where you right-clicked. Ui.openMenu(items, x) fills it;
// items are { label, facet, checked, action } or { sep: true }.
PanelWindow {
    id: win

    visible: Ui.menuOpen
    screen: Ui.menuScreen   // open on the screen whose taskbar was right-clicked
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-taskbar-menu"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onVisibleChanged: if (visible) keys.forceActiveFocus()

    function activate(it) {
        Ui.menuOpen = false;
        if (it && it.action) it.action();
    }

    // Clicking anywhere else closes it (no darkening).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: Ui.menuOpen = false
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Ui.menuOpen = false
    }

    Glass {
        id: card
        strong: true
        revealed: win.visible
        revealOrigin: Item.Bottom
        radius: 16
        width: 260
        height: list.implicitHeight + 16
        x: Math.max(Theme.gap, Math.min(win.width - width - Theme.gap, Ui.menuX - width / 2))
        y: win.height - Theme.barHeight - Theme.gap - height - 10

        MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }

        ColumnLayout {
            id: list
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            spacing: 2

            Repeater {
                model: Ui.menuItems
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool sep: modelData.sep === true
                    Layout.fillWidth: true
                    implicitHeight: sep ? 11 : 38

                    Rectangle {
                        visible: row.sep
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        height: 1
                        color: Theme.edge
                    }
                    Rectangle {
                        visible: !row.sep
                        anchors.fill: parent
                        radius: 10
                        color: rm.pressed ? Theme.pressed : (rm.containsMouse ? Theme.hover : "transparent")
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                    }
                    RowLayout {
                        visible: !row.sep
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 12
                        Icon {
                            facet: row.modelData.facet || ""
                            size: 17
                            tint: Theme.text
                            opacity: row.modelData.facet ? 1 : 0
                        }
                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.label || ""
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 14
                            elide: Text.ElideRight
                        }
                        Text {
                            visible: row.modelData.checked === true
                            text: "✓"
                            color: Theme.accent
                            font.family: Theme.font
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                        }
                    }
                    MouseArea {
                        id: rm
                        visible: !row.sep
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.activate(Ui.menuItems[row.index])   // the original item, with its action
                    }
                }
            }
        }
    }
}
