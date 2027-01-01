import QtQuick

// Alloy's right-click menu: slanted plates side by side, each with its icon over its
// name, in rows. `menu` is TaskbarMenu.qml, which has the items and the keys. (A tray
// app's own menu, which has no icons and can be any length, stays a list.) Alloy's apps
// use it too: anything with rows, current, width and activate() will do as `menu`.
Item {
    id: strip
    required property var menu
    property string title: ""
    readonly property var items: menu.rows.filter(r => !r.sep)
    readonly property int plateH: 96
    readonly property int slant: Math.round(plateH * Theme.leanBy)
    readonly property int pitch: 154                          // from one plate to the next
    readonly property int across: {
        var fit = Math.max(2, Math.floor((menu.width - 80) / pitch) - 1), n = items.length;
        if (n <= Math.min(6, fit)) return n;
        return Math.min(fit, Math.ceil(n / Math.ceil(n / Math.min(7, fit))));
    }
    readonly property int lines: Math.ceil(items.length / Math.max(1, across))
    width: across * pitch + slant * lines + 4
    height: lines * (plateH + 4) + (heading.visible ? 40 : 0)

    SlantBox {
        id: heading
        visible: strip.title !== ""
        x: strip.slant * strip.lines
        width: titleText.width + 60
        height: 36
        flatLeft: false
        color: Theme.plateTop
        color2: Theme.plateBottom
        Text {
            id: titleText
            anchors.centerIn: parent
            width: Math.min(implicitWidth, 420)
            text: strip.title
            textFormat: Text.PlainText
            color: Theme.plateText
            font.family: Theme.font
            font.pixelSize: 17
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }
    Repeater {
        model: strip.items
        delegate: Item {
            id: plate
            required property var modelData
            required property int index
            readonly property int line: Math.floor(index / strip.across)
            readonly property int at: strip.menu.rows.indexOf(strip.items[index])
            readonly property bool off: modelData.enabled === false
            readonly property bool lit: !off && (hit.containsMouse || strip.menu.current === at)
            readonly property bool ticked: modelData.checked === true
            x: (index % strip.across) * strip.pitch + (strip.lines - 1 - line) * (strip.slant + 2)
            y: (heading.visible ? 40 : 0) + line * (strip.plateH + 4)
            width: strip.pitch + strip.slant - 4
            height: strip.plateH
            // they drop in one after the other
            opacity: 0
            transform: Translate { id: come; x: -y * 0.55 }
            Component.onCompleted: arrive.start()
            SequentialAnimation {
                id: arrive
                PauseAnimation { duration: Theme.reduceMotion ? 0 : plate.index * 16 }
                ParallelAnimation {
                    NumberAnimation { target: plate; property: "opacity"; to: 1; duration: Theme.motionFast }
                    NumberAnimation { target: come; property: "y"; from: Theme.reduceMotion ? 0 : -36; to: 0; duration: Theme.reduceMotion ? 0 : 220; easing.type: Easing.OutQuint }
                }
            }
            SlantBox { anchors.fill: parent; y: 3; color: Qt.rgba(0.08, 0.12, 0.15, 0.14); anchors.topMargin: 5; anchors.bottomMargin: -5; anchors.leftMargin: -3; anchors.rightMargin: 3 }
            SlantBox { anchors.fill: parent; color: plate.lit ? Theme.litTop : plate.ticked ? Theme.picked : Theme.sheetTop; edge: plate.lit ? "transparent" : Theme.lit(0.16); round: 15; metal: false; color2: plate.lit ? Theme.litBottom : plate.ticked ? Theme.picked : Theme.sheetBottom }
            Column {
                anchors.centerIn: parent
                spacing: 7
                opacity: plate.off ? 0.4 : 1
                Icon { anchors.horizontalCenter: parent.horizontalCenter; facet: plate.modelData.facet || "apps"; size: 28; tint: plate.lit ? Theme.litInk : "transparent" }
                Text {
                    width: strip.pitch - 34
                    horizontalAlignment: Text.AlignHCenter
                    text: (plate.modelData.label || "").replace("…", "")
                    textFormat: Text.PlainText
                    color: plate.lit ? Theme.litInk : Theme.text
                    font.family: Theme.font
                    font.pixelSize: 16
                    font.weight: Font.Medium
                    lineHeight: 0.92
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }
            Icon { visible: plate.ticked; x: strip.slant + 8; y: 8; facet: "check"; size: 14; tint: plate.lit ? Theme.litInk : Theme.accentLight }
            MouseArea {
                id: hit
                anchors.fill: parent
                anchors.leftMargin: strip.slant / 2
                anchors.rightMargin: strip.slant / 2
                hoverEnabled: true
                cursorShape: plate.off ? Qt.ArrowCursor : Qt.PointingHandCursor
                onEntered: strip.menu.current = -1
                onClicked: strip.menu.activate(strip.menu.rows[plate.at])
            }
        }
    }
}
