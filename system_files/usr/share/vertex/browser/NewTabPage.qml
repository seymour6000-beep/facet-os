import QtQuick
import QtQuick.Shapes
import "store.js" as Store

// New tab: the Ridgeline background, a big search box and your most visited
// sites. Until Chrome has been brought over, a card offers to do that.
Item {
    id: nt
    property var tab
    property var win
    property var sites: []
    readonly property bool priv: !!win && win.isPrivate

    function reload() { sites = priv ? [] : Store.topSites(8); }
    Component.onCompleted: reload()
    onPrivChanged: reload()
    onVisibleChanged: if (visible) reload()
    Connections {
        target: nt.win ? nt.win.browser : null
        function onImportDone() { nt.reload(); }
    }

    Rectangle { anchors.fill: parent; color: Theme.ink }
    Image {
        anchors.fill: parent
        source: "file://" + Theme.wallpaper
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        opacity: nt.priv ? 0.25 : 0.9
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(0.03, 0.04, 0.09, 0.55) }
            GradientStop { position: 0.55; color: Qt.rgba(0.03, 0.04, 0.09, 0.25) }
            GradientStop { position: 1; color: Qt.rgba(0.03, 0.04, 0.09, 0.65) }
        }
    }

    Column {
        id: mid
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(40, parent.height * 0.17)
        width: Math.min(720, parent.width - 80)
        spacing: 26

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                source: Qt.resolvedUrl("logo.svg")
                width: 64; height: 64
                sourceSize: Qt.size(128, 128)
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: {
                    if (nt.priv) return "Private window";
                    var h = new Date().getHours();
                    var name = Host.env("VERTEX_USER_NAME");
                    return (h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening") + (name ? ", " + name : "");
                }
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 30
                font.weight: Font.Bold
            }
            Text {
                visible: nt.priv
                width: mid.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: "Pages you visit here aren't kept in your history, and their cookies and sign-ins are thrown away when you close this window. Downloads and bookmarks you make are kept. Websites, your internet provider and your work or school can still see what you do."
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 14
                lineHeight: 1.2
            }
        }

        // the big search box
        Item {
            width: parent.width
            height: 56
            Prism { anchors.fill: parent; strong: true; cut: 16; facets: true }
            Rectangle {
                visible: box.activeFocus
                anchors.bottom: parent.bottom
                x: 16; width: parent.width - 32; height: 2
                gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Theme.accent } GradientStop { position: 1; color: Theme.accent2 } }
            }
            VIcon { x: 22; name: "search"; size: 20; anchors.verticalCenter: parent.verticalCenter; opacity: 0.8 }
            TextInput {
                id: box
                x: 58
                width: parent.width - 80
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 17
                clip: true
                selectByMouse: true
                onAccepted: { var u = Store.resolve(text); if (u) nt.tab.load(u, true); }
                Text { visible: parent.text === ""; text: "Search " + Store.engine().name + " or type an address"; color: Theme.faint; font: parent.font }
            }
        }

        // most visited
        Grid {
            visible: nt.sites.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            columns: 4
            spacing: 14
            Repeater {
                model: nt.sites
                delegate: Item {
                    id: tile
                    required property var modelData
                    width: 160; height: 112
                    CutRect {
                        anchors.fill: parent
                        cut: 14
                        fill: tm.containsMouse ? Qt.rgba(0.10, 0.13, 0.25, 0.92) : Qt.rgba(0.06, 0.08, 0.16, 0.78)
                        stroke: Theme.edge
                        lit: tm.containsMouse
                        litAlpha: 0.8
                    }
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 22
                        width: 44; height: 44
                        CutRect { anchors.fill: parent; cut: 10; fill: Qt.rgba(1, 1, 1, 0.08) }
                        Favicon { anchors.centerIn: parent; url: tile.modelData.url; title: tile.modelData.title; size: 24 }
                    }
                    Text {
                        y: 78
                        width: parent.width - 20
                        x: 10
                        horizontalAlignment: Text.AlignHCenter
                        text: tile.modelData.title || Store.prettyUrl(tile.modelData.url)
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 12
                    }
                    MouseArea {
                        id: tm
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: m => { if (m.button === Qt.MiddleButton) nt.win.newTab(tile.modelData.url, { focus: false }); else nt.tab.load(tile.modelData.url); }
                    }
                }
            }
        }
    }

    // move in from Chrome
    Item {
        visible: !nt.priv && !nt.win.browser.imported
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: mid.bottom
        anchors.topMargin: 30
        width: Math.min(720, parent.width - 80)
        height: 96
        Prism { anchors.fill: parent; strong: true; cut: 18 }
        Image { x: 24; anchors.verticalCenter: parent.verticalCenter; source: Qt.resolvedUrl("logo.svg"); width: 36; height: 36; sourceSize: Qt.size(72, 72) }
        Column {
            x: 78
            width: parent.width - x - importBtn.width - 40
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Text { text: "Bring everything from Chrome"; color: Theme.text; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.DemiBold }
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: "Bookmarks, saved passwords, sign-ins, history, open tabs, search engine and extensions, in one go."
                color: Theme.dim; font.family: Theme.font; font.pixelSize: 12
            }
        }
        VButton {
            id: importBtn
            primary: true
            text: "Bring it over"
            icon: "import"
            anchors.right: parent.right
            anchors.rightMargin: 24
            anchors.verticalCenter: parent.verticalCenter
            onClicked: nt.win.openImport()
        }
    }
}
