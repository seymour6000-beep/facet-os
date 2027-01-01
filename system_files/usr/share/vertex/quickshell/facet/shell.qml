//@ pragma UseQApplication

// Facet shell entry point (run with: qs -p /usr/share/vertex/quickshell/facet/shell.qml).
import QtQuick
import Quickshell

ShellRoot {
    // 5.0: changes to the Halo look, once (it may arrive while you're signed in)
    Component.onCompleted: Quickshell.execDetached(["facet-look", "upgrade"])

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
                // 3.0 (Niri): there is no Plasma desktop underneath, so the shell
                // draws the background itself (same pictures and animation).
                LazyLoader {
                    active: Quickshell.env("VERTEX_COMPOSITOR") === "niri"
                    Wallpaper {
                        screen: perScreen.modelData
                    }
                }
                // 6.3: swiping in from the edges, in tablet mode
                LazyLoader {
                    active: Theme.touchSwipe && Quickshell.env("VERTEX_COMPOSITOR") === "niri"
                    EdgeSwipe {
                        screen: perScreen.modelData
                    }
                }
                // 2.2.1: the 2.1.1 desktop layer is switched off. It sat over KDE's
                // desktop and blocked clicks there (icons, files). DesktopLayer.qml
                // stays for a later, safer version; don't add it back without a
                // way to let left-clicks through.
            }
        }
    }

    // One of each; the compositor shows them on the active screen.
    Launcher {}
    ControlDeck {}
    PowerMenu {}
    TaskbarMenu {}
    UpdatesWindow {}
    // 3.6: Settings is the biggest window there is: it's made the first time you open it, and stays
    LazyLoader {
        active: Ui.settingsUsed
        SettingsWindow {}
    }
    UpdatePopup {}
    ReportWindow {}
    ReportPrompt {}
    ReportQuick {}          // 4.1
    ReportsWindow {}        // 4.1
    BigScreen {}            // 4.1
    AntiCheatPrompt {}
    RestartPrompt {}
    WeatherFlyout {}
    CalendarFlyout {}
    GameBar {}

    // Phone link (2.0.1): one Alloy 2 window per paired phone.
    Variants {
        model: Phone.ids
        delegate: Component {
            PhoneWindow {}
        }
    }
    Welcome {}

    // 3.0 (Niri): things Plasma did on KDE that the shell does on Niri.
    LazyLoader {
        active: Quickshell.env("VERTEX_COMPOSITOR") === "niri"
        Scope {
            LockScreen {}
            Notifications {}
            VolumeOsd {}
            ClipboardPanel {}
            OskWindow {}            // 6.3: the on-screen keyboard
            EmojiPanel {}           // 4.2: Super+.
            Snip {}                 // 4.0: the screenshot tool (Print Screen, Super+Shift+S)
        }
    }
    // 2.4: what you see while windows snap. By its file name: the desktop starts without it too.
    LazyLoader {
        active: Quickshell.env("VERTEX_COMPOSITOR") === "niri"
        source: Qt.resolvedUrl("SnapLayer.qml")
    }
    // 3.0: the gear shift for scenes (Super+S). By its file name, like the others here.
    LazyLoader {
        active: Quickshell.env("VERTEX_COMPOSITOR") === "niri"
        source: Qt.resolvedUrl("Shifter.qml")
    }
    // 3.1: the truck Logbook
    LazyLoader {
        active: Truck.open
        source: Qt.resolvedUrl("Logbook.qml")
    }
    // 3.2: the Time machine
    LazyLoader {
        active: Rewind.open
        source: Qt.resolvedUrl("RewindWindow.qml")
    }
    // 3.3: the PC doctor and your Software Inc. company
    LazyLoader { active: Doctor.open; source: Qt.resolvedUrl("DoctorWindow.qml") }
    LazyLoader { active: Car.open; source: Qt.resolvedUrl("CarWindow.qml") }      // 3.4: your truck, from Ford
    LazyLoader { active: Company.open; source: Qt.resolvedUrl("CompanyWindow.qml") }
    // Night Drive. By its file name, and only while it's shown: it costs nothing otherwise.
    LazyLoader {
        active: Ui.driveOpen
        source: Qt.resolvedUrl("NightDrive.qml")
    }
    // 5.1: asks for your password when something needs it. By its file name, so the shell still
    // starts if this can't load; KDE's helper takes over then (and if you choose it there).
    LazyLoader {
        id: password
        active: Quickshell.env("VERTEX_COMPOSITOR") === "niri" && !Ui.passwordByKde
        source: Qt.resolvedUrl("PasswordPrompt.qml")
    }
    Timer {
        running: Quickshell.env("VERTEX_COMPOSITOR") === "niri" && (password.item === null)
        interval: Ui.passwordByKde ? 500 : 6000
        onTriggered: Quickshell.execDetached(["/usr/libexec/facet/polkit-fallback"])
    }
}
