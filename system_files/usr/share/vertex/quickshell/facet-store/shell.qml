//@ pragma UseQApplication
import QtQuick
import Quickshell

// Vertex Store (5.3), started by /usr/bin/vertex-store [APP-ID].
//   FACET_OPEN=id   an app to show first (optional)
// Theme, Prism, VCard, HaloLine, Icon, IconButton and FButton are copied in from the
// shell at build time.
ShellRoot {
    Store { startApp: Quickshell.env("FACET_OPEN") || "" }
}
