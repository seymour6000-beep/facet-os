import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire

// 4.0: Settings > Sound, all in Vertex (PipeWire):
//   * Output: where sound plays (speakers, headset, monitor…) and its volume.
//   * Input: which microphone is used and its level (how loud it records).
//   * Apps: a volume and mute for each app that is playing sound right now.
// Picking a device makes it the one Vertex uses from now on (PipeWire remembers).
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false

    // ── what PipeWire has ──
    readonly property var nodes: Pipewire.nodes ? Pipewire.nodes.values : []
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

    FButton {
        Layout.topMargin: 6
        text: "More sound settings"
        onClicked: { Ui.settingsOpen = false; Ui.run(["systemsettings", "kcm_pulseaudio"]); }
    }
}
