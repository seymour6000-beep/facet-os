import QtQuick

// 3.10.1: a notification's picture: tries each source (NotifyPics.candidates)
// until one loads; nothing at all if none does (the caller shows its own icon).
Image {
    id: pic
    property var sources: []
    property int at: 0
    readonly property bool picture: ok && at < sources.length && sources[at].picture === true
    readonly property bool ok: status === Image.Ready && at < sources.length
    onSourcesChanged: at = 0
    source: at < sources.length ? sources[at].src : ""
    asynchronous: true
    cache: false
    visible: ok
    onStatusChanged: if (status === Image.Error && at < sources.length) at += 1
}
