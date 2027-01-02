import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Right-click menus for the taskbar (1.4.0), Alloy 2 style (2.0.3): a cut-corner
// Prism card that rises from where you right-clicked, with a small heading, rows
// that light up with a blue-to-violet bar, and arrow keys + Enter to pick.
// Ui.openMenu(items, x) fills it; items are { label, facet, checked, action },
// { sep: true }, and optionally a first { title } for the heading.
// Ui.openTrayMenu(handle, title, x) shows a tray app's own menu (Steam, Discord...)
// the same way; its sub-menus open in place with a "Back" row.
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
    BackgroundEffect.blurRegion: Theme.glass && visible ? card.glassArea : null
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-taskbar-menu"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // tray menus: the stack of sub-menus opened so far
    property var trayStack: []
    readonly property var trayHandle: trayStack.length > 0 ? trayStack[trayStack.length - 1] : Ui.menuTray
    readonly property bool tray: Ui.menuTray !== null
    property int current: -1      // row picked with the arrow keys

    QsMenuOpener {
        id: opener
        menu: win.tray ? win.trayHandle : null
    }

    // One list for both kinds: our own items, or the tray app's entries.
    readonly property var rows: {
        if (!tray) return Ui.menuItems;
        var out = [];
        if (trayStack.length > 0) out.push({ label: "Back", facet: "back", back: true });
        var v = opener.children ? opener.children.values : [];
        for (var i = 0; i < v.length; i++) {
            var e = v[i];
            if (e.isSeparator) { out.push({ sep: true }); continue; }
            out.push({ label: String(e.text).replace(/&(?!&)/g, ""), image: e.icon || "", enabled: e.enabled,
                       checked: e.checkState === Qt.Checked, sub: e.hasChildren, entry: e });
        }
        if (out.length === 0) out.push({ label: "No options", enabled: false });
        return out;
    }

    onVisibleChanged: {
        trayStack = [];
        current = -1;
        if (visible) keys.forceActiveFocus();
    }

    function activate(it) {
        if (!it || it.sep || it.enabled === false) return;
        if (it.back) { var s = trayStack.slice(); s.pop(); trayStack = s; current = -1; return; }
        if (it.sub && it.entry) { trayStack = trayStack.concat([it.entry]); current = -1; return; }
        Ui.menuOpen = false;
        if (it.entry) it.entry.triggered();
        else if (it.action) it.action();
    }
    function step(d) {
        var n = rows.length;
        for (var k = 1; k <= n; k++) {
            var i = ((current < 0 ? (d > 0 ? -1 : n) : current) + d * k + n * 4) % n;
            if (!rows[i].sep && rows[i].enabled !== false) { current = i; return; }
        }
    }

    // Alloy: our own menus are slanted plates (MenuStrip.qml)
    readonly property bool plates: !tray
    Binding { target: Ui; property: "menuTiles"; value: win.plates }
    function hop(d) {        // left and right a plate, up and down a row
        if (!plates) return false;
        var n = strip.items.length, at = strip.items.indexOf(rows[current]);
        at = at < 0 ? (d > 0 ? 0 : n - 1) : Math.max(0, Math.min(n - 1, at + d));
        current = rows.indexOf(strip.items[at]);
        return true;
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
        Keys.onUpPressed: win.hop(-strip.across) || win.step(-1)
        Keys.onDownPressed: win.hop(strip.across) || win.step(1)
        Keys.onRightPressed: win.hop(1)
        Keys.onReturnPressed: if (win.current >= 0) win.activate(win.rows[win.current])
        Keys.onEnterPressed: if (win.current >= 0) win.activate(win.rows[win.current])
        Keys.onLeftPressed: if (win.plates) win.hop(-1); else if (win.trayStack.length > 0) win.activate({ back: true })
    }

    MenuStrip {
        id: strip
        visible: win.plates
        menu: win
        title: Ui.menuTitle
        readonly property bool atPointer: Ui.menuY >= 0
        x: Math.max(12, Math.min(win.width - width - 12, atPointer ? Ui.menuX - 40 : Ui.menuX - width / 2))
        y: atPointer ? Math.max(12, Math.min(win.height - Theme.barHeight - Theme.gap - height - 12, Ui.menuY - 30)) : win.height - Theme.barHeight - Theme.gap - height - 8
    }

    LiftCard {          // 5.0: the taskbar's menus rise out of its line of light
        id: card
        visible: !win.plates
        standoff: 10
        liftable: !atPointer
        strong: true
        revealed: win.visible
        revealOrigin: atPointer ? Item.TopLeft : Item.Bottom
        radius: Theme.soft(16)
        width: 280
        height: list.implicitHeight + (lifted ? 34 : 16)
        // taskbar menus rise from the taskbar; the desktop menu (2.1.1) opens at the pointer
        readonly property bool atPointer: Ui.menuY >= 0
        x: Math.max(lifted ? 24 : Theme.gap, Math.min(win.width - width - (lifted ? 24 : Theme.gap), atPointer ? Ui.menuX + 2 : Ui.menuX - width / 2))
        y: atPointer ? Math.max(Theme.gap, Math.min(win.height - Theme.barHeight - Theme.gap - height - 6, Ui.menuY + 2))
                     : win.height - Theme.barHeight - Theme.gap - height - gap

        MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }

        ColumnLayout {
            id: list
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            anchors.topMargin: card.lifted ? 16 : 8
            spacing: 2

            // heading (app name, "Taskbar", ...)
            Text {
                visible: Ui.menuTitle !== ""
                Layout.fillWidth: true
                Layout.leftMargin: 14
                Layout.topMargin: 6
                Layout.bottomMargin: 4
                text: Ui.menuTitle
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 12
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Repeater {
                model: win.rows
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool sep: modelData.sep === true
                    readonly property bool off: modelData.enabled === false
                    readonly property bool lit: !off && (rm.containsMouse || win.current === index)
                    Layout.fillWidth: true
                    implicitHeight: sep ? 11 : 38

                    Rectangle {
                        visible: row.sep
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        height: 1
                        color: Theme.edge
                    }
                    Rectangle {
                        visible: !row.sep
                        anchors.fill: parent
                        radius: Theme.cornerR(10)
                        color: rm.pressed ? Theme.pressed : (row.lit ? Theme.hover : "transparent")
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                        // Alloy 2: a lit bar on the left of the row you're on
                        Rectangle {
                            visible: true
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 3
                            height: row.lit ? parent.height - 12 : 0
                            Behavior on height { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                            gradient: Gradient {
                                GradientStop { position: 0; color: Theme.accentLight }
                                GradientStop { position: 1; color: Theme.accentLight2 }
                            }
                        }
                    }
                    RowLayout {
                        visible: !row.sep
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 12
                        spacing: 12
                        opacity: row.off ? 0.4 : 1
                        Item {
                            implicitWidth: 17
                            implicitHeight: 17
                            Icon {
                                anchors.centerIn: parent
                                visible: !row.modelData.image
                                facet: row.modelData.facet || ""
                                size: 17
                                tint: Theme.text
                                opacity: row.modelData.facet ? 1 : 0
                            }
                            Image {
                                anchors.fill: parent
                                visible: !!row.modelData.image
                                source: row.modelData.image || ""
                                sourceSize: Qt.size(34, 34)
                                smooth: true
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: row.modelData.label || ""
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 16
                            elide: Text.ElideRight
                        }
                        Text {
                            visible: row.modelData.checked === true
                            text: "✓"
                            color: Theme.accent
                            font.family: Theme.font
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }
                        Icon {
                            visible: row.modelData.sub === true
                            facet: "next"
                            size: 14
                            tint: Theme.dim
                        }
                    }
                    MouseArea {
                        id: rm
                        visible: !row.sep
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: row.off ? Qt.ArrowCursor : Qt.PointingHandCursor
                        onEntered: win.current = -1
                        onClicked: win.activate(win.rows[row.index])   // the original item, with its action
                    }
                }
            }
        }
    }
}
