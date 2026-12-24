import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// First-login tour. Opens after the splash on the first login, and any time
// from the launcher ("Facet Welcome") or: qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call welcome open
PanelWindow {
    id: tour

    visible: Ui.welcomeOpen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-welcome"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property int page: 0
    onVisibleChanged: if (visible) { page = 0; keys.forceActiveFocus(); }

    readonly property var pages: [
        { art: "logo",  title: "Welcome to the future of operating systems",
          body: "This is Vertex OS — a fast, gaming-ready system built on Bazzite and Linux, wearing Vertex's glass design. Here is a one-minute tour." },
        { art: "bar",   title: "The taskbar",
          body: "Everything lives in the bar along the bottom. On the left: the Vertex button and your favourite apps (a small chevron means the app is open; point at it to see its windows). On the right: tray icons, Wi-Fi and sound, the clock and the power button." },
        { art: "search", title: "Find anything",
          body: "Press the Windows key (or click the Vertex button) and start typing. Enter opens the top app. If nothing matches, Enter searches the web in Chrome." },
        { art: "wifi",  title: "Get online",
          body: "Click the status icons at the bottom right, then Internet. Pick your Wi-Fi network, type the password, and you're connected. Ethernet just works." },
        { art: "games", title: "Play your games",
          body: "Open Steam and sign in: Windows games just run. Super+Shift+G opens the big games screen, made for a controller, with your games, clips and screenshots. Alt+F10 saves the last moments of a game once Save clips is on in Settings, Gaming." },
        { art: "screen",   title: "Sharp and smooth",
          body: "The ★ size and the fastest refresh rate are already picked for every screen; change them in Settings, Display. For the most from a game, add  facet-game %command%  to its Steam launch options." },
        { art: "bar",   title: "Desktops, windows and screenshots",
          body: "Super+D shows the desktop and brings your windows back. The + on the taskbar opens another desktop. Super+Left and Right fill half the screen. Print Screen or Super+Shift+S takes a picture of any part of it." },
        { art: "bar",   title: "Quick keys",
          body: "Super+. opens the emoji picker. Super+V shows what you copied before. Super+E opens Files, where you can drag things between windows and undo with Ctrl+Z." },
        { art: "done",  title: "Something wrong?",
          body: "Right-click the Vertex button, choose Report a problem and say what happened in a line. Settings, About, Your reports shows what's been fixed. Save your settings to one file in Settings, Backup." },
        { art: "security", title: "Protected from day one",
          body: "A firewall blocks incoming connections, downloads are scanned for viruses every week, and the system's core files can't be changed by apps. The Security card in the control deck shows everything at a glance." },
        { art: "windows", title: "Windows is still there",
          body: "Click the power button at the bottom right and choose Restart into Windows. You can also pick a system from your PC's boot menu." },
        { art: "done",  title: "You're all set",
          body: "Updates download on their own, and a pop-up tells you when one is ready. You can open this tour again in Settings, About." }
    ]
    readonly property var cur: pages[page]

    function next() {
        if (page < pages.length - 1) page++;
        else Ui.welcomeOpen = false;
    }
    function back() { if (page > 0) page--; }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0.01, 0.02, 0.05, 0.6)
        MouseArea { anchors.fill: parent }
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Right || event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) tour.next();
            else if (event.key === Qt.Key_Left) tour.back();
            else if (event.key === Qt.Key_Escape) Ui.welcomeOpen = false;
            event.accepted = true;
        }
    }

    Glass {
        strong: true
        width: Math.max(320, Math.min(parent.width - 40, 720))
        height: Math.max(360, Math.min(parent.height - 40, 520))
        anchors.centerIn: parent
        radius: 26

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 28
            spacing: 18

            // Illustration
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(110, Math.min(220, tour.height * 0.25))
                implicitHeight: 220
                radius: Theme.cornerR(18, 6)
                gradient: Gradient {
                    GradientStop { position: 0; color: "#121a3a" }
                    GradientStop { position: 1; color: "#1c1440" }
                }
                border.width: 1
                border.color: Theme.edge
                clip: true

                // Logo art
                FacetLogo {
                    visible: tour.cur.art === "logo" || tour.cur.art === "done"
                    anchors.centerIn: parent
                    width: 120
                    height: 120
                    progress: tour.visible ? 1 : 0
                    rotation: tour.cur.art === "done" ? 30 : 0
                    Behavior on rotation { NumberAnimation { duration: 500; easing.type: Easing.OutBack } }
                }

                // Mini desktop used by the other pages
                Item {
                    visible: tour.cur.art !== "logo" && tour.cur.art !== "done"
                    anchors.fill: parent
                    anchors.margins: 16

                    // mini taskbar along the bottom
                    Rectangle {
                        id: miniBar
                        x: 0
                        y: parent.height - 28
                        width: parent.width
                        height: 28
                        radius: 9
                        color: Qt.rgba(1, 1, 1, tour.cur.art === "bar" ? 0.16 : 0.07)
                        border.width: tour.cur.art === "bar" || tour.cur.art === "wifi" || tour.cur.art === "games" || tour.cur.art === "windows" ? 1 : 0
                        border.color: Theme.accent
                        FacetLogo { x: 6; y: 6; width: 16; height: 16 }
                        Row {
                            x: 30
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6
                            Repeater {
                                model: ["#4285f4", "#1b2838", "#f2b134", "#34d399", "#8b5cf6", "#94a3b8"]
                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    width: 18; height: 18; radius: 5
                                    color: modelData
                                    border.width: (tour.cur.art === "games" && index === 1) ? 2 : 0
                                    border.color: "white"
                                }
                            }
                        }
                        Rectangle {
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: 118; height: 20; radius: 6
                            color: tour.cur.art === "wifi" || tour.cur.art === "windows" ? Theme.accent : Qt.rgba(1, 1, 1, 0.1)
                            Text {
                                anchors.centerIn: parent
                                text: "Wi-Fi  70%   9:41 AM   ⏻"
                                color: "white"
                                font.family: Theme.font
                                font.pixelSize: 9
                            }
                        }
                    }

                    // launcher / search mock
                    Rectangle {
                        visible: tour.cur.art === "search"
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: 0
                        anchors.verticalCenterOffset: -14
                        width: 300; height: 140; radius: 12
                        color: Qt.rgba(0.05, 0.07, 0.12, 0.95)
                        border.width: 1; border.color: Theme.edge
                        Rectangle {
                            x: 12; y: 12; width: parent.width - 24; height: 26; radius: 8
                            color: Theme.field; border.width: 1; border.color: Theme.accent
                            Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: "chr|"; color: Theme.text; font.pixelSize: 12; font.family: Theme.font }
                        }
                        Row {
                            x: 12; y: 52; spacing: 10
                            Repeater {
                                model: ["Chrome", "Steam", "Files", "Music"]
                                delegate: Column {
                                    required property var modelData
                                    required property int index
                                    spacing: 4
                                    Rectangle { width: 52; height: 44; radius: 10; color: index === 0 ? Theme.acc(0.35) : Qt.rgba(1, 1, 1, 0.08) }
                                    Text { width: 52; horizontalAlignment: Text.AlignHCenter; text: modelData; color: Theme.dim; font.pixelSize: 9; font.family: Theme.font }
                                }
                            }
                        }
                    }

                    // wifi deck mock
                    Rectangle {
                        visible: tour.cur.art === "wifi" || tour.cur.art === "windows" || tour.cur.art === "screen" || tour.cur.art === "security"
                        anchors.right: parent.right
                        y: 0
                        width: 210; height: parent.height - 36; radius: 12
                        color: Qt.rgba(0.05, 0.07, 0.12, 0.95)
                        border.width: 1; border.color: Theme.edge
                        Column {
                            x: 12; y: 12; spacing: 6
                            width: parent.width - 24
                            Text { text: tour.cur.art === "wifi" ? "Internet · Connected" : (tour.cur.art === "screen" ? "Display · 165 Hz" : (tour.cur.art === "security" ? "Security · Protected" : "Power")); color: Theme.good; font.pixelSize: 11; font.family: Theme.font }
                            Repeater {
                                model: tour.cur.art === "wifi" ? ["Home-WiFi", "Neighbour-5G", "Cafe Guest"] : (tour.cur.art === "screen" ? ["3440 × 1440", "100% ★", "165 Hz"] : (tour.cur.art === "security" ? ["✓ Firewall on", "✓ No threats found", "✓ Updates automatic"] : ["Shut down", "Restart into Windows", "Restart"]))
                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    width: parent.width; height: 24; radius: 7
                                    color: index === (tour.cur.art === "windows" ? 1 : 0) ? Theme.acc(0.3) : Qt.rgba(1, 1, 1, 0.06)
                                    Text { x: 8; anchors.verticalCenter: parent.verticalCenter; text: modelData; color: Theme.text; font.pixelSize: 10; font.family: Theme.font }
                                }
                            }
                        }
                    }

                    // game tile
                    Rectangle {
                        visible: tour.cur.art === "games"
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: 20
                        anchors.verticalCenterOffset: 14
                        width: 260; height: 130; radius: 12
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#1b2838" }
                            GradientStop { position: 1; color: "#2a475e" }
                        }
                        Text { x: 14; y: 12; text: "Library"; color: "white"; font.pixelSize: 13; font.weight: Font.DemiBold; font.family: Theme.font }
                        Row {
                            x: 14; y: 40; spacing: 8
                            Repeater {
                                model: ["#e74c3c", "#9b59b6", "#16a085", "#f39c12"]
                                delegate: Rectangle { required property var modelData; width: 50; height: 70; radius: 6; color: modelData }
                            }
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: tour.cur.title
                color: Theme.text
                wrapMode: Text.WordWrap
                font.family: Theme.font
                font.pixelSize: tour.page === 0 ? 26 : 22
                font.weight: Font.DemiBold
            }
            Text {
                Layout.fillWidth: true
                Layout.fillHeight: true
                text: tour.cur.body
                color: Theme.dim
                wrapMode: Text.WordWrap
                font.family: Theme.font
                font.pixelSize: 14
                lineHeight: 1.25
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Row {
                    spacing: 6
                    Repeater {
                        model: tour.pages.length
                        delegate: Rectangle {
                            required property int index
                            width: index === tour.page ? 20 : 7
                            height: 7
                            radius: 3.5
                            color: index === tour.page ? Theme.accent : Qt.rgba(1, 1, 1, 0.2)
                            Behavior on width { NumberAnimation { duration: Theme.anim } }
                        }
                    }
                }
                Item { Layout.fillWidth: true }
                FButton {
                    text: "Skip"
                    visible: tour.page < tour.pages.length - 1
                    onClicked: Ui.welcomeOpen = false
                }
                FButton {
                    text: "Back"
                    visible: tour.page > 0
                    onClicked: tour.back()
                }
                FButton {
                    text: tour.page === 0 ? "Start the tour" : (tour.page === tour.pages.length - 1 ? "Let's go" : "Next")
                    primary: true
                    onClicked: tour.next()
                }
            }
        }
    }
}
