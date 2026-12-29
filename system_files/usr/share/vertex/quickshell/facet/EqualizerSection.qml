import QtQuick
import QtQuick.Layouts

// 6.1: Settings > Equalizer: presets, ten bands and the curve they make.
// 2.1: a page of its own: the sound moving behind the bands, simple bass, voices and treble,
// your headphones, balance, width and a mode for headphones.
ColumnLayout {
    id: sec
    spacing: 12
    property bool shown: false
    property bool naming: false
    property int held: -1                    // the band being dragged
    property real heldGain: 0
    readonly property bool narrow: width < 820
    onShownChanged: { naming = false; held = -1; Eq.found = null; Eq.findError = ""; Eq.open = shown; }
    Component.onDestruction: Eq.open = false
    readonly property var names: ["31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    function gain(i) { return i === held ? heldGain : Eq.st ? Eq.st.bands[i] : 0; }
    function put(i, g) { heldGain = Math.round(Math.max(-12, Math.min(12, g)) * 2) / 2; held = i; Eq.send({ band: i, gain: heldGain }); }
    function signed(v) { return (v > 0 ? "+" : "") + (v % 1 === 0 ? v : v.toFixed(1)); }

    Connections {
        target: Audio
        function onSinkChanged() { if (sec.shown) { sec.held = -1; again.restart(); } }      // another device, its own setting
    }
    Timer { id: again; interval: 600; onTriggered: { Eq.send({}); Eq.remeter(); } }

    SectionNote { visible: !Eq.ready; text: "No speakers or headphones found." }

    // ── the ten bands, on dark metal ──
    Rectangle {
        id: box
        Layout.fillWidth: true
        visible: Eq.ready
        implicitHeight: 432
        radius: 10
        clip: true
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.deepTop }
            GradientStop { position: 1; color: Theme.deepBottom }
        }
        readonly property color bright: Theme.pal.light          // your accent, bright, for on the dark
        readonly property real head: 122
        readonly property real tall: 256
        readonly property real side: 44
        readonly property real slot: (width - 2 * side) / 10
        function yOf(db) { return head + tall * (12 - db) / 24; }

        Grain { anchors.fill: parent; strength: Theme.grainOn(Theme.deepMid); sheen: Theme.sheenOn(Theme.deepMid) }

        // what's on, for which device
        Column {
            x: 22
            y: 16
            width: keys.x - 40
            spacing: 1
            Text { width: parent.width; elide: Text.ElideRight; text: Eq.on ? Eq.label : "Equalizer is off"; textFormat: Text.PlainText; color: Theme.plateText; font.family: Theme.font; font.pixelSize: 26; font.weight: Font.DemiBold }
            Text { width: parent.width; elide: Text.ElideRight; text: "For " + Audio.deviceName + (Eq.on && Eq.st.phones ? ", evened out for " + Eq.st.phones.name : sec.narrow ? "" : ". Each device remembers its own."); textFormat: Text.PlainText; color: Theme.plateDim; font.family: Theme.font; font.pixelSize: 15 }
        }
        Row {
            id: keys
            anchors.right: parent.right
            anchors.rightMargin: 20
            y: 20
            spacing: 14
            // the same music without it, just as loud
            Item {
                visible: Eq.on
                width: holdText.implicitWidth + 48
                height: 36
                SlantBox { anchors.fill: parent; color: hold.pressed ? Theme.accentOnDark : hold.containsMouse ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.12) }
                Text { id: holdText; anchors.centerIn: parent; text: hold.pressed ? "Without it" : "Hold to compare"; color: "white"; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold }
                MouseArea {
                    id: hold
                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: Qt.PointingHandCursor
                    onPressedChanged: Eq.send({ hold: pressed })
                }
            }
            FSwitch { anchors.verticalCenter: parent.verticalCenter; checked: Eq.on; onToggled: on => Eq.send({ on: on }) }
        }

        Repeater {
            model: [12, 6, 0, -6, -12]
            delegate: Item {
                required property int modelData
                y: box.yOf(modelData)
                Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: sec.signed(parent.modelData); color: Theme.plateDim; opacity: 0.8; font.family: Theme.font; font.pixelSize: 13 }
                Rectangle { x: box.side; width: box.width - 2 * box.side; height: 1; color: Qt.rgba(1, 1, 1, parent.modelData === 0 ? 0.22 : 0.07) }
            }
        }

        // the sound: small slanted lights, lit up to how loud each band is
        Repeater {
            model: 10
            delegate: Item {
                id: lights
                required property int index
                readonly property int lit: Math.round((Eq.levels[index] || 0) * 20)
                x: box.side + box.slot * index
                y: box.head
                width: box.slot
                height: box.tall
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.10, 0, box.tall * 0.05, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                Repeater {
                    model: 20
                    delegate: Rectangle {
                        required property int index
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(58, box.slot * 0.58)
                        height: box.tall / 20 - 4
                        y: box.tall - (index + 1) * box.tall / 20 + 2
                        radius: 2
                        antialiasing: true
                        color: index < lights.lit ? (index > 15 ? box.bright : Theme.accentOnDark) : "white"
                        opacity: index < lights.lit ? 0.55 + index * 0.022 : 0.045
                    }
                }
            }
        }

        // the curve all of it makes together: the preset and your headphones' correction
        Canvas {
            id: curve
            anchors.fill: parent
            opacity: Eq.on ? 1 : 0.35
            readonly property var pts: Eq.st ? Eq.st.curve : []
            readonly property color ink: box.bright
            onPtsChanged: requestPaint()
            onInkChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                var c = getContext("2d");
                c.reset();
                if (pts.length < 2) return;
                c.beginPath();
                var first = 0, last = 0;
                for (var i = 0; i < pts.length; i++) {
                    // 20 Hz to 20 kHz: 31 Hz is the middle of the first slot, 16 kHz of the last
                    var hz = 20 * Math.pow(1000, i / (pts.length - 1));
                    var x = box.side + box.slot * (0.5 + Math.log(hz / 31.25) / Math.log(2));
                    var y = box.yOf(Math.max(-12, Math.min(12, pts[i])));
                    if (x < box.side || x > width - box.side) continue;
                    if (first === 0) { first = x; c.moveTo(x, y); } else c.lineTo(x, y);
                    last = x;
                }
                c.strokeStyle = ink;
                c.lineWidth = 2.5;
                c.lineJoin = "round";
                c.stroke();
                c.lineTo(last, box.yOf(0));
                c.lineTo(first, box.yOf(0));
                c.closePath();
                c.fillStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.10);
                c.fill();
            }
        }

        Repeater {
            model: 10
            delegate: Item {
                id: band
                required property int index
                readonly property real db: sec.gain(index)
                readonly property bool hot: bandMouse.containsMouse || bandMouse.pressed
                x: box.side + box.slot * index
                width: box.slot
                height: box.height
                opacity: Eq.on ? 1 : 0.6
                Text { anchors.horizontalCenter: parent.horizontalCenter; y: box.head - 34; text: sec.signed(band.db); color: band.hot ? "white" : Theme.plateDim; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
                SlantBox {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(66, box.slot * 0.72)
                    height: 20
                    slant: 8
                    y: box.yOf(band.db) - 10
                    color: band.hot ? "#ffffff" : "#e9eef0"
                    color2: band.hot ? "#dfe6e9" : "#b4bfc5"
                    Rectangle { anchors.centerIn: parent; width: parent.width - 28; height: 2; color: band.hot ? Theme.accentOnDark : Qt.rgba(0, 0, 0, 0.35) }
                }
                Text { anchors.horizontalCenter: parent.horizontalCenter; y: box.height - 38; text: sec.names[band.index]; color: Theme.plateDim; font.family: Theme.font; font.pixelSize: 15 }
                MouseArea {
                    id: bandMouse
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
    }

    // ── presets ──
    Flow {
        Layout.fillWidth: true
        visible: Eq.ready
        spacing: 4
        Repeater {
            model: Eq.choices.concat(Eq.st && Eq.st.use === "custom" ? [{ id: "custom", name: "Your own" }] : [])
            delegate: Item {
                id: chip
                required property var modelData
                readonly property bool on: Eq.on && Eq.st.use === modelData.id
                width: chipText.implicitWidth + 44
                height: 38
                SlantBox { anchors.fill: parent; slant: 14; color: chip.on ? Theme.accent : chipMouse.containsMouse ? Theme.plateHover : Theme.plateLight; color2: chip.on ? Qt.darker(Theme.accent, 1.2) : Theme.plateLight2 }
                Text { id: chipText; anchors.centerIn: parent; text: chip.modelData.name; textFormat: Text.PlainText; color: chip.on ? "white" : Theme.text; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold }
                MouseArea { id: chipMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { sec.held = -1; Eq.send({ use: chip.modelData.id }); } }
            }
        }
    }
    RowLayout {
        visible: Eq.on && Eq.ready && (sec.naming || Eq.st.use === "custom" || Eq.st.use.indexOf("own-") === 0)
        spacing: 10
        FField { id: nameField; visible: sec.naming; Layout.preferredWidth: 260; placeholder: "Name, like My headset"; onAccepted: save() ; function save() { if (text.trim() !== "") { Eq.send({ save: text }); text = ""; sec.naming = false; } } }
        FButton { visible: Eq.st !== null && (Eq.st.use === "custom" || sec.naming); primary: sec.naming; text: sec.naming ? "Save" : "Save as a preset"; onClicked: { if (sec.naming) nameField.save(); else sec.naming = true; } }
        FButton { visible: sec.naming; text: "Cancel"; onClicked: { nameField.text = ""; sec.naming = false; } }
        FButton { visible: !sec.naming && Eq.st !== null && Eq.st.use.indexOf("own-") === 0; text: "Remove this preset"; onClicked: Eq.send({ remove: Eq.st.use }) }
    }
    Text { Layout.fillWidth: true; visible: Eq.error !== ""; text: Eq.error; textFormat: Text.PlainText; color: Theme.bad; font.family: Theme.font; font.pixelSize: 15; wrapMode: Text.WordWrap }

    component Card: Rectangle {
        default property alias content: inside.data
        Layout.fillWidth: true
        visible: Eq.ready
        implicitHeight: inside.implicitHeight + 36
        radius: Theme.halo ? 10 : Theme.cornerR(16, 4)
        color: Theme.halo ? Theme.card : Theme.field
        border.width: 1
        border.color: Theme.edge
        ColumnLayout { id: inside; x: 20; y: 18; width: parent.width - 40; spacing: 12 }
    }
    component Words: Text { Layout.fillWidth: true; color: Theme.dim; font.family: Theme.font; font.pixelSize: 15; wrapMode: Text.WordWrap; textFormat: Text.PlainText }

    // ── the simple way ──
    SectionHeading { visible: Eq.ready; text: "Tone" }
    Card {
        GridLayout {
            Layout.fillWidth: true
            columns: sec.narrow ? 1 : 3
            columnSpacing: 32
            rowSpacing: 14
            Repeater {
                model: [["bass", "Bass"], ["voices", "Voices"], ["treble", "Treble"]]
                delegate: EqSlide {
                    id: tone
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    title: modelData[1]
                    value: Eq.st ? Eq.st.tone[modelData[0]] / 12 : 0
                    reading: sec.signed(Math.round(live * 24) / 2)
                    onMoved: v => { sec.held = -1; Eq.send({ tone: modelData[0], gain: Math.round(v * 24) / 2 }); }
                }
            }
        }
    }

    // ── your headphones ──
    SectionHeading { visible: Eq.ready; text: "Your headphones" }
    Card {
        id: phonesCard
        readonly property var mine: Eq.st ? Eq.st.phones : null
        RowLayout {
            Layout.fillWidth: true
            visible: phonesCard.mine !== null
            spacing: 14
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Text { Layout.fillWidth: true; text: phonesCard.mine ? phonesCard.mine.name : ""; textFormat: Text.PlainText; elide: Text.ElideRight; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                Words { text: phonesCard.mine ? "Evened out from " + phonesCard.mine.by + "'s measurements. Your preset comes on top." : "" }
            }
            FButton { text: "Remove"; onClicked: Eq.send({ phones: false }) }
        }
        Words { visible: phonesCard.mine === null; text: "Pick your model and Alloy evens out its sound. It knows about 6,000 headphones and headsets." }
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            FField { id: finder; Layout.fillWidth: true; icon: "search"; closesPanels: false; clearOnEsc: true; placeholder: phonesCard.mine ? "Find another pair" : "Like Corsair HS80"; onAccepted: Eq.find(text); onTextChanged: if (text === "") Eq.found = null }
            FButton { text: Eq.finding ? "Looking…" : "Find"; primary: finder.text.trim() !== ""; enabled2: !Eq.finding && finder.text.trim() !== ""; onClicked: Eq.find(finder.text) }
        }
        PickList {
            Layout.fillWidth: true
            visible: Eq.found !== null && Eq.found.length > 0
            model: (Eq.found || []).slice(0, 8).map(p => ({ id: p.id, name: p.name, detail: "measured by " + p.by }))
            onPicked: id => { Eq.usePhones(id); finder.text = ""; }
        }
        Words { visible: Eq.found !== null && Eq.found.length > 8; text: "And " + ((Eq.found || []).length === 40 ? "more" : (Eq.found || []).length - 8 + " more") + ". Type more of the name." }
        Words { visible: Eq.found !== null && Eq.found.length === 0; text: "None found. Try only the model, like HS80." }
        Words { visible: Eq.findError !== ""; text: Eq.findError; color: Theme.bad }
    }

    // ── left, right and around ──
    SectionHeading { visible: Eq.ready; text: "Space" }
    Card {
        GridLayout {
            Layout.fillWidth: true
            columns: sec.narrow ? 1 : 2
            columnSpacing: 40
            rowSpacing: 14
            EqSlide {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                title: "Balance"
                low: "Left"
                high: "Right"
                value: Eq.st ? Eq.st.balance / 100 : 0
                reading: { var p = Math.round(live * 100); return p === 0 ? "Middle" : Math.abs(p) + "% " + (p < 0 ? "left" : "right"); }
                onMoved: v => Eq.send({ balance: Math.round(v * 100) })
            }
            EqSlide {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                title: "Width"
                low: "Both sides the same"
                high: "Wide"
                value: Eq.st ? Eq.st.width / 100 - 1 : 0
                reading: { var p = Math.round(live * 100); return p === 0 ? "Normal" : p === -100 ? "Mono" : sec.signed(p) + "%"; }
                onMoved: v => Eq.send({ width: 100 + Math.round(v * 100) })
            }
        }
    }
    SettingRow {
        visible: Eq.ready
        title: "Headphone mode"
        detail: "Each ear hears a little of the other side, as with speakers. Easier on long listening."
        switchable: true
        checked: Eq.on && Eq.st.feed
        onToggled: on => Eq.send({ feed: on })
    }
    SectionNote {
        visible: Eq.on
        text: (Eq.st && Eq.st.cut < -0.05 ? "Turned down " + Math.abs(Eq.st.cut).toFixed(1) + " dB overall so the boost doesn't crackle. " : "") + "Double-click any slider to set it back. If your headset has its own equalizer, use one or the other."
    }
}
