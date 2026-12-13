pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "lib/logic.js" as Logic

// Speaker volume through PipeWire.
Singleton {
    id: audio

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool ready: sink !== null && sink !== undefined && sink.ready !== false && sink.audio !== null && sink.audio !== undefined
    readonly property real volume: ready ? sink.audio.volume : 0
    readonly property bool muted: ready ? sink.audio.muted : false
    readonly property string icon: Logic.volumeIcon(volume, muted)
    readonly property string deviceName: ready ? (sink.description || sink.nickname || sink.name || "Speakers") : "No sound output"

    function setVolume(v) {
        if (!ready) return;
        sink.audio.muted = false;
        sink.audio.volume = Math.max(0, Math.min(1, v));
    }
    function nudge(delta) { setVolume(volume + delta); }
    function toggleMute() {
        if (ready) sink.audio.muted = !sink.audio.muted;
    }

    // Keeps the sink's properties live.
    PwObjectTracker {
        objects: audio.sink ? [audio.sink] : []
    }
}
