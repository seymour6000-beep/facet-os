import QtQuick
import QtQuick.Layouts

// 6.1: Settings > Sound > Equalizer: presets, ten bands and the curve they make.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    property bool naming: false
    property int held: -1                    // the band being dragged
    property real heldGain: 0
    onShownChanged: { naming = false; held = -1; Eq.open = shown; }
    Component.onDestruction: Eq.open = false
    readonly property var names: ["31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    function gain(i) { return i === held ? heldGain : Eq.st ? Eq.st.bands[i] : 0; }
    function put(i, g) { heldGain = Math.round(Math.max(-12, Math.min(12, g)) * 2) / 2; held = i; Eq.send({ band: i, gain: heldGain }); }

    Connections {
        target: Audio
        function onSinkChanged() { if (sec.shown) { sec.held = -1; again.restart(); } }      // another device, its own setting
    }
    Timer { id: again; interval: 600; onTriggered: Eq.send({}) }

    SectionHeading { text: "Equalizer" }
    SettingRow {
        title: "Equalizer"
        detail: !Eq.ready ? "No speakers or headphones found." : "Changes the tone of everything you hear. This is for " + Audio.deviceName + "; each device remembers its own."
        switchable: true
        checked: Eq.on
        onToggled: on => Eq.send({ on: on })
    }

    Flow {
        Layout.fillWidth: true
        visible: Eq.ready
        spacing: 8
        Repeater {
            model: Eq.choices.concat(Eq.st && Eq.st.use === "custom" ? [{ id: "custom", name: "Your own" }] : [])
            delegate: Rectangle {
                id: chip
                required property var modelData
                readonly property bool on: Eq.on && Eq.st.use === modelData.id
                width: chipText.implicitWidth + 26
                height: 36
                radius: Theme.cornerR(10, 2)
                color: on ? Theme.acc(0.24) : chipMouse.containsMouse ? Theme.hover : Theme.field
                border.width: 1
                border.color: on ? Theme.lit(0.5) : Theme.edge
                Text { id: chipText; anchors.centerIn: parent; text: chip.modelData.name; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 15; font.weight: chip.on ? Font.DemiBold : Font.Normal }
                MouseArea { id: chipMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { sec.held = -1; Eq.send({ use: chip.modelData.id }); } }
            }
        }
    }

    Rectangle {
        id: box
        Layout.fillWidth: true
        visible: Eq.ready
        implicitHeight: 268
        radius: Theme.halo ? 0 : Theme.cornerR(16, 4)
        color: Theme.halo ? "transparent" : Theme.field
        border.width: Theme.halo ? 0 : 1
        border.color: Theme.edge
        Rectangle { visible: Theme.halo; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.rule }
        opacity: Eq.on ? 1 : 0.55
        readonly property real head: 34
        readonly property real tall: 180
        readonly property real slot: (width - 32) / 10
        function yOf(db) { return head + tall * (12 - db) / 24; }

        Rectangle { x: 16; width: parent.width - 32; y: box.yOf(0); height: 1; color: Theme.over(0.14) }

        // the curve all ten make together; each band sits above its own slider
        Canvas {
            id: curve
            anchors.fill: parent
            readonly property var pts: Eq.st ? Eq.st.curve : []
            readonly property color ink: Theme.accent
            onPtsChanged: requestPaint()
            onInkChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                var c = getContext("2d");
                c.reset();
                if (pts.length < 2) return;
                c.beginPath();
                for (var i = 0; i < pts.length; i++) {
                    // 20 Hz to 20 kHz: 31 Hz is the middle of the first slot, 16 kHz of the last
                    var hz = 20 * Math.pow(1000, i / (pts.length - 1));
                    var x = 16 + box.slot * (0.5 + Math.log(hz / 31.25) / Math.log(2));
                    var y = box.yOf(Math.max(-12, Math.min(12, pts[i])));
                    x = Math.max(16, Math.min(width - 16, x));
                    if (i === 0) c.moveTo(x, y); else c.lineTo(x, y);
                }
                c.strokeStyle = Theme.acc(0.75);
                c.lineWidth = 2;
                c.stroke();
                c.lineTo(width - 16, box.yOf(0));
                c.lineTo(16, box.yOf(0));
                c.closePath();
                c.fillStyle = Theme.acc(0.14);
                c.fill();
            }
        }

        Repeater {
            model: 10
            delegate: Item {
                id: band
                required property int index
                readonly property real db: sec.gain(index)
                x: 16 + box.slot * index
                width: box.slot
                height: box.height
                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 10; text: (band.db > 0 ? "+" : "") + (band.db % 1 === 0 ? band.db : band.db.toFixed(1)); color: bandMouse.containsMouse || bandMouse.pressed ? Theme.text : Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: box.head; width: 4; height: box.tall; radius: 2; color: Theme.over(0.10) }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 18
                    height: 18
                    radius: 9
                    y: box.yOf(band.db) - 9
                    color: "white"
                    border.width: bandMouse.containsMouse || bandMouse.pressed ? 4 : 1
                    border.color: bandMouse.containsMouse || bandMouse.pressed ? Theme.accent : Qt.rgba(0, 0, 0, 0.2)
                }
                Text { anchors.horizontalCenter: parent.horizontalCenter; y: box.height - 34; text: sec.names[band.index]; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
                MouseArea {
                    id: bandMouse
                    x: 0
                    y: box.head - 12
                    width: parent.width
                    height: box.tall + 24
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: Qt.PointingHandCursor
                    function put(py) { sec.put(band.index, 12 - 24 * (py - 12) / box.tall); }
                    onPressed: mouse => put(mouse.y)
                    onPositionChanged: mouse => { if (pressed) put(mouse.y); }
                    onWheel: wheel => sec.put(band.index, sec.gain(band.index) + (wheel.angleDelta.y > 0 ? 0.5 : -0.5))
                    onDoubleClicked: sec.put(band.index, 0)
                }
            }
        }
        Text { x: 20; y: box.height - 16; text: "Deep bass"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12 }
        Text { anchors.right: parent.right; anchors.rightMargin: 20; y: box.height - 16; text: "High treble"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12 }
    }
    SectionNote {
        visible: Eq.on
        text: (Eq.st && Eq.st.cut < -0.05 ? "Turned down " + Math.abs(Eq.st.cut).toFixed(1) + " dB overall so the boost doesn't crackle. " : "") + "Double-click a band to set it back to 0. If your headset has its own equalizer, use one or the other."
    }
    RowLayout {
        visible: Eq.on && Eq.ready
        spacing: 10
        FField { id: nameField; visible: sec.naming; Layout.preferredWidth: 260; placeholder: "Name, like My headset"; onAccepted: save() ; function save() { if (text.trim() !== "") { Eq.send({ save: text }); text = ""; sec.naming = false; } } }
        FButton { visible: Eq.st !== null && (Eq.st.use === "custom" || sec.naming); primary: sec.naming; text: sec.naming ? "Save" : "Save as a preset"; onClicked: { if (sec.naming) nameField.save(); else sec.naming = true; } }
        FButton { visible: sec.naming; text: "Cancel"; onClicked: { nameField.text = ""; sec.naming = false; } }
        FButton { visible: !sec.naming && Eq.st !== null && Eq.st.use.indexOf("own-") === 0; text: "Remove this preset"; onClicked: Eq.send({ remove: Eq.st.use }) }
    }
    Text { Layout.fillWidth: true; visible: Eq.error !== ""; text: Eq.error; textFormat: Text.PlainText; color: Theme.bad; font.family: Theme.font; font.pixelSize: 15; wrapMode: Text.WordWrap }
}
