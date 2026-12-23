//@ pragma UseQApplication
import QtQuick
import Quickshell

// Vertex Files (4.0), started by /usr/bin/facet-files [FOLDER].
//   FACET_OPEN=/path   folder to open (optional; your Home if missing)
// Theme, Prism, VCard, Icon, IconButton and FButton are copied in from the
// shell at build time so it looks exactly like the rest of Vertex.
ShellRoot {
    Files { startPath: Quickshell.env("FACET_OPEN") || "" }
}
