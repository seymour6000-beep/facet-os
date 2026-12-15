//@ pragma UseQApplication
import QtQuick
import Quickshell

// Facet Mail (1.5.0), started by /usr/bin/facet-mail. FACET_MAILTO=address opens
// a new message to that address. Theme, Glass, Icon and IconButton are copied in
// from the Facet shell at build time.
ShellRoot {
    Mail {
        mailto: Quickshell.env("FACET_MAILTO") || ""
    }
}
