import QtQuick
import Quickshell
import Quickshell.Wayland

// The desktop's right-click menu (2.1.1). A see-through layer over KDE's desktop
// (under every window) catches right-clicks on the background and opens the
// Vertex menu right where you clicked, instead of KDE's old-style menu.
// Files on the desktop stay one click away: "Open Desktop folder".
PanelWindow {
    id: layer

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "vertex-desktop"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: mouse => Ui.openMenu(Menus.desktop(), mouse.x, layer.screen, mouse.y)
    }
}
