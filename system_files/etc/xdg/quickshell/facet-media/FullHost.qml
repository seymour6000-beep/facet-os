import QtQuick
import Quickshell
import Quickshell.Wayland

// Full screen for Facet Photos / Facet Player: a black layer over everything
// (taskbar included). The app moves its stage into `host` while it's shown.
PanelWindow {
    id: fs

    property alias host: host

    visible: false
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "black"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-media-fullscreen"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Item {
        id: host
        anchors.fill: parent
    }
}
