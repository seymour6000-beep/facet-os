import QtQuick
import Quickshell
import Quickshell.Wayland

// 3.4: your truck, on a sheet that rises from the taskbar: the tank, its tires from above,
// and the rest in a list (CarSheet.qml). Before it's linked, the sheet says how. Car.qml knows it all.
PanelWindow {
    id: win
    visible: Car.open
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-car"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property int foot: Theme.barHeight2 + 8       // the clock stands higher than the rest of the taskbar
    readonly property int fullW: 2472
    readonly property int fullH: 830
    readonly property real fit: Math.min(1, (width - 40) / fullW, (height - foot - 40) / fullH)
    readonly property bool setup: Car.known && (!Car.linked || Car.signin)
    property real rise: 0
    NumberAnimation { id: come; target: win; property: "rise"; from: Theme.reduceMotion ? 0 : 150; to: 0; duration: Theme.reduceMotion ? 0 : 260; easing.type: Easing.OutQuint }
    Component.onCompleted: { keys.forceActiveFocus(); come.restart(); }
    onVisibleChanged: if (visible) { keys.forceActiveFocus(); come.restart(); }

    component Words: Text { textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 38; font.weight: Font.Bold; elide: Text.ElideRight }
    component Small: Words { font.pixelSize: 30; font.weight: Font.Medium; color: Theme.dim }
    component Box: Item {
        id: box
        property alias text: inp.text
        property string hint: ""
        property bool hidden: false
        property Item next: null
        signal go()
        width: 1010; height: 84
        function take() { inp.forceActiveFocus(); }
        SlantBox { anchors.fill: parent; round: 16; metal: false; color: Theme.over(0.07); edge: inp.activeFocus ? Theme.accentLight : Theme.over(0.22) }
        TextInput {
            id: inp
            anchors.fill: parent; anchors.leftMargin: 30; anchors.rightMargin: 30
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.text; selectionColor: Theme.accent; font.family: Theme.font; font.pixelSize: 30; clip: true; selectByMouse: true
            maximumLength: 300
            echoMode: box.hidden ? TextInput.Password : TextInput.Normal
            Keys.onEscapePressed: Car.open = false
            Keys.onTabPressed: if (box.next) box.next.take()
            onAccepted: if (box.next && box.next.text === "") box.next.take(); else box.go()
            Accessible.name: box.hint
            Text { visible: inp.text === ""; anchors.verticalCenter: parent.verticalCenter; text: box.hint; color: Theme.dim; font: inp.font }
        }
    }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0.03, 0.06, 0.08, 0.42) }
    MouseArea { anchors.fill: parent; onClicked: Car.open = false }
    Item { id: keys; anchors.fill: parent; focus: true; Keys.onEscapePressed: Car.open = false }

    Item {
        width: win.fullW
        height: win.fullH
        scale: win.fit
        transformOrigin: Item.Bottom
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - win.foot - height + win.rise
        MouseArea { anchors.fill: parent }
        GlassPlate { id: sheet; anchors.fill: parent; kind: "sheet" }

        Words { id: title; x: 66; y: 36; text: win.setup ? (Car.signin ? "Sign in to Ford again" : "Your truck, straight from Ford") : Car.it ? Car.it.name : "Your truck"; font.pixelSize: 66 }
        Small {
            x: 66; y: 118; width: 1900; font.pixelSize: 28
            text: win.setup ? "Fuel, range, locks and tires. Aphelion can only look: locking and starting stay in FordPass." : Car.it ? Car.says(Car.it) + Car.heard(Car.it) + (Car.error !== "" ? ". " + Car.error : "") : Car.error !== "" ? Car.error : "Asking Ford"
        }
        SlantKey {
            visible: Car.linked && !win.setup
            anchors.right: parent.right; anchors.rightMargin: 66; y: 46; height: 72
            text: sure.running ? "Yes, unlink my truck" : "Unlink"
            onClicked: { if (!sure.running) { sure.restart(); return; } sure.stop(); Car.unlink(); }
            Timer { id: sure; interval: 4000 }
        }
        Loader { active: !win.setup && Car.it !== null; y: 200; width: parent.width; height: 596; sourceComponent: CarSheet { car: Car.it; lean: sheet } }

        // ── linking it ──
        Item {
            visible: win.setup
            anchors.fill: parent
            GlassPlate {
                id: how
                x: 66; y: 200; width: 1240; height: 590
                shadow: false
                kind: "dark"
                Repeater {
                    model: [["1", "Make a free account", "At developer.ford.com"], ["2", "Create an app there", "For personal use, all vehicle types, all data"], ["3", "Give it this redirect address", Car.back], ["4", "Copy its Client ID and Secret", "New ones can take a few hours to work"]]
                    Item {
                        id: st
                        required property var modelData
                        required property int index
                        y: 28 + index * 106; height: 96
                        x: how.west(y + 12) + 24
                        Words { width: 70; text: st.modelData[0]; font.pixelSize: 62; color: Theme.pal.light }
                        Words { x: 84; y: 4; width: 1030; text: st.modelData[1]; color: "#ffffff"; font.pixelSize: 36 }
                        Small { x: 84; y: 50; width: 1030; text: st.modelData[2]; color: "#dfe7ea" }
                    }
                }
                Row {
                    x: how.west(540) + 24; y: 484
                    spacing: 14
                    SlantKey { height: 68; main: true; icon: "external"; text: "Open Ford's page"; onClicked: { Car.open = false; Ui.run(["xdg-open", "https://developer.ford.com/developer-na"]); } }
                    SlantKey { height: 68; dark: true; icon: copied.running ? "check" : "copy"; text: copied.running ? "Copied" : "Copy the address"; onClicked: { Quickshell.clipboardText = Car.back; copied.restart(); } Timer { id: copied; interval: 2500 } }
                }
            }
            Item {
                x: how.x + 1290; y: 200; width: 1050; height: 590
                Words { x: 4; y: 24; text: Car.linking ? Car.step : Car.same ? "Aphelion still has yours" : "Then type them here"; font.pixelSize: 46 }
                Box { id: idBox; x: 0; y: 108; hint: Car.same ? "Client ID, if it changed" : "Client ID"; text: Car.draftId; onTextChanged: Car.draftId = text; next: secretBox; onGo: if (ready.enabled) Car.link() }
                Box { id: secretBox; x: 0; y: 210; hint: Car.same ? "Secret, if it changed" : "Secret"; hidden: true; text: Car.draftSecret; onTextChanged: Car.draftSecret = text; next: idBox; onGo: if (ready.enabled) Car.link() }
                Row {
                    x: 0; y: 320
                    spacing: 14
                    SlantKey { id: ready; visible: !Car.linking; height: 76; main: true; icon: "lock"; text: "Sign in with Ford"; enabled: Car.same || Car.draftId.trim().length >= 8 && Car.draftSecret.trim().length >= 8; onClicked: Car.link() }
                    SlantKey { visible: Car.linking; height: 76; text: "Stop"; onClicked: Car.stopLinking() }
                }
                Small { x: 4; y: 424; width: 1030; wrapMode: Text.WordWrap; maximumLineCount: 3; text: Car.trouble !== "" ? Car.trouble : "Your Ford password is typed on Ford's own page. The key Ford gives stays on this PC, and Aphelion never keeps where your truck is."; color: Car.trouble !== "" ? Theme.bad : Theme.dim }
            }
        }
    }
}
