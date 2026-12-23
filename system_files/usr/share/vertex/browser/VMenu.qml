import QtQuick
import QtQuick.Shapes

// Vertex 2 menu (same as the taskbar's 2.0.3 right-click menus): a small heading,
// the row you're on lights up with a blue-to-violet bar, arrow keys and Enter
// work, and sub-menus open in place with a Back row.
// Item: { text, icon, shortcut, action(), sub: [items] | function returning items,
//         sep: true, on: false (greyed), zoom: true (the − 100% + row), checked }
FocusScope {
    id: m
    property var items: []
    property string heading: ""
    property var stack: []
    property int sel: -1
    property real zoomValue: 1
    signal zoomStep(int dir)
    signal closed()

    visible: false
    width: 300
    height: Math.min(panel.implicitHeight, parent ? parent.height - 16 : 600)
    z: 1000

    function open(list, head, px, py) {
        stack = [];
        items = list;
        heading = head || "";
        sel = -1;
        visible = true;
        place(px, py);
        forceActiveFocus();
        prism.revealed = false;
        prism.revealed = true;
    }
    function place(px, py) {
        var W = parent.width, H = parent.height;
        x = Math.max(8, Math.min(px, W - width - 8));
        Qt.callLater(function () { m.y = Math.max(8, Math.min(py, H - m.height - 8)); });
        y = Math.max(8, Math.min(py, H - 400));
    }
    function close() { if (visible) { visible = false; closed(); } }
    function rows() {
        var r = [];
        if (stack.length) r.push({ text: "Back", icon: "back", back: true });
        for (var i = 0; i < items.length; i++) r.push(items[i]);
        return r;
    }
    function activate(it) {
        if (!it || it.sep || it.on === false || it.zoom) return;
        if (it.back) {
            var top = stack[stack.length - 1];
            stack = stack.slice(0, -1);
            items = top.items;
            heading = top.heading;
            sel = -1;
            return;
        }
        if (it.sub) {
            stack = stack.concat([{ items: items, heading: heading }]);
            items = typeof it.sub === "function" ? it.sub() : it.sub;
            heading = it.text;
            sel = -1;
            return;
        }
        close();
        if (it.action) it.action();
    }
    function moveSel(d) {
        var r = rows();
        for (var n = 0; n < r.length; n++) {
            sel = (sel + d + r.length) % r.length;
            if (!r[sel].sep && r[sel].on !== false && !r[sel].zoom) return;
        }
    }

    Keys.onPressed: e => {
        if (e.key === Qt.Key_Escape) { close(); e.accepted = true; }
        else if (e.key === Qt.Key_Down) { moveSel(1); e.accepted = true; }
        else if (e.key === Qt.Key_Up) { moveSel(-1); e.accepted = true; }
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Right) { activate(rows()[sel]); e.accepted = true; }
        else if (e.key === Qt.Key_Left && stack.length) { activate({ back: true }); e.accepted = true; }
    }

    Prism {
        id: prism
        anchors.fill: parent
        strong: true
        cut: 14
        revealOrigin: Item.TopLeft
    }
    Flickable {
        anchors.fill: parent
        contentHeight: panel.implicitHeight
        clip: true
        interactive: contentHeight > height
        Column {
            id: panel
            width: m.width
            topPadding: 8
            bottomPadding: 8
            Text {
                visible: m.heading !== ""
                text: m.heading.toUpperCase()
                textFormat: Text.PlainText
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.letterSpacing: 1.2
                leftPadding: 18
                topPadding: 4
                bottomPadding: 6
                width: parent.width
                elide: Text.ElideRight
            }
            Repeater {
                model: m.visible ? m.rows() : []
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    width: m.width
                    height: modelData.sep ? 9 : 34
                    readonly property bool lit: m.sel === index
                    Rectangle {
                        visible: row.modelData.sep === true
                        anchors.centerIn: parent
                        width: parent.width - 24
                        height: 1
                        color: Theme.edge
                    }
                    CutRect {
                        visible: !row.modelData.sep && row.lit
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        cut: 7
                        fill: Theme.hover
                    }
                    Rectangle {
                        visible: !row.modelData.sep && row.lit
                        x: 6; width: 3; height: parent.height - 10
                        anchors.verticalCenter: parent.verticalCenter
                        gradient: Gradient {
                            GradientStop { position: 0; color: Theme.accent }
                            GradientStop { position: 1; color: Theme.accent2 }
                        }
                    }
                    VIcon {
                        visible: !row.modelData.sep && !!row.modelData.icon
                        name: row.modelData.icon || ""
                        size: 16
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        opacity: row.modelData.on === false ? 0.3 : 0.85
                    }
                    Image {
                        visible: !row.modelData.sep && !row.modelData.icon && !!row.modelData.favicon
                        source: row.modelData.favicon || ""
                        width: 16; height: 16; x: 18
                        sourceSize: Qt.size(32, 32)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        visible: !row.modelData.sep
                        text: row.modelData.text || ""
                        textFormat: Text.PlainText
                        x: 46
                        width: parent.width - x - (sc.visible ? sc.width + 20 : 18)
                        elide: Text.ElideRight
                        anchors.verticalCenter: parent.verticalCenter
                        color: row.modelData.on === false ? Theme.faint : Theme.text
                        font.family: Theme.font
                        font.pixelSize: 13
                    }
                    Text {
                        id: sc
                        visible: !row.modelData.sep && !row.modelData.zoom && (!!row.modelData.shortcut || !!row.modelData.sub || row.modelData.checked !== undefined)
                        text: row.modelData.sub ? "›" : row.modelData.checked !== undefined ? (row.modelData.checked ? "✓" : "") : (row.modelData.shortcut || "")
                        anchors.right: parent.right
                        anchors.rightMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        color: row.modelData.checked ? Theme.accent : Theme.faint
                        font.family: Theme.font
                        font.pixelSize: row.modelData.sub ? 16 : 11
                    }
                    Row {
                        visible: row.modelData.zoom === true
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        IconBtn { width: 30; height: 28; icon: "zoom-out"; iconSize: 15; onClicked: m.zoomStep(-1) }
                        Text {
                            width: 48; height: 28
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                            text: Math.round(m.zoomValue * 100) + "%"
                            color: Theme.text; font.family: Theme.font; font.pixelSize: 12
                        }
                        IconBtn { width: 30; height: 28; icon: "zoom-in"; iconSize: 15; onClicked: m.zoomStep(1) }
                        IconBtn { width: 30; height: 28; icon: "fullscreen"; iconSize: 15; tip: "Full screen (F11)"; onClicked: { m.close(); m.zoomStep(0); } }
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !row.modelData.sep && !row.modelData.zoom
                        hoverEnabled: true
                        cursorShape: row.modelData.on === false ? Qt.ArrowCursor : Qt.PointingHandCursor
                        onEntered: if (row.modelData.on !== false) m.sel = row.index
                        onClicked: m.activate(row.modelData)
                    }
                }
            }
        }
    }
}
