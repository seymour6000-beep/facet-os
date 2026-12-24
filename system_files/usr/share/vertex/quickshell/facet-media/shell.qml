//@ pragma UseQApplication
import QtQuick
import Quickshell

// Facet Photos and Facet Player (1.3.0). One small Quickshell config, started by
// /usr/bin/facet-photos or /usr/bin/facet-player:
//   FACET_MEDIA=photos|player  which app
//   FACET_OPEN=/path           file or folder to open (optional)
// Theme, Glass, Icon, IconButton and FSlider are copied in from the Facet shell
// at build time so both apps look exactly like the rest of Facet.
ShellRoot {
    id: root
    Component.onCompleted: Theme.onPicture = true       // 4.3: photos and videos keep their dark room on every theme

    readonly property string mode: Quickshell.env("FACET_MEDIA") === "player" ? "player" : "photos"
    readonly property string openPath: Quickshell.env("FACET_OPEN") || ""

    Loader {
        active: root.mode === "photos"
        sourceComponent: Component { Photos { startPath: root.openPath } }
    }
    Loader {
        active: root.mode === "player"
        sourceComponent: Component { Player { startPath: root.openPath } }
    }
}
