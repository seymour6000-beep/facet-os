//@ pragma UseQApplication
import QtQuick
import Quickshell

// The Open and Save windows (5.1), started by /usr/libexec/facet/pick.py:
//   VERTEX_PICK=folder   a private folder with ask.json (what's asked) and answer.json
ShellRoot {
    Picker { box: Quickshell.env("VERTEX_PICK") || "" }
}
