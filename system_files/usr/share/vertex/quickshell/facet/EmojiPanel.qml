import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// 4.2: the emoji picker (Super+. on Alloy on Niri). Type to search ("truck",
// "happy"), or look through the groups; click one, or press Enter, and it's put
// where you were typing. The ones you used last come first.
PanelWindow {
    id: win

    property bool open: false
    Binding { target: Ui; property: "emojiOpen"; value: win.open }
    property var groups: []               // [{name, icon, items: [[emoji, name, words], ...]}]
    property var recent: []
    property int group: 0                 // 0 = recent, then the groups
    property string query: ""
    property int current: 0
    readonly property string helper: "/usr/libexec/facet/emoji.py"
    readonly property int columns: 9

    readonly property var names: {
        var m = {};
        for (var g = 0; g < groups.length; g++)
            for (var i = 0; i < groups[g].items.length; i++) m[groups[g].items[i][0]] = groups[g].items[i];
        return m;
    }
    readonly property var shown: {
        var q = query.trim().toLowerCase().split(/\s+/).filter(w => w !== "");
        if (q.length === 0) {
            // the ones you used last, then the smileys to fill up
            if (group === 0) return recent.map(e => names[e]).filter(e => e).concat(groups.length > 0 ? groups[0].items.filter(i => recent.indexOf(i[0]) < 0) : []);
            return groups[group - 1] ? groups[group - 1].items : [];
        }
        var best = [];
        var rest = [];
        for (var g = 0; g < groups.length; g++) {
            var l = groups[g].items;
            for (var i = 0; i < l.length; i++) {
                var name = " " + l[i][1].toLowerCase().replace(/-/g, " ");
                var all = name + " " + l[i][2];
                // from the start of a word: "truck" isn't in "star-struck"
                if (!q.every(w => all.indexOf(" " + w) >= 0)) continue;
                // names that start with what you typed first
                if (name.indexOf(" " + q[0]) >= 0) best.push(l[i]); else rest.push(l[i]);
            }
        }
        return best.concat(rest).slice(0, 270);
    }
    onShownChanged: { current = 0; grid.positionViewAtBeginning(); }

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
    WlrLayershell.namespace: "vertex-emoji"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function show() {
        Ui.closeAll();
        field.text = "";
        if (groups.length === 0) dataFile.path = "/usr/share/vertex/emoji.json";
        if (!recentProc.running) recentProc.running = true;
        open = true;
        field.forceActiveFocus();
    }
    function hide() { open = false; }
    function pick(i) {
        var it = shown[i];
        if (!it) return;
        open = false;
        Quickshell.execDetached([helper, "type", it[0]]);
    }
    function move(by) {
        if (shown.length === 0) return;
        current = Math.max(0, Math.min(shown.length - 1, current + by));
        grid.positionViewAtIndex(current, GridView.Contain);
    }

    FileView {                            // read the first time you open the picker
        id: dataFile
        onLoaded: { try { win.groups = JSON.parse(text()) || []; } catch (e) { win.groups = []; } }
    }
    Process {
        id: recentProc
        command: [win.helper, "recent"]
        stdout: StdioCollector {
            onStreamFinished: {
                var l = [];
                try { l = JSON.parse(text) || []; } catch (e) { l = []; }
                win.recent = l;
                if (l.length === 0 && win.group === 0) win.group = 1;       // the first time there's nothing recent
                else if (l.length > 0) win.group = 0;
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: win.hide()
    }

    LiftCard {          // 5.0: rises out of the taskbar's line of light
        id: card
        standoff: 12
        strong: true
        revealed: win.open
        revealOrigin: Item.Bottom
        width: win.columns * 52 + 40
        height: Math.min(520, win.height - Math.max(Ui.oskHeight, Theme.barHeight + Theme.gap) - 40)
        anchors.horizontalCenter: parent.horizontalCenter
        y: win.height - Math.max(Ui.oskHeight, Theme.barHeight + Theme.gap) - height - gap

        MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }

        // search
        Rectangle {
            id: box
            x: 20
            y: 20
            width: parent.width - 40
            height: 40
            radius: Theme.cornerR(10)
            color: Theme.field
            border.width: 1
            border.color: Theme.acc(0.6)
            Icon { x: 13; anchors.verticalCenter: parent.verticalCenter; facet: "search"; size: 15; tint: Theme.dim }
            TextInput {
                id: field
                anchors.fill: parent
                anchors.leftMargin: 38
                anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.text
                selectionColor: Theme.accent
                font.family: Theme.font
                font.pixelSize: 16
                clip: true
                focus: true
                onTextChanged: win.query = text
                onAccepted: win.pick(win.current)
                Keys.onEscapePressed: { if (text !== "") text = ""; else win.hide(); }
                Keys.onUpPressed: win.move(-win.columns)
                Keys.onDownPressed: win.move(win.columns)
                Keys.onLeftPressed: win.move(-1)
                Keys.onRightPressed: win.move(1)
                Keys.onTabPressed: { field.text = ""; win.group = (win.group + 1) % (win.groups.length + 1); }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: field.text === ""
                    text: "Search emoji, like truck or happy"
                    color: Theme.faint
                    font: field.font
                }
            }
        }

        // groups
        Row {
            id: tabs
            anchors.top: box.bottom
            anchors.topMargin: 12
            x: 20
            readonly property real cell: (card.width - 40) / Math.max(1, win.groups.length + 1)
            Repeater {
                model: [{ name: "Recent", icon: "" }].concat(win.groups)
                delegate: Item {
                    id: tab
                    required property var modelData
                    required property int index
                    readonly property bool on: win.query.trim() === "" && win.group === index
                    width: tabs.cell
                    height: 38
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: Theme.cornerR(9)
                        color: tab.on ? Theme.acc(0.2) : (tabMouse.containsMouse ? Theme.hover : "transparent")
                    }
                    Rectangle {
                        visible: tab.on
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 20
                        height: 2
                        color: Theme.accentLight
                    }
                    Icon { visible: tab.index === 0; anchors.centerIn: parent; facet: "clock"; size: 17; tint: tab.on ? Theme.text : Theme.dim }
                    Text { visible: tab.index > 0; anchors.centerIn: parent; text: tab.modelData.icon; font.pixelSize: 19; opacity: tab.on ? 1 : 0.7 }
                    MouseArea {
                        id: tabMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { field.text = ""; win.group = tab.index; field.forceActiveFocus(); }
                    }
                }
            }
        }

        GridView {
            cacheBuffer: 0      // see Launcher.qml: rows made ahead, in the background, can take the desktop down
            id: grid
            anchors.top: tabs.bottom
            anchors.topMargin: 10
            anchors.bottom: foot.top
            anchors.bottomMargin: 8
            x: 20
            width: win.columns * 52
            clip: true
            cellWidth: 52
            cellHeight: 50
            boundsBehavior: Flickable.StopAtBounds
            model: win.shown
            delegate: Item {
                id: cell
                required property var modelData
                required property int index
                width: 52
                height: 50
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 2
                    radius: Theme.cornerR(9)
                    color: cell.index === win.current ? Theme.lit(0.18) : "transparent"
                    border.width: cell.index === win.current ? 1 : 0
                    border.color: Theme.lit(0.45)
                }
                Text {
                    anchors.centerIn: parent
                    text: cell.modelData[0]
                    font.pixelSize: 27
                    scale: cell.index === win.current ? 1.1 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: win.current = cell.index      // (not onEntered: scrolling with the keys moves cells under a still pointer)
                    onClicked: win.pick(cell.index)
                }
            }
        }
        Text {
            visible: win.shown.length === 0
            anchors.centerIn: grid
            text: win.query.trim() !== "" ? "No emoji found. Try another word." : ""
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 15
        }

        // what the lit one is
        Item {
            id: foot
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            x: 20
            width: parent.width - 40
            height: 26
            readonly property var it: win.shown[win.current] || null
            Rectangle { y: -6; width: parent.width; height: 1; color: Theme.edge }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 130
                text: foot.it ? foot.it[1].charAt(0).toUpperCase() + foot.it[1].substring(1) : ""
                textFormat: Text.PlainText
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 15
                elide: Text.ElideRight
            }
            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "Enter to put it in"
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 14
            }
        }
    }

    IpcHandler {
        target: "emoji"
        function open(): void { win.show(); }
        function toggle(): void { if (win.open) win.hide(); else win.show(); }
        function search(words: string): void { win.show(); field.text = words; }
        function close(): void { win.hide(); }
    }
}
