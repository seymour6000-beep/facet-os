import QtQuick
import Quickshell.Wayland

// 4.0: asks the desktop to keep the screen on (Settings > Power & sleep) while a
// video plays. In its own file: Player loads it, and simply goes without if this
// Quickshell doesn't have it.
IdleInhibitor {
    enabled: false
}
