import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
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
        { art: "logo", title: "Welcome to Alloy",
          body: "Here's a one-minute look around. The arrow keys turn the pages, and you can open this again in Settings, About." },
        { art: "bar", title: "The taskbar",
          body: "Your open apps are along the bottom, each with its name. Point at one to see its windows. The Alloy mark at the left opens Start. The clock and the weather stand in the middle; click them for more. The song that's playing, sound and the power button are at the right. Settings, Taskbar can move the clock and your apps to either side." },
        { art: "start", title: "Start",
          body: "Press the Windows key or click the Alloy mark. Your apps are sorted by what they're for, with your recent files and games beside them. Start typing to find anything; Enter opens the first one." },
        { art: "deck", title: "Quick controls",
          body: "Click the sound and internet icons at the bottom right. The levers set the sound, the microphone and the screen. Choose Internet to pick your Wi-Fi network and type its password." },
        { art: "games", title: "Your games",
          body: "Open Steam and sign in: most Windows games just run. Super+Shift+G opens the games screen, made for a controller, with your clips and screenshots. Alt+F10 saves the last moments of a game once Save clips is on in Settings, Gaming." },
        { art: "screen", title: "Your screens",
          body: "The best size and the fastest refresh rate are picked for every screen; change them in Settings, Display. For the most from a game, add  facet-game %command%  to its Steam launch options." },
        { art: "strip", title: "Your desktop",
          body: "What's on your desktop is in a strip along the top. Right-click for more. Super+D shows the desktop and brings your windows back, and the + on the taskbar opens another desktop." },
        { art: "windows", title: "Windows and pictures",
          body: "A window's name and buttons are on the tab at its top left. Drag a window to a side, a corner or the top of the screen to snap it there, or press Super+Z for the layouts. Print Screen or Super+Shift+S takes a picture of any part of it." },
        { art: "keys", title: "Quick keys",
          body: "Super+. opens the emoji picker. Super+V shows what you copied before. Super+E opens Files, where you can drag things between windows and undo with Ctrl+Z." },
        { art: "safe", title: "Safe from the start",
          body: "A firewall blocks connections from outside, downloads are checked for viruses every week, and apps can't change the system's own files. Settings, Security shows all of it." },
        { art: "bar", title: "Your other system is still there",
          body: "If Windows is on this PC, click the power button at the bottom right and choose Restart into Windows. You can also pick it from your PC's boot menu." },
        { art: "logo", title: "That's it",
          body: "Updates download on their own, and a note tells you when one is ready. If something's wrong, right-click the Alloy mark, choose Report a problem and say what happened in a line." }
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

    Item {
        id: card
        width: Math.max(320, Math.min(parent.width - 40, 1120))
        height: Math.max(360, Math.min(parent.height - 40, 560))
        anchors.centerIn: parent
        readonly property bool side: width > 820          // the picture beside the words

        Shape {
            anchors.fill: parent
            antialiasing: true
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillColor: Theme.paper
                PathPolyline { path: [Qt.point(0, 0), Qt.point(card.width, 0), Qt.point(card.width, card.height - 44), Qt.point(card.width - 24, card.height), Qt.point(0, card.height), Qt.point(0, 0)] }
            }
        }
        // the dark plate the picture is on
        SlantBox {
            id: plate
            width: card.side ? Math.round(card.width * 0.56) : card.width
            height: card.side ? card.height : Math.round(card.height * 0.42)
            slant: card.side ? 120 : 0
            flatLeft: true
            flatRight: !card.side
            color: Theme.plateTop
            color2: Theme.plateBottom
        }

        Image {
            source: "mark.png"
            mipmap: true
            visible: tour.cur.art === "logo"
            x: (plate.width - plate.slant / 2 - width) / 2
            anchors.verticalCenter: plate.verticalCenter
            width: 266
            height: 184
        }

        // a small desktop, with the part being talked about in colour
        Item {
            id: mini
            visible: tour.cur.art !== "logo"
            readonly property string art: tour.cur.art
            width: Math.min(plate.width - plate.slant - 70, 460)
            height: Math.round(width * 0.62)
            x: 40
            anchors.verticalCenter: plate.verticalCenter
            readonly property color on: Theme.accentMid
            readonly property string picture: ({ safe: "shield-ok", screen: "display" })[art] || "keyboard"
            readonly property color off: "#aab4ba"
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0; color: "#eef1f3" }
                    GradientStop { position: 1; color: "#c4ccd2" }
                }
            }
            // the strip along the top
            Row {
                x: 14; y: 12; spacing: -3
                Repeater { model: 4; delegate: SlantBox { required property int index; width: 62; height: 18; color: mini.art === "strip" ? mini.on : "#ffffff" } }
            }
            // a window with its tab
            Item {
                visible: ["windows", "screen", "keys", "bar", "safe"].indexOf(mini.art) >= 0
                x: 70; y: 52; width: parent.width - 150; height: parent.height - 110
                SlantBox { width: 110; height: 18; flatLeft: true; color: mini.art === "windows" ? mini.on : "#36424a" }
                SlantBox { x: 104; width: 30; height: 18; color: mini.art === "windows" ? mini.on : mini.off }
                Rectangle {
                    y: 18; width: parent.width; height: parent.height - 18; color: "#ffffff"
                    Icon {
                        anchors.centerIn: parent
                        visible: mini.art !== "windows" && mini.art !== "bar"
                        facet: mini.picture
                        size: 84
                        ownInk: Theme.deepTop
                    }
                }
            }
            // Start
            SlantBox {
                visible: mini.art === "start"
                y: 0; width: 210; height: parent.height - 30; slant: 60; flatLeft: true
                color: Theme.deepTop; color2: Theme.deepBottom
                Column {
                    x: 16; y: 20; spacing: 10
                    Repeater {
                        model: 4
                        delegate: Row {
                            required property int index
                            spacing: 8
                            Repeater { model: 3; delegate: SlantBox { required property int index; width: 34; height: 22; color: mini.on } }
                        }
                    }
                }
            }
            // Quick controls
            SlantBox {
                visible: mini.art === "deck"
                x: parent.width - width; y: 30; width: 220; height: parent.height - 60; slant: 70; flatRight: true
                color: Theme.deepTop; color2: Theme.deepBottom
                Row {
                    x: 66; y: 26; spacing: 16
                    Repeater {
                        model: [0.7, 0.45, 0.85]
                        delegate: Rectangle {
                            id: lev
                            required property real modelData
                            width: 26; height: mini.height - 116; color: Qt.rgba(1, 1, 1, 0.14)
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.height * lev.modelData; color: mini.on }
                        }
                    }
                }
            }
            // the games screen
            Item {
                visible: mini.art === "games"
                anchors.fill: parent
                Rectangle { anchors.fill: parent; color: Theme.deepTop }
                SlantBox { y: parent.height - 78; width: parent.width * 0.55; height: 62; flatLeft: true; color: mini.on }
                Column {
                    x: parent.width * 0.62; y: 18; spacing: 8
                    Repeater { model: 5; delegate: Rectangle { required property int index; width: mini.width * 0.34; height: (mini.height - 68) / 5; color: index === 0 ? mini.on : "#e4e8eb" } }
                }
            }
            // the taskbar
            Item {
                visible: mini.art !== "games"
                y: parent.height - 24; width: parent.width; height: 24
                Rectangle { anchors.fill: parent; color: "#232d33" }
                Rectangle { width: parent.width; height: 2; color: "#c3ced4" }
                SlantBox { y: 2; width: 58; height: 22; flatLeft: true; round: 0; metal: false; color: mini.art === "start" ? mini.on : Theme.accentOnDark; FacetLogo { x: 14; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 12; ink: "#ffffff" } }
                Row {
                    x: 60; y: 4; spacing: -4
                    Repeater { model: 3; delegate: SlantBox { required property int index; width: 52; height: 18; metal: false; color: mini.art === "bar" ? (index === 0 ? mini.on : Theme.pal.light) : index === 0 ? "#e6ebed" : "#46535b" } }
                }
                BlockMini { x: (parent.width - width) / 2 + 40; y: -8; width: 92; height: 32; crown: "#f1f4f5"; foot: "#bac3c9" }
                SlantBox { x: parent.width - width - 6; y: 5; width: 60; height: 15; metal: false; color: mini.art === "deck" ? mini.on : "#46535b" }
            }
        }

        ColumnLayout {
            x: card.side ? plate.width + 10 : 32
            y: card.side ? 56 : plate.height + 24
            width: card.width - x - 44
            height: card.height - y - 32
            spacing: 18

            Text {
                Layout.fillWidth: true
                text: tour.cur.title
                color: Theme.text
                wrapMode: Text.WordWrap
                font.family: Theme.font
                font.pixelSize: card.side ? 36 : 26
                font.weight: Font.Bold
            }
            Text {
                Layout.fillWidth: true
                Layout.fillHeight: true
                text: tour.cur.body
                color: Theme.dim
                wrapMode: Text.WordWrap
                font.family: Theme.font
                font.pixelSize: 18
                lineHeight: 1.3
            }
            // where you are
            Row {
                spacing: -2
                Repeater {
                    model: tour.pages.length
                    delegate: SlantBox {
                        required property int index
                        width: 26
                        height: 10
                        color: index <= tour.page ? Theme.accentMid : Theme.pressed
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                FButton {
                    text: tour.page === 0 ? "Look around" : (tour.page === tour.pages.length - 1 ? "Start using Alloy" : "Next")
                    primary: true
                    onClicked: tour.next()
                }
                FButton {
                    text: "Back"
                    visible: tour.page > 0
                    onClicked: tour.back()
                }
                FButton {
                    text: "Skip"
                    visible: tour.page < tour.pages.length - 1
                    onClicked: Ui.welcomeOpen = false
                }
                Item { Layout.fillWidth: true }
            }
        }
    }
}
