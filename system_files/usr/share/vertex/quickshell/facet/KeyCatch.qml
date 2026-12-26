import QtQuick
import QtQuick.Layouts

// 6.2: press a key (or a few together), and it says which. The numbers are Linux's own for
// each key, so it's the place on the keyboard that counts, not the letter.
Rectangle {
    id: kc
    property string prompt: "Press the key"
    property int most: 4
    property var codes: []
    property int down: 0
    signal caught(var codes)
    signal canceled()
    onVisibleChanged: if (visible) start()
    Component.onCompleted: if (visible) start()
    function start() { codes = []; down = 0; Qt.callLater(() => pad.forceActiveFocus()); }

    Layout.fillWidth: true
    implicitHeight: 64
    radius: Theme.cornerR(16, 4)
    color: Theme.acc(0.12)
    border.width: 1
    border.color: pad.activeFocus ? Theme.acc(0.7) : Theme.edge
    Item {
        id: pad
        anchors.fill: parent
        focus: true
        activeFocusOnTab: false
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: event => {
            event.accepted = true;
            if (event.isAutoRepeat) return;
            var k = event.nativeScanCode - 8;
            if (k < 1) return;
            kc.down++;
            if (kc.codes.indexOf(k) < 0 && kc.codes.length < kc.most) kc.codes = kc.codes.concat([k]);
        }
        Keys.onReleased: event => {
            event.accepted = true;
            if (event.isAutoRepeat) return;
            kc.down = Math.max(0, kc.down - 1);
            if (kc.down === 0 && kc.codes.length > 0) { var c = kc.codes; kc.codes = []; kc.caught(c); }
        }
        MouseArea { anchors.fill: parent; onClicked: pad.forceActiveFocus() }
    }
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 16
        Text { Layout.fillWidth: true; text: !pad.activeFocus ? "Click here, then press it" : kc.codes.length > 0 ? "Now let go" : kc.prompt; color: Theme.text; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold; elide: Text.ElideRight }
        FButton { text: "Cancel"; onClicked: kc.canceled() }
    }
}
