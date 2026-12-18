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

    // Phone link (1.4.0): each paired phone can sit on the desktop as a phone.
    Variants {
        model: Phone.list
        delegate: Component {
            PhoneWindow {}
        }
    }
    Welcome {}
    Splash {}
}
