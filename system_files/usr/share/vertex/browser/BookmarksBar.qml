import QtQuick
import "store.js" as Store

// The bookmarks bar under the toolbar (Ctrl+Shift+B). Folders open as menus
// (sub-folders open in place); what doesn't fit goes under ».
Item {
    id: bb
    property var win
    property var items: []
    property var other: []
    height: 34

    function reload() {
        items = Store.children(1);
        other = Store.children(2);
    }
    Component.onCompleted: reload()

    function folderItems(id) {
        var kids = Store.children(id);
        var out = [];
        for (var i = 0; i < kids.length; i++) out.push(entry(kids[i]));
        if (!out.length) out.push({ text: "(empty)", on: false });
        else if (kids.some(k => !k.folder)) {
            out.push({ sep: true });
            out.push({ text: "Open all in new tabs", icon: "tab-new", action: function () {
                for (var j = 0; j < kids.length; j++) if (!kids[j].folder) bb.win.newTab(kids[j].url, { focus: false });
            } });
        }
        return out;
    }
    function entry(k) {
        if (k.folder) return { text: k.title, icon: "folder", sub: function () { return bb.folderItems(k.id); } };
        return { text: k.title || Store.prettyUrl(k.url), favicon: "image://favicon/" + k.url, action: function () { bb.win.openUrl(k.url); } };
    }

    Item {
        id: strip
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.right: rightSide.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        clip: true
        Row {
            id: row
            height: parent.height
            spacing: 2
            Repeater {
                id: rep
                model: bb.items
                delegate: IconBtn {
                    id: b
                    required property var modelData
                    required property int index
                    visible: x + width <= strip.width
                    width: Math.min(200, label.implicitWidth + 40)
                    height: 28
                    anchors.verticalCenter: parent.verticalCenter
                    tip: modelData.folder ? "" : (modelData.title ? modelData.title + "\n" : "") + Store.prettyUrl(modelData.url)
                    Item {
                        x: 9; width: 16; height: 16
                        anchors.verticalCenter: parent.verticalCenter
                        VIcon { visible: b.modelData.folder === 1; name: "folder"; size: 16 }
                        Favicon { visible: b.modelData.folder !== 1; url: b.modelData.url; title: b.modelData.title; size: 16 }
                    }
                    Text {
                        id: label
                        x: 31
                        width: parent.width - 38
                        anchors.verticalCenter: parent.verticalCenter
                        text: b.modelData.title || Store.prettyUrl(b.modelData.url)
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 12
                    }
                    onClicked: {
                        if (modelData.folder) {
                            var p = b.mapToItem(bb.win.contentItem, 0, b.height + 4);
                            bb.win.menu.open(bb.folderItems(modelData.id), modelData.title, p.x, p.y);
                        } else bb.win.openUrl(modelData.url);
                    }
                    onMiddleClicked: if (!modelData.folder) bb.win.newTab(modelData.url, { focus: false })
                    onRightClicked: {
                        var d = modelData;
                        var p = b.mapToItem(bb.win.contentItem, 0, b.height + 4);
                        bb.win.menu.open(d.folder ? [
                            { text: "Open all in new tabs", icon: "tab-new", action: function () { var k = Store.children(d.id); for (var i = 0; i < k.length; i++) if (!k[i].folder) bb.win.newTab(k[i].url, { focus: false }); } },
                            { sep: true },
                            { text: "Rename…", icon: "write", action: function () { bb.win.editBookmark(d, b); } },
                            { text: "Delete folder", icon: "trash", action: function () { Store.removeBookmark(d.id); bb.win.reloadBookmarks(); } }
                        ] : [
                            { text: "Open in new tab", icon: "tab-new", action: function () { bb.win.newTab(d.url, { focus: true }); } },
                            { text: "Open in new window", icon: "window-new", action: function () { bb.win.browser.openWindow([d.url], bb.win.isPrivate); } },
                            { text: "Open in private window", icon: "private", action: function () { bb.win.browser.openWindow([d.url], true); } },
                            { sep: true },
                            { text: "Edit…", icon: "write", action: function () { bb.win.editBookmark(d, b); } },
                            { text: "Copy link", icon: "copy", action: function () { Host.copy(d.url); } },
                            { text: "Delete", icon: "trash", action: function () { Store.removeBookmark(d.id); bb.win.reloadBookmarks(); } }
                        ], d.title || "Bookmark", p.x, p.y);
                    }
                }
            }
        }
    }
    Row {
        id: rightSide
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        IconBtn {
            id: more
            property var hidden: {
                var out = [];
                for (var i = 0; i < rep.count; i++) { var it = rep.itemAt(i); if (it && !it.visible) out.push(bb.items[i]); }
                return out;
            }
            visible: hidden.length > 0
            width: 30; height: 28
            tip: "More bookmarks"
            Text { anchors.centerIn: parent; text: "»"; color: Theme.dim; font.pixelSize: 16 }
            onClicked: {
                var p = more.mapToItem(bb.win.contentItem, 0, more.height + 4);
                bb.win.menu.open(more.hidden.map(k => bb.entry(k)), "More", p.x - 200, p.y);
            }
        }
        Rectangle { visible: more.visible; width: 1; height: 16; color: Theme.edge; anchors.verticalCenter: parent.verticalCenter }
        IconBtn {
            id: otherBtn
            visible: bb.other.length > 0
            width: ol.implicitWidth + 40; height: 28
            VIcon { x: 9; name: "folder"; size: 16; anchors.verticalCenter: parent.verticalCenter }
            Text { id: ol; x: 31; anchors.verticalCenter: parent.verticalCenter; text: "Other bookmarks"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 12 }
            onClicked: {
                var p = otherBtn.mapToItem(bb.win.contentItem, 0, otherBtn.height + 4);
                bb.win.menu.open(bb.folderItems(2), "Other bookmarks", p.x + otherBtn.width - 300, p.y);
            }
        }
    }
    Text {
        visible: bb.items.length === 0
        anchors.left: parent.left
        anchors.leftMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        text: "Your bookmarks show up here. Press ☆ in the address bar, or bring yours over from Chrome."
        color: Theme.faint
        font.family: Theme.font
        font.pixelSize: 12
    }
}
