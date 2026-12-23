import QtQuick
// preview stand-in: the frozen wallpaper/screen image
Image {
    property var captureSource
    property bool live
    property bool paintCursor
    readonly property bool hasContent: captureSource !== null && captureSource !== undefined
    source: PreviewEnv.screenShot
    fillMode: Image.Stretch
}
