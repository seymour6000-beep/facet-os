import QtQuick
import "store.js" as Store

PageShell {
    id: bp
    eyebrow: "Bookmarks"
    heading: "Your saved places"
    sub: "Folders on the left. Drag-free: use ⋯ on a bookmark to move it."
    property int folder: 1
    property var folders: []
    property var rows: []
    function reload() {
        folders = Store.folders();
        rows = search.text ? Store.searchBookmarks(search.text) : Store.children(folder);
    }
    Component.onCompleted: reload()
    Connections { target: bp.win || null; function onBookmarksChanged() { bp.reload(); } }
    tools: [
        VButton { text: "New folder"; icon: "folder"; onClicked: { Store.addBookmark("", "New folder", bp.folder, true); bp.reload(); bp.win.reloadBookmarks(); } }
    ]

    Row {
        width: parent.width
        spacing: 24
        Column {
            width: 260
            spacing: 2
            Repeater {
                model: bp.folders
                delegate: Item {
                    required property var modelData
                    width: 260; height: 38
                    CutRect { anchors.fill: parent; cut: 9; fill: bp.folder === modelData.id && search.text === "" ? Theme.acc(0.16) : fm.containsMouse ? Theme.hover : "transparent" }
                    Rectangle {
                        visible: bp.folder === modelData.id && search.text === ""
                        width: 3; height: 24; anchors.verticalCenter: parent.verticalCenter
                        gradient: Gradient { GradientStop { position: 0; color: Theme.accent } GradientStop { position: 1; color: Theme.accent2 } }
                    }
                    VIcon { x: 14 + modelData.depth * 16; name: "folder"; size: 16; anchors.verticalCenter: parent.verticalCenter }
                    Text { x: 40 + modelData.depth * 16; width: parent.width - x - 10; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: modelData.title; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 15 }
                    MouseArea { id: fm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { search.text = ""; bp.folder = modelData.id; bp.reload(); } }
                }
            }
        }
        Column {
            width: parent.width - 284
            spacing: 8
            SearchField { id: search; width: Math.min(520, parent.width); placeholder: "Search bookmarks"; onEdited: bp.reload() }
            Text {
                visible: bp.rows.length === 0
                text: search.text ? "No bookmarks match that." : "This folder is empty."
                color: Theme.faint; font.family: Theme.font; font.pixelSize: 16; topPadding: 16
            }
            Repeater {
                model: bp.rows
                delegate: Item {
                    id: br
                    required property var modelData
                    width: parent.width; height: 46
                    CutRect { anchors.fill: parent; cut: 9; fill: bm.containsMouse ? Theme.hover : "transparent" }
                    Item {
                        x: 14; width: 18; height: 18; anchors.verticalCenter: parent.verticalCenter
                        VIcon { visible: br.modelData.folder === 1; name: "folder"; size: 18 }
                        Favicon { visible: br.modelData.folder !== 1; url: br.modelData.url; title: br.modelData.title; size: 18 }
                    }
                    Column {
                        x: 46; width: parent.width - x - 60; anchors.verticalCenter: parent.verticalCenter
                        Text { width: parent.width; elide: Text.ElideRight; text: br.modelData.title || Store.prettyUrl(br.modelData.url); textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 16 }
                        Text { visible: br.modelData.folder !== 1; width: parent.width; elide: Text.ElideRight; text: Store.prettyUrl(br.modelData.url); color: Theme.faint; font.family: Theme.font; font.pixelSize: 12 }
                    }
                    MouseArea {
                        id: bm
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: m => {
                            if (br.modelData.folder === 1) { bp.folder = br.modelData.id; search.text = ""; bp.reload(); }
                            else if (m.button === Qt.MiddleButton) bp.win.newTab(br.modelData.url, { focus: false });
                            else bp.tab.load(br.modelData.url);
                        }
                    }
                    IconBtn {
                        id: more
                        anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                        width: 32; height: 32; icon: "more"; iconSize: 16
                        onClicked: {
                            var d = br.modelData;
                            var p = more.mapToItem(bp.win.contentItem, -268, more.height + 4);
                            var moveTo = function () {
                                return Store.folders().filter(f => f.id !== d.parent && !Store.isInside(f.id, d.id)).map(f => ({ text: "    ".repeat(f.depth) + f.title, icon: "folder",
                                    action: function () { Store.moveBookmark(d.id, f.id); bp.reload(); bp.win.reloadBookmarks(); } }));
                            };
                            bp.win.menu.open([
                                { text: "Open in new tab", icon: "tab-new", on: d.folder !== 1, action: function () { bp.win.newTab(d.url, { focus: true }); } },
                                { text: "Edit…", icon: "write", action: function () { bp.win.editBookmark(d, more); } },
                                { text: "Move to", icon: "folder", sub: moveTo },
                                { text: "Copy link", icon: "copy", on: d.folder !== 1, action: function () { Host.copy(d.url); } },
                                { sep: true },
                                { text: "Delete", icon: "trash", action: function () { Store.removeBookmark(d.id); bp.reload(); bp.win.reloadBookmarks(); } }
                            ], d.title, p.x, p.y);
                        }
                    }
                }
            }
        }
    }
}
