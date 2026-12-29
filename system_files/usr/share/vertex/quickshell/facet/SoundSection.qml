import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire

// 4.0: Settings > Sound, all in Alloy (PipeWire):
//   * Output: where sound plays (speakers, headset, monitor…) and its volume.
//   * Input: which microphone is used and its level (how loud it records).
//   * Apps: a volume and mute for each app that is playing sound right now.
// Picking a device makes it the one Alloy uses from now on (PipeWire remembers).
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false

    // ── what PipeWire has ──
    readonly property var nodes: (Pipewire.nodes ? Pipewire.nodes.values : []).filter(n => n && String(n.name).indexOf("vertex.equalizer") !== 0)      // (6.1: not a device or an app)
    function audioOf(n) { return n && n.audio ? n.audio : null; }
    readonly property var outputs: nodes.filter(n => n && audioOf(n) && n.isSink && !n.isStream)
    readonly property var inputs: nodes.filter(n => n && audioOf(n) && !n.isSink && !n.isStream)
    // Apps playing sound. PipeWire's own word for it decides ("Stream/Output/Audio");
    // an app that is recording (a call, OBS) is "Stream/Input/Audio" and isn't listed.
    readonly property var allStreams: nodes.filter(n => n && audioOf(n) && n.isStream)
    readonly property var streams: allStreams.filter(n => plays(n))
    function plays(n) {
        var c = String((n.properties || {})["media.class"] || "");
        return c !== "" ? c === "Stream/Output/Audio" : n.isSink === true;
    }
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource

    // live volumes and names only while the page is open
    PwObjectTracker {
        objects: sec.shown ? sec.outputs.concat(sec.inputs).concat(sec.allStreams) : []
    }

    function label(n) {
        if (!n) return "";
        return n.description || n.nickname || n.name || "Unknown device";
    }
    function appName(n) {
        var p = n.properties || {};
        return p["application.name"] || p["application.process.binary"] || n.description || n.name || "App";
    }
    function appIcon(n) {
        var p = n.properties || {};
        return [p["application.icon-name"] || "", String(p["application.process.binary"] || "").toLowerCase(), "audio-x-generic"];
    }
    function vol(n) { var a = audioOf(n); return a ? a.volume : 0; }
    function setVol(n, v) {
        var a = audioOf(n);
        if (!a) return;
        a.muted = false;
        a.volume = Math.max(0, Math.min(1, v));
    }
    function toggleMute(n) { var a = audioOf(n); if (a) a.muted = !a.muted; }
    function isMuted(n) { var a = audioOf(n); return a ? a.muted : false; }

    // ── Output ──
    SectionHeading { text: "Output" }
    VolumeRow {
        visible: sec.sink !== null
        node: sec.sink
        title: sec.sink ? sec.label(sec.sink) : ""
        facetIcon: "vol-2"
    }
    SectionNote { visible: sec.outputs.length === 0; text: "No speakers or headphones found." }
    FButton {
        visible: sec.outputs.length > 0
        text: "Test sound"
        onClicked: Ui.run(["facet-system", "sound", "test"])
    }
    Repeater {
        model: sec.outputs.length > 1 ? sec.outputs : []
        delegate: DeviceRow {
            required property var modelData
            node: modelData
            current: sec.sink === modelData
            facetIcon: "sound"
            onPicked: Pipewire.preferredDefaultAudioSink = modelData
        }
    }

    // 6.1; 2.1: on a page of its own
    SettingRow {
        title: "Equalizer"
        detail: Eq.on ? "On: " + Eq.label + (Eq.st.phones ? ", for " + Eq.st.phones.name : "") : "Bass, voices, treble and your headphones"
        action: "Open"
        onActivated: Ui.settingsPage = "equalizer"
    }

    // ── Input ──
    SectionHeading { text: "Input" }
    VolumeRow {
        visible: sec.source !== null
        node: sec.source
        title: sec.source ? sec.label(sec.source) + " · microphone level" : ""
        facetIcon: "mic"
    }
    SectionNote { visible: sec.inputs.length === 0; text: "No microphone found." }
    Repeater {
        model: sec.inputs.length > 1 ? sec.inputs : []
        delegate: DeviceRow {
            required property var modelData
            node: modelData
            current: sec.source === modelData
            facetIcon: "mic"
            onPicked: Pipewire.preferredDefaultAudioSource = modelData
        }
    }

    // ── Apps ──
    SectionHeading { text: "Apps" }
    SectionNote { visible: sec.streams.length === 0; text: "Apps that are playing sound show up here, each with its own volume." }
    Repeater {
        model: sec.streams
        delegate: VolumeRow {
            required property var modelData
            node: modelData
            title: sec.appName(modelData)
            icons: sec.appIcon(modelData)
        }
    }

    // ── Modes (5.2: until 5.1 a button opened KDE's sound settings) ──
    readonly property var cards: (cardQ.result ? cardQ.result.cards : []).filter(c => c.modes.length > 1)
    SysQuery { id: cardQ }
    onShownChanged: if (shown) cardQ.load(["sound"])
    SectionHeading { visible: sec.cards.length > 0; text: "Modes" }
    SectionNote { visible: sec.cards.length > 0; text: "How each device is used. Leave these alone if your sound works." }
    Repeater {
        model: sec.cards
        delegate: ColumnLayout {
            id: cardBox
            required property var modelData
            Layout.fillWidth: true
            spacing: 8
            Text { Layout.fillWidth: true; text: cardBox.modelData.name; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 16; elide: Text.ElideRight }
            Flow {
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: cardBox.modelData.modes
                    delegate: Rectangle {
                        id: mode
                        required property var modelData
                        readonly property bool on: cardBox.modelData.mode === modelData.id
                        width: modeText.implicitWidth + 26
                        height: 34
                        radius: Theme.cornerR(10, 2)
                        color: on ? Theme.acc(0.24) : modeMouse.containsMouse ? Theme.hover : Theme.field
                        border.width: 1
                        border.color: on ? Theme.lit(0.5) : Theme.edge
                        Text { id: modeText; anchors.centerIn: parent; text: mode.modelData.name; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 15; font.weight: mode.on ? Font.DemiBold : Font.Normal }
                        MouseArea { id: modeMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (!mode.on) cardQ.act(["sound", "mode", cardBox.modelData.id, mode.modelData.id]) }
                    }
                }
            }
        }
    }
}
