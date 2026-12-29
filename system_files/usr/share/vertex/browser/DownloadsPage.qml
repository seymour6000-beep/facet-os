import QtQuick
import "store.js" as Store

PageShell {
    id: dp
    eyebrow: "Downloads"
    heading: "Downloads"
    sub: "Saved to your Downloads folder."
    property var past: []
    function reload() {
        var live = win ? win.browser.downloads : [];
        var ids = {};
        for (var i = 0; i < live.length; i++) ids[live[i].id] = true;
        past = Store.downloads().filter(d => !ids[d.id]);
    }
    onWinChanged: reload()
    Connections { target: dp.win ? dp.win.browser : null; function onDownloadsChanged() { dp.reload(); } }
    tools: [
        VButton { text: "Open Downloads folder"; icon: "folder"; onClicked: Qt.openUrlExternally(Store.fileUrl(Host.downloadsDir)) },
        VButton { text: "Clear list"; onClicked: { Store.clearDownloads(); dp.win.browser.downloads = dp.win.browser.downloads.filter(d => d.state === "progress"); dp.reload(); } }
    ]
    Column {
        width: parent.width
        spacing: 4
        Repeater {
            model: dp.win ? dp.win.browser.downloads : []
            delegate: DownloadRow { required property var modelData; item: modelData; width: parent.width }
        }
        Repeater {
            model: dp.past
            delegate: DownloadRow { required property var modelData; item: modelData; width: parent.width }
        }
        Text {
            visible: dp.past.length === 0 && (!dp.win || dp.win.browser.downloads.length === 0)
            text: "Nothing downloaded yet."
            color: Theme.faint; font.family: Theme.font; font.pixelSize: 16; topPadding: 12
        }
    }
}
