import QtQuick
import Qt.labs.folderlistmodel

// What's in a folder, for every Alloy app that shows one (2.6.1). Qt's own list can miss a
// file: when a second one lands just as it finishes reading the folder for the first, it
// forgets to look again. So once things are quiet it is read once more. Nothing moves on
// the screen unless something was missed.
FolderListModel {
    id: list
    property var only: []                    // which files: ["*.png", ...]; empty for all of them
    property bool extra: false               // (the same filter written another way makes it read again)
    property bool looking: false             // the second look is under way
    readonly property var globs: only && only.length > 0 ? only : ["*"]
    nameFilters: extra ? globs.concat([globs[0]]) : globs

    function look() { looking = true; extra = !extra; unsure.restart(); }
    onStatusChanged: {
        if (status !== FolderListModel.Ready) return;
        if (looking) { looking = false; unsure.stop(); }
        else settled.restart();
    }
    onCountChanged: settled.restart()
    property Timer settled: Timer { interval: 300; onTriggered: list.look() }
    property Timer unsure: Timer { interval: 2000; onTriggered: { list.looking = false; list.settled.restart(); } }
}
