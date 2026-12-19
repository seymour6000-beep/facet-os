//@ pragma UseQApplication
import QtQuick
import Quickshell

// BandBox (2.1.0), started by /usr/bin/facet-bandbox [FILE].
//   FACET_OPEN=/path   a .bbox song to open (optional)
// Theme, Glass, Icon, IconButton, FButton, FSlider and FSwitch are copied in
// from the shell at build time so it looks exactly like the rest of Vertex.
ShellRoot {
    BandBox { startPath: Quickshell.env("FACET_OPEN") || "" }
}
