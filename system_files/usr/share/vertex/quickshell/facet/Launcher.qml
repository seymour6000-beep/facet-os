import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "lib/logic.js" as Logic

// App launcher: type to search installed apps; Enter opens the first match,
// or searches the web in Chrome when nothing matches. Esc closes.
PanelWindow {
    id: win

    visible: Ui.launcherOpen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-launcher"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property string query: ""
    property int selected: 0
    readonly property var results: Apps.search(query)
    // Roughly 130 px per app tile, 3 to 8 columns depending on the screen.
    readonly property int columns: Math.max(3, Math.min(8, Math.floor((card.width - 36) / 130)))

    onVisibleChanged: {
        if (visible) {
            query = "";
            input.text = "";
            selected = 0;
            input.forceActiveFocus();
        }
    }

    function launchIndex(i) {
        if (i >= 0 && i < results.length) {
            Apps.launch(results[i]);
            Ui.launcherOpen = false;
        } else if (query.trim() !== "") {
            webSearch();
        }
    }
    function webSearch() {
        Ui.run(["facet-chrome", Logic.webSearchUrl(query)]);
        Ui.launcherOpen = false;
    }
    function move(delta) {
        if (results.length === 0) return;
        selected = Math.max(0, Math.min(results.length - 1, selected + delta));
        grid.positionViewAtIndex(selected, GridView.Contain);
    }

    // Invisible catcher (no darkening, 1.1.0): clicking outside closes the launcher.
    MouseArea {
        id: backdrop
        anchors.fill: parent
        onClicked: Ui.launcherOpen = false
    }

    Glass {
        id: card
        strong: true
        revealed: win.visible
        width: Math.max(320, Math.min(parent.width - 48, Math.max(820, parent.width * 0.42), 1100))
        height: Math.max(300, Math.min(parent.height - Theme.barHeight - 80, 640))
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -Math.round(Theme.barHeight / 2)
        radius: 24

        // Swallow clicks so they don't reach the backdrop.
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 14

            // Facet OS version, small and quiet (1.1.1)
            Text {
                Layout.bottomMargin: -8
                Layout.leftMargin: 4
                visible: Ui.version !== ""
                text: "Vertex OS " + Ui.version
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 11
                font.letterSpacing: 0.4
            }

            // Search field
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 48
                radius: 14
                color: Theme.field
                border.width: 1
                border.color: input.activeFocus ? Qt.rgba(0.36, 0.55, 1, 0.6) : Theme.edge

                Icon {
                    id: searchIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    names: ["search-symbolic", "edit-find-symbolic", "edit-find"]
                    facet: "search"
                    size: 18
                    tint: Theme.dim
                }

                TextInput {
                    id: input
                    anchors.left: searchIcon.right
                    anchors.leftMargin: 10
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    selectionColor: Theme.accent
                    font.family: Theme.font
                    font.pixelSize: 17
                    clip: true
                    focus: true
                    onTextChanged: {
                        win.query = text;
                        win.selected = 0;
                    }
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) {
                            Ui.launcherOpen = false;
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            win.launchIndex(win.selected);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Down) {
                            win.move(win.columns);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Up) {
                            win.move(-win.columns);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Right && text === "") {
                            win.move(1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Left && text === "") {
                            win.move(-1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Tab) {
                            win.move(event.modifiers & Qt.ShiftModifier ? -1 : 1);
                            event.accepted = true;
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: input.text === ""
                        text: "Search apps, or type to search the web"
                        color: Theme.faint
                        font: input.font
                    }
                }
            }

            Text {
                text: win.query === "" ? "All apps" : (win.results.length + (win.results.length === 1 ? " result" : " results"))
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.letterSpacing: 0.6
            }

            GridView {
                id: grid
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: win.results
                cellWidth: Math.floor(width / win.columns)
                cellHeight: Math.max(92, Math.min(112, cellWidth * 0.8))
                boundsBehavior: Flickable.StopAtBounds
                currentIndex: win.selected

                delegate: Item {
                    id: cell
                    required property var modelData
                    required property int index
                    width: grid.cellWidth
                    height: grid.cellHeight

                    // Facet cascade (1.2.0): tiles light up along a diagonal, like
                    // light catching the facets of a crystal. Only when the menu
                    // opens, not while you type.
                    readonly property int diag: Math.floor(index / win.columns) + index % win.columns
                    function cascade() {
                        if (win.query !== "" || Theme.reduceMotion || diag > 14) { opacity = 1; scale = 1; return; }
                        appear.restart();
                    }
                    Component.onCompleted: cascade()
                    Connections {
                        target: win
                        function onVisibleChanged() { if (win.visible) cell.cascade(); }
                    }
                    SequentialAnimation {
                        id: appear
                        PropertyAction { target: cell; property: "opacity"; value: 0 }
                        PropertyAction { target: cell; property: "scale"; value: 0.9 }
                        PauseAnimation { duration: cell.diag * 22 }
                        ParallelAnimation {
                            NumberAnimation { target: cell; property: "opacity"; to: 1; duration: Theme.motionNormal; easing.type: Easing.OutCubic }
                            NumberAnimation { target: cell; property: "scale"; to: 1; duration: Theme.motionNormal; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 4
                        radius: 14
                        color: cell.index === win.selected ? Qt.rgba(0.36, 0.55, 1, 0.22)
                             : (cellMouse.containsMouse ? Theme.hover : "transparent")
                        border.width: cell.index === win.selected ? 1 : 0
                        border.color: Qt.rgba(0.36, 0.55, 1, 0.45)

                        Column {
                            anchors.centerIn: parent
                            spacing: 8
                            width: parent.width - 12
                            Icon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                name: cell.modelData.icon
                                names: ["application-x-executable"]
                                size: 44
                                letter: cell.modelData.name.charAt(0)

                                // "Needs Windows" badge (1.4.0)
                                Rectangle {
                                    visible: Apps.needsWindows(cell.modelData)
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: -4
                                    width: 20
                                    height: 20
                                    radius: 10
                                    color: Theme.panelStrong
                                    border.width: 1
                                    border.color: Theme.warn
                                    Icon { anchors.centerIn: parent; facet: "windows"; size: 13 }
                                }
                            }
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: cell.modelData.name
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 12
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        MouseArea {
                            id: cellMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            // 1.7.0: right-click pins the app to the taskbar (or unpins it)
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) Apps.togglePin(cell.modelData);
                                else win.launchIndex(cell.index);
                            }
                        }
                        // pinned mark + hint
                        Rectangle {
                            visible: Apps.isPinned(cell.modelData) || cellMouse.containsMouse
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 6
                            height: 20
                            width: pinHint.implicitWidth + 14
                            radius: 10
                            color: Apps.isPinned(cell.modelData) ? Qt.rgba(0.36, 0.55, 1, 0.30) : Qt.rgba(1, 1, 1, 0.06)
                            Text {
                                id: pinHint
                                anchors.centerIn: parent
                                text: Apps.isPinned(cell.modelData) ? "Pinned" : "Right-click to pin"
                                color: Apps.isPinned(cell.modelData) ? Theme.text : Theme.faint
                                font.family: Theme.font
                                font.pixelSize: 10
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: win.results.length === 0
                    text: "No apps match. Press Enter to search the web."
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 14
                }
            }

            // Web search row
            Rectangle {
                Layout.fillWidth: true
                visible: win.query.trim() !== ""
                implicitHeight: 42
                radius: 12
                color: webMouse.containsMouse ? Theme.hover : Theme.field
                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        names: ["com.google.Chrome", "google-chrome", "web-browser"]
                        size: 20
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Search the web for “" + win.query.trim() + "”"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 13
                    }
                }
                MouseArea {
                    id: webMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.webSearch()
                }
            }
        }
    }
}
