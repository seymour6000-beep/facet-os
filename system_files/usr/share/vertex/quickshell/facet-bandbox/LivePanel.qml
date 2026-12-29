import QtQuick
import QtQuick.Layouts

// What the band is playing right now (2.2): the chord and the one after it, the beat,
// and the notes on a piano keyboard or a guitar neck. The chord's notes are tinted
// (its root stronger); the soloist's notes light up as they're played.
Item {
    id: live
    property string view: "keys"         // keys, neck
    property string chord: ""
    property string next: ""
    property var tones: []               // pitch classes of the chord
    property int root: -1
    property var solo: []                // MIDI notes the soloist is holding
    property int beat: -1
    property int beats: 4
    signal viewPicked(string view)

    readonly property color soloColor: "#f0a020"
    readonly property var names: ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]
    function has(p) { return tones.indexOf(p % 12) >= 0; }

    RowLayout {
        anchors.fill: parent
        spacing: 16

        ColumnLayout {
            Layout.fillWidth: false
            Layout.preferredWidth: 190
            Layout.fillHeight: true
            spacing: 2
            Text {
                Layout.fillWidth: true
                text: live.chord !== "" ? live.chord : "–"
                color: live.chord !== "" ? Theme.text : Theme.faint
                font.family: Theme.font
                font.pixelSize: 40
                font.weight: Font.Bold
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 18
            }
            Text {
                Layout.fillWidth: true
                text: live.next !== "" ? "Next: " + live.next : (live.chord === "" ? "Press Play to see the notes" : " ")
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 15
                elide: Text.ElideRight
            }
            Item { Layout.fillHeight: true }
            Row {
                spacing: 7
                Repeater {
                    model: live.beats
                    SlantBox {
                        width: 24
                        height: 9
                        color: index === live.beat ? (index === 0 ? Theme.accent : Theme.text) : Theme.hover
                    }
                }
            }
        }

        // ── piano ──
        Item {
            id: piano
            visible: live.view === "keys"
            Layout.fillWidth: true
            Layout.fillHeight: true
            readonly property int low: 36
            readonly property var steps: [0, 2, 4, 5, 7, 9, 11]
            readonly property real keyW: width / 36
            Repeater {
                model: 36
                Rectangle {
                    readonly property int pitch: piano.low + Math.floor(index / 7) * 12 + piano.steps[index % 7]
                    readonly property bool lit: live.solo.indexOf(pitch) >= 0
                    readonly property bool inChord: live.has(pitch)
                    x: index * piano.keyW
                    width: piano.keyW - 1.5
                    height: piano.height
                    radius: 3
                    color: lit ? live.soloColor : (inChord ? Qt.tint("#f3f4f4", Theme.acc(pitch % 12 === live.root ? 0.62 : 0.30)) : "#f3f4f4")
                    border.width: 1
                    border.color: "#8b9092"
                    Text {
                        visible: parent.inChord || index % 7 === 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 6
                        text: index % 7 === 0 && !parent.inChord ? "C" + (Math.floor(index / 7) + 2) : live.names[parent.pitch % 12]
                        color: parent.inChord || parent.lit ? "#10181a" : "#5d6466"
                        font.family: Theme.font
                        font.pixelSize: 12
                        font.weight: parent.inChord ? Font.DemiBold : Font.Normal
                    }
                }
            }
            Repeater {
                model: 25                                    // the black keys
                Rectangle {
                    readonly property int slot: index % 5
                    readonly property int pitch: piano.low + Math.floor(index / 5) * 12 + [1, 3, 6, 8, 10][slot]
                    readonly property bool lit: live.solo.indexOf(pitch) >= 0
                    readonly property bool inChord: live.has(pitch)
                    x: (Math.floor(index / 5) * 7 + [1, 2, 4, 5, 6][slot]) * piano.keyW - width / 2 - 0.75
                    width: piano.keyW * 0.62
                    height: piano.height * 0.6
                    radius: 3
                    color: lit ? live.soloColor : (inChord ? Qt.tint("#1b2022", Theme.acc(pitch % 12 === live.root ? 0.95 : 0.6)) : "#1b2022")
                    border.width: 1
                    border.color: "#0c0f10"
                }
            }
        }

        // ── guitar neck ──
        Item {
            id: neck
            visible: live.view === "neck"
            Layout.fillWidth: true
            Layout.fillHeight: true
            readonly property var open: [64, 59, 55, 50, 45, 40]      // high E at the top, as in tabs
            readonly property int frets: 15
            readonly property real openW: 44
            readonly property real fretW: (width - openW) / frets
            readonly property real rowH: (height - 16) / 6
            // where a guitarist would likely play each of the soloist's notes: near the middle of the neck
            readonly property var spots: {
                var out = [];
                for (var i = 0; i < live.solo.length; i++) {
                    var p = live.solo[i], onStr = -1, atFret = -1;
                    while (p > 79) p -= 12;
                    while (p < 40) p += 12;
                    for (var s = 0; s < 6; s++) {
                        var f = p - open[s];
                        if (f >= 0 && f <= frets && (onStr < 0 || Math.abs(f - 7) < Math.abs(atFret - 7))) { onStr = s; atFret = f; }
                    }
                    if (onStr >= 0) out.push(onStr * 100 + atFret);
                }
                return out;
            }
            Rectangle {
                x: neck.openW
                width: parent.width - neck.openW
                height: neck.rowH * 6
                radius: 4
                color: "#3b2a22"
            }
            Repeater {
                model: neck.frets + 1
                Rectangle {
                    x: neck.openW + index * neck.fretW - (index === neck.frets ? 2 : 0)
                    width: index === 0 ? 5 : 2
                    height: neck.rowH * 6
                    color: index === 0 ? "#efe9dc" : "#9a9184"
                }
            }
            Repeater {
                model: [3, 5, 7, 9, 12, 15]
                Text {
                    x: neck.openW + (modelData - 0.5) * neck.fretW - width / 2
                    y: neck.rowH * 6 + 1
                    text: modelData
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 11
                }
            }
            Repeater {
                model: 6
                Rectangle {
                    x: neck.openW
                    y: (index + 0.5) * neck.rowH - height / 2
                    width: parent.width - neck.openW
                    height: 1 + index * 0.35
                    color: "#cfc8bb"
                }
            }
            Repeater {
                model: 6 * (neck.frets + 1)
                Rectangle {
                    readonly property int str: Math.floor(index / (neck.frets + 1))
                    readonly property int fret: index % (neck.frets + 1)
                    readonly property int pitch: neck.open[str] + fret
                    readonly property bool lit: neck.spots.indexOf(str * 100 + fret) >= 0
                    readonly property bool isRoot: pitch % 12 === live.root
                    visible: lit || live.has(pitch)
                    height: Math.min(neck.rowH - 2, 22)
                    width: Math.max(height, Math.min(30, neck.fretW - 8))
                    radius: height / 2
                    x: (fret === 0 ? neck.openW / 2 - 4 : neck.openW + (fret - 0.5) * neck.fretW) - width / 2
                    y: (str + 0.5) * neck.rowH - height / 2
                    color: lit ? live.soloColor : (isRoot ? Theme.accent : "#e9edee")
                    Text {
                        anchors.centerIn: parent
                        text: live.names[parent.pitch % 12]
                        color: parent.isRoot && !parent.lit ? "white" : "#10181a"
                        font.family: Theme.font
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: false
            Layout.preferredWidth: 104
            Layout.fillHeight: true
            spacing: 6
            FButton { Layout.fillWidth: true; text: "Piano"; primary: live.view === "keys"; onClicked: live.viewPicked("keys") }
            FButton { Layout.fillWidth: true; text: "Guitar"; primary: live.view === "neck"; onClicked: live.viewPicked("neck") }
            Item { Layout.fillHeight: true }
            Row {
                spacing: 6
                Rectangle { width: 12; height: 12; radius: 3; color: live.soloColor; anchors.verticalCenter: parent.verticalCenter }
                Text { text: "Soloist"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 13 }
            }
        }
    }
}
