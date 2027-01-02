import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Alloy 3.4.0: clipboard history (Super+V, Alloy on Niri). The last 25 things
// you copied, newest first. Click one (or pick it with the arrows and press
// Enter) and it's pasted where you were typing. The × forgets one; Clear all
// forgets everything. Passwords from password managers are never kept.
PanelWindow {
    id: win

    property bool open: false
    Binding { target: Ui; property: "clipboardOpen"; value: win.open }
    property var items: []
    property int current: 0
    readonly property string helper: "/usr/libexec/facet/clipboard.py"

    visible: open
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
    WlrLayershell.namespace: "vertex-clipboard"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function show() {
        current = 0;
        loader.running = true;
        open = true;
    }
    function hide() { open = false; }
    function pick(i) {
        var it = items[i];
        if (!it) return;
        open = false;
        // back on the clipboard, then Ctrl+V into the window you were in
        Quickshell.execDetached(["sh", "-c", "\"$0\" copy \"$1\" && sleep 0.25 && wtype -M ctrl v -m ctrl", helper, it.id]);
    }

    Process {
        id: loader
        command: [win.helper, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.items = JSON.parse(text) || []; } catch (e) { win.items = []; }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: win.hide()
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: win.open
        Keys.onEscapePressed: win.hide()
        Keys.onUpPressed: win.current = Math.max(0, win.current - 1)
        Keys.onDownPressed: win.current = Math.min(win.items.length - 1, win.current + 1)
        Keys.onReturnPressed: win.pick(win.current)
        Keys.onEnterPressed: win.pick(win.current)
        Keys.onDeletePressed: {
            var it = win.items[win.current];
            if (it) { Quickshell.execDetached([win.helper, "delete", it.id]); win.items = win.items.filter(function (x) { return x.id !== it.id; }); }
        }
    }

    LiftCard {          // 5.0: rises out of the taskbar's line of light
        id: card
        standoff: 12
        strong: true
        revealed: win.open
        revealOrigin: Item.Bottom
        width: 520
        height: Math.min(660, head.height + 46 + (win.items.length > 0 ? list.contentHeight : 60))
        anchors.horizontalCenter: parent.horizontalCenter
        y: win.height - Math.max(Ui.oskHeight, Theme.barHeight + Theme.gap) - height - gap

        MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }

        RowLayout {
            id: head
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 20
            height: 26
            Text {
                Layout.fillWidth: true
                text: "Clipboard"
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 17
                font.weight: Font.DemiBold
            }
            Text {
                visible: win.items.length > 0
                text: "Clear all"
                color: clearMouse.containsMouse ? Theme.text : Theme.accentLight
                font.family: Theme.font
                font.pixelSize: 14
                MouseArea {
                    id: clearMouse
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { Quickshell.execDetached([win.helper, "clear"]); win.items = []; }
                }
            }
        }
        Text {
            visible: win.items.length === 0
            anchors.left: parent.left
            anchors.top: head.bottom
            anchors.leftMargin: 20
            anchors.topMargin: 12
            text: "Nothing copied yet. Things you copy show up here."
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 15
        }
        ListView {
            cacheBuffer: 0      // see Launcher.qml: rows made ahead, in the background, can take the desktop down
            id: list
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: head.bottom
            anchors.bottom: parent.bottom
            anchors.margins: 12
            anchors.topMargin: 12
            clip: true
            spacing: 6
            model: win.items
            currentIndex: win.current
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                width: list.width
                height: modelData.kind === "image" ? 96 : Math.max(48, txt.implicitHeight + 24)
                color: index === win.current ? Theme.lit(0.16) : (rowMouse.containsMouse ? Theme.hover : Theme.over(0.035))
                border.width: index === win.current ? 1 : 0
                border.color: Theme.lit(0.45)
                radius: Theme.cornerR(8)
                Image {
                    visible: row.modelData.kind === "image"
                    x: 12
                    y: 8
                    height: parent.height - 16
                    width: parent.width - 60
                    fillMode: Image.PreserveAspectFit
                    horizontalAlignment: Image.AlignLeft
                    source: row.modelData.kind === "image" ? "file://" + row.modelData.file : ""
                    sourceSize: Qt.size(480, 160)
                    asynchronous: true
                }
                Text {
                    id: txt
                    visible: row.modelData.kind !== "image"
                    x: 14
                    width: parent.width - 60
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.preview
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 15
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: win.current = row.index
                    onClicked: win.pick(row.index)
                }
                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.rightMargin: 14
                    visible: rowMouse.containsMouse || delMouse.containsMouse || Theme.touch
                    text: "✕"
                    color: delMouse.containsMouse ? Theme.text : Theme.dim
                    font.pixelSize: 15
                    MouseArea {
                        id: delMouse
                        anchors.fill: parent
                        anchors.margins: -8
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Quickshell.execDetached([win.helper, "delete", row.modelData.id]);
                            win.items = win.items.filter(function (x) { return x.id !== row.modelData.id; });
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "clipboard"
        function open(): void { win.show(); }
        function toggle(): void { if (win.open) win.hide(); else win.show(); }
        function close(): void { win.hide(); }
    }
}
