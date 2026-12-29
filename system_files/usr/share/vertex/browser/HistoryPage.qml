import QtQuick
import "store.js" as Store

PageShell {
    id: hp
    eyebrow: "History"
    heading: "Where you've been"
    sub: win && win.isPrivate ? "Private windows don't add to your history." : "Everything you've visited, newest first. Chrome's history came along too."
    property var rows: []
    function reload() { rows = Store.historyList(search.text, 400); }
    Component.onCompleted: reload()
    tools: [
        VButton { text: "Clear browsing history"; icon: "trash"; danger: true; onClicked: confirm.visible = true }
    ]

    Column {
        width: parent.width
        spacing: 14
        SearchField { id: search; width: Math.min(520, parent.width); placeholder: "Search history"; onEdited: hp.reload() }
        Item {
            id: confirm
            visible: false
            width: parent.width; height: 64
            CutRect { anchors.fill: parent; cut: 12; fill: Qt.rgba(0.97, 0.44, 0.44, 0.10); stroke: Qt.rgba(0.97, 0.44, 0.44, 0.4) }
            Text { x: 20; anchors.verticalCenter: parent.verticalCenter; text: "Clear all browsing history? Bookmarks, passwords and sign-ins stay."; color: Theme.text; font.family: Theme.font; font.pixelSize: 16 }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                VButton { text: "Cancel"; onClicked: confirm.visible = false }
                VButton { text: "Clear history"; primary: true; onClicked: { Store.clearHistory(); confirm.visible = false; hp.reload(); } }
            }
        }
        Text {
            visible: hp.rows.length === 0
            text: search.text ? "Nothing in your history matches that." : "Nothing here yet."
            color: Theme.faint; font.family: Theme.font; font.pixelSize: 16
            topPadding: 20
        }
        Repeater {
            model: hp.rows
            delegate: Column {
                id: entry
                required property var modelData
                required property int index
                width: parent.width
                readonly property string day: new Date(modelData.last).toDateString()
                readonly property bool firstOfDay: index === 0 || new Date(hp.rows[index - 1].last).toDateString() !== day
                Text {
                    visible: entry.firstOfDay
                    topPadding: entry.index === 0 ? 4 : 18
                    bottomPadding: 6
                    text: {
                        var d = new Date(entry.modelData.last), now = new Date();
                        var y = new Date(); y.setDate(now.getDate() - 1);
                        if (d.toDateString() === now.toDateString()) return "Today";
                        if (d.toDateString() === y.toDateString()) return "Yesterday";
                        return d.toLocaleDateString(Qt.locale(), "dddd, MMMM d");
                    }
                    color: Theme.faint; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold
                }
                Item {
                    width: parent.width; height: 44
                    CutRect { anchors.fill: parent; cut: 9; fill: hm.containsMouse ? Theme.hover : "transparent" }
                    Text { x: 14; width: 70; anchors.verticalCenter: parent.verticalCenter; text: new Date(entry.modelData.last).toLocaleTimeString(Qt.locale(), Host.env("VERTEX_CLOCK24") === "1" ? "H:mm" : "h:mm AP"); color: Theme.faint; font.family: Theme.font; font.pixelSize: 14 }
                    Favicon { x: 92; anchors.verticalCenter: parent.verticalCenter; url: entry.modelData.url; title: entry.modelData.title; size: 16 }
                    Text {
                        x: 120
                        width: parent.width - x - 60
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.StyledText
                        elide: Text.ElideRight
                        font.family: Theme.font; font.pixelSize: 16; color: Theme.text
                        text: String(entry.modelData.title || Store.prettyUrl(entry.modelData.url)).replace(/&/g, "&amp;").replace(/</g, "&lt;") +
                              "<font color='" + Theme.faint + "'>   " + Store.hostOf(entry.modelData.url).replace(/^www\./, "") + "</font>"
                    }
                    MouseArea {
                        id: hm
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: m => { if (m.button === Qt.MiddleButton) hp.win.newTab(entry.modelData.url, { focus: false }); else hp.tab.load(entry.modelData.url); }
                    }
                    IconBtn {
                        visible: hm.containsMouse || hovered
                        anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                        width: 30; height: 30; icon: "close"; iconSize: 12; tip: "Remove from history"
                        onClicked: { Store.deleteHistory(entry.modelData.url); hp.reload(); }
                    }
                }
            }
        }
    }
}
