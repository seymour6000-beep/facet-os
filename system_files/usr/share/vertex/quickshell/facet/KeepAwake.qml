import QtQuick
import Quickshell.Wayland

// 4.1: asks the desktop to keep the screen on (Settings > Power & sleep) while you
// use Big screen with a controller. In its own file: BigScreen goes without if this
// Quickshell doesn't have it.
IdleInhibitor {
    enabled: false
}
