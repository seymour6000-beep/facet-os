pragma Singleton
import QtQuick

QtObject {
    property var players: ({ values: [{ trackTitle: "Roll On", trackArtist: "Alabama", isPlaying: true, canTogglePlaying: true, canGoNext: true, canGoPrevious: true }] })
}
