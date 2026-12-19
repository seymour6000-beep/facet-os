//@ pragma UseQApplication

// Facet shell entry point (run with: qs -p /usr/share/vertex/quickshell/facet/shell.qml).
import QtQuick
import Quickshell

ShellRoot {
    // Taskbar on every screen.
    Variants {
        model: Quickshell.screens
        delegate: Component {
            Scope {
                id: perScreen
                required property var modelData
                Taskbar {
                    screen: perScreen.modelData
                }
                // 2.1.1: the desktop's right-click menu
                DesktopLayer {
                    screen: perScreen.modelData
                }
            }
        }
    }

    // One of each; the compositor shows them on the active screen.
    Launcher {}
    ControlDeck {}
    PowerMenu {}
    TaskbarMenu {}
    UpdatesWindow {}
    SettingsWindow {}
    UpdatePopup {}
    ReportWindow {}
    ReportPrompt {}
    AntiCheatPrompt {}
    RestartPrompt {}
    WeatherFlyout {}
    CalendarFlyout {}
    GameBar {}

    // Phone link (2.0.1): one Vertex 2 window per paired phone.
    Variants {
        model: Phone.list
        delegate: Component {
            PhoneWindow {}
        }
    }
    Welcome {}
    Splash {}
}
