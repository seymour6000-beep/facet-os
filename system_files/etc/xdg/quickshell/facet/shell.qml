//@ pragma UseQApplication

// Facet shell entry point (run with: qs -c facet).
import QtQuick
import Quickshell

ShellRoot {
    // Bar and rail on every screen.
    Variants {
        model: Quickshell.screens
        delegate: Component {
            Scope {
                id: perScreen
                required property var modelData
                TopBar {
                    screen: perScreen.modelData
                }
                Rail {
                    screen: perScreen.modelData
                }
            }
        }
    }

    // One launcher, deck and splash; the compositor shows them on the active screen.
    Launcher {}
    ControlDeck {}
    Setup {}
    Welcome {}
    Splash {}
}
