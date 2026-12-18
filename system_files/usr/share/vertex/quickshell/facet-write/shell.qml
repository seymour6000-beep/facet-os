//@ pragma UseQApplication
import QtQuick
import Quickshell

// Vertex Write (1.6.0), started by /usr/bin/facet-write [FILE].
//   FACET_OPEN=/path   document to open (optional)
// Theme, Glass, Icon, IconButton, FField and FButton are copied in from the
// shell at build time so it looks exactly like the rest of Vertex.
ShellRoot {
    Write { startPath: Quickshell.env("FACET_OPEN") || "" }
}
