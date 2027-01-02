import QtQuick
import QtQuick.Layouts

// 3.5: Settings > Account: your picture, and the ways to change it.
Rectangle {
    id: card
    property bool busy: false
    property bool cutting: false          // a picture is being fitted, below this
    property bool showOurs: false
    signal choose()
    signal ours(string id)
    signal remove()
    onCuttingChanged: if (cutting) showOurs = false

    implicitHeight: col.implicitHeight + 32
    radius: Theme.soft(10)
    color: Theme.card
    border.width: 1
    border.color: Theme.edge

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 16
        spacing: 14
        RowLayout {
            Layout.fillWidth: true
            spacing: 18
            Item {
                Layout.preferredWidth: 134
                Layout.preferredHeight: 132
                FacePic { id: now; anchors.fill: parent; source: Ui.face; edge: Theme.edge }
                SlantBox {
                    anchors.fill: parent
                    visible: !now.ok
                    slant: now.slant
                    round: now.round
                    loose: true
                    color: Theme.accentOnDark
                    color2: Qt.darker(Theme.accentOnDark, 1.3)
                    Text { anchors.centerIn: parent; text: Ui.accountName.charAt(0).toUpperCase(); color: "#ffffff"; font.family: Theme.font; font.weight: Font.DemiBold; font.pixelSize: 60 }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Text { Layout.fillWidth: true; text: "Your picture"; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                Text { Layout.fillWidth: true; text: "On the sign-in and lock screens, and in Start."; wrapMode: Text.WordWrap; color: Theme.dim; font.family: Theme.font; font.pixelSize: 15 }
                Flow {
                    Layout.fillWidth: true
                    Layout.topMargin: 8
                    spacing: 8
                    FButton { text: "Choose a photo"; primary: true; onClicked: if (!card.busy) card.choose() }
                    FButton { text: card.showOurs ? "Close these" : "One of ours"; onClicked: card.showOurs = !card.showOurs }
                    FButton { visible: Ui.face !== ""; text: "Use my initial"; onClicked: if (!card.busy) card.remove() }
                }
            }
        }
        Flow {
            Layout.fillWidth: true
            visible: card.showOurs
            spacing: 6
            Repeater {
                model: card.showOurs ? Theme.wallpapers.filter(w => w.id !== "alloy") : []
                Item {
                    id: one
                    required property var modelData
                    width: 92
                    height: 78
                    FacePic { anchors.fill: parent; source: Theme.wallpaperThumb(one.modelData.id); round: 8; edge: hit.containsMouse ? Theme.accent : "transparent"; opacity: hit.containsMouse ? 1 : 0.9 }
                    MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: card.ours(one.modelData.id) }
                }
            }
        }
    }
}
