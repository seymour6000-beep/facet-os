import QtQuick
import Quickshell.Services.Mpris

// The song that's playing, on the taskbar (2.4): click to pause or carry on, turn the wheel
// for the next or the last one. Not there when nothing plays. Loaded by its file name, so the
// taskbar is fine without it.
Item {
    id: chip
    property color ink: "#ffffff"
    property color dim: "#cccccc"
    property color glow: Qt.rgba(1, 1, 1, 0.12)
    property real room: 250
    signal hint(string words)
    // the one that plays, or the one paused last
    readonly property var who: {
        var all = Mpris.players ? Mpris.players.values : [], best = null;
        for (var i = 0; i < all.length; i++) {
            if (!all[i] || String(all[i].trackTitle || "") === "") continue;
            if (all[i].isPlaying) return all[i];
            if (!best) best = all[i];
        }
        return best;
    }
    readonly property bool on: who !== null
    readonly property string title: on ? String(who.trackTitle || "") : ""
    readonly property string artist: on ? String(who.trackArtist || "") : ""
    implicitWidth: on ? row.implicitWidth + 24 : 0
    implicitHeight: 42
    Rectangle { anchors.fill: parent; radius: 6; color: area.containsMouse ? chip.glow : "transparent" }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 11
        Icon { anchors.verticalCenter: parent.verticalCenter; facet: chip.on && chip.who.isPlaying && !area.containsMouse ? "music" : chip.on && chip.who.isPlaying ? "pause" : "play"; size: 21; ownInk: chip.ink; tint: chip.ink }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, chip.room)
            text: chip.title
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: chip.ink
            opacity: chip.on && chip.who.isPlaying ? 1 : 0.65
            font.family: Theme.font
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        anchors.topMargin: -12             // the bar's whole height, to the screen's edge
        anchors.bottomMargin: -12
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onContainsMouseChanged: chip.hint(containsMouse ? chip.title + (chip.artist !== "" ? " · " + chip.artist : "") : "")
        onClicked: if (chip.on && chip.who.canTogglePlaying) chip.who.togglePlaying()
        onWheel: w => {
            if (!chip.on || turn.running) return;
            turn.start();
            if (w.angleDelta.y < 0) { if (chip.who.canGoNext) chip.who.next(); }
            else if (chip.who.canGoPrevious) chip.who.previous();
        }
    }
    Timer { id: turn; interval: 500 }        // (one turn of the wheel is one song)
}
