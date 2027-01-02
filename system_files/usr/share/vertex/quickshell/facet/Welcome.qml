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
        { art: "logo", title: "Welcome to Sunholm",
          body: "Here's a one-minute look around. The arrow keys turn the pages, and you can open this again in Settings, About." },
        { art: "bar", title: "The taskbar",
          body: "Your apps are along the bottom, with a small light under the ones that are open. Point at one to see its windows. The Sunholm mark at the left opens Start. The clock and the weather stand in the middle; click them for more. The song that's playing, sound and the power button are at the right. Settings, Taskbar can move the clock and your apps to either side." },
        { art: "start", title: "Start",
          body: "Press the Windows key or click the Sunholm mark. Your apps are sorted by what they're for, with your recent files and games beside them. Start typing to find anything; Enter opens the first one." },
        { art: "deck", title: "Quick controls",
          body: "Click the sound and internet icons at the bottom right. The sliders set the sound and the screen's brightness. Choose Internet to pick your Wi-Fi network and type its password." },
        { art: "games", title: "Your games",
          body: "Open Steam and sign in: most Windows games just run. Super+Shift+G opens the games screen, made for a controller, with your clips and screenshots. Alt+F10 saves the last moments of a game once Save clips is on in Settings, Gaming." },
        { art: "screen", title: "Your screens",
          body: "The best size and the fastest refresh rate are picked for every screen; change them in Settings, Display. For the most from a game, add  facet-game %command%  to its Steam launch options." },
        { art: "strip", title: "Your desktop",
          body: "What's on your desktop is in a strip along the top. Right-click for more. Super+D shows the desktop and brings your windows back, and the + on the taskbar opens another desktop." },
        { art: "windows", title: "Windows and pictures",
          body: "A window's name is at its top left and its buttons are at the right. Drag a window to a side, a corner or the top of the screen to snap it there, or press Super+Z for the layouts. Print Screen or Super+Shift+S takes a picture of any part of it." },
        { art: "keys", title: "Quick keys",
          body: "Super+. opens the emoji picker. Super+V shows what you copied before. Super+E opens Files, where you can drag things between windows and undo with Ctrl+Z." },
        { art: "safe", title: "Safe from the start",
          body: "A firewall blocks connections from outside, downloads are checked for viruses every week, and apps can't change the system's own files. Settings, Security shows all of it." },
        { art: "bar", title: "Your other system is still there",
          body: "If Windows is on this PC, click the power button at the bottom right and choose Restart into Windows. You can also pick it from your PC's boot menu." },
        { art: "logo", title: "That's it",
          body: "A note tells you when a new version of Sunholm is out, and you choose when to get it. If something's wrong, right-click the Sunholm mark, choose Report a problem and say what happened in a line." }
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

        Rectangle {
            anchors.fill: parent
            radius: Theme.cornerR(22)
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.sheetTop }
                GradientStop { position: 1; color: Theme.sheetBottom }
            }
            border.width: 1
            border.color: Theme.lit(0.28)
        }
        // the well the picture is in
        Rectangle {
            id: plate
            x: 14; y: 14
            width: (card.side ? Math.round(card.width * 0.54) : card.width) - 28
            height: (card.side ? card.height : Math.round(card.height * 0.42)) - 28
            radius: Theme.cornerR(14)
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.deepTop }
                GradientStop { position: 1; color: Theme.deepBottom }
            }
        }

        Image {
            source: "mark.png"
            mipmap: true
            visible: tour.cur.art === "logo"
            anchors.centerIn: plate
            width: 266
            height: 199
        }

        // a small desktop, with the part being talked about lit
        Item {
            id: mini
            visible: tour.cur.art !== "logo"
            readonly property string art: tour.cur.art
            width: Math.min(plate.width - 56, (plate.height - 40) / 0.6, 500)
            height: Math.round(width * 0.6)
            anchors.centerIn: plate
            readonly property color on: Theme.glow
            readonly property color off: Qt.rgba(1, 1, 1, 0.2)
            readonly property color glass: "#e60b2733"
            readonly property string picture: ({ safe: "shield-ok", screen: "display" })[art] || "keyboard"
            readonly property real bar: 30
            readonly property real line: height - bar       // where the line of light is
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0; color: "#04121b" }
                    GradientStop { position: 0.5; color: "#14506a" }
                    GradientStop { position: 0.51; color: "#06222f" }
                    GradientStop { position: 1; color: "#020d13" }
                }
            }
            Rectangle { x: parent.width * 0.72; y: parent.height * 0.5 - 24; width: 14; height: 14; radius: 7; color: "#eafcff" }
            // what's on the desktop, along the top
            Row {
                x: 16; y: 14; spacing: 8
                Repeater { model: 4; delegate: Rectangle { required property int index; width: 54; height: 16; radius: 5; color: mini.art === "strip" ? mini.on : mini.off } }
            }
            // a window: its name at the left, its buttons at the right
            Rectangle {
                visible: ["windows", "screen", "keys", "bar", "safe"].indexOf(mini.art) >= 0
                x: 64; y: 46; width: parent.width - 128; height: mini.line - 66
                radius: Theme.soft(9)
                color: mini.glass
                border.width: 1
                border.color: Theme.lit(0.35)
                Rectangle { x: 12; y: 9; width: 74; height: 7; radius: 3.5; color: mini.art === "windows" ? mini.on : mini.off }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 12; y: 8; spacing: 7
                    Repeater { model: 3; delegate: Rectangle { required property int index; width: 9; height: 9; radius: 4.5; color: mini.art === "windows" ? mini.on : mini.off } }
                }
                Icon {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 8
                    visible: mini.art !== "windows" && mini.art !== "bar"
                    facet: mini.picture
                    size: 84
                    ownInk: mini.on
                }
            }
            // Start and quick controls: a panel that stands on the line
            Rectangle {
                id: pane
                visible: mini.art === "start" || mini.art === "deck"
                readonly property bool start: mini.art === "start"
                x: start ? 12 : parent.width - width - 12
                y: start ? 26 : 66
                width: start ? parent.width * 0.62 : 170
                height: mini.line - y
                topLeftRadius: 12; topRightRadius: 12
                color: mini.glass
                border.width: 2
                border.color: mini.on
                Grid {
                    visible: pane.start
                    anchors.centerIn: parent
                    columns: 5; spacing: 12
                    Repeater { model: 15; delegate: Rectangle { required property int index; width: 34; height: 34; radius: Theme.soft(9); color: index === 0 ? mini.on : mini.off } }
                }
                Column {
                    visible: !pane.start
                    anchors.centerIn: parent
                    spacing: 14
                    Row { spacing: 8; Repeater { model: 3; delegate: Rectangle { required property int index; width: 40; height: 30; radius: Theme.soft(8); color: index === 0 ? mini.on : mini.off } } }
                    Repeater {
                        model: [0.7, 0.45]
                        delegate: Rectangle {
                            id: lev
                            required property real modelData
                            width: 136; height: 8; radius: 4; color: mini.off
                            Rectangle { width: parent.width * lev.modelData; height: 8; radius: 4; color: mini.on }
                        }
                    }
                }
            }
            // the games screen
            Item {
                visible: mini.art === "games"
                anchors.fill: parent
                Rectangle { anchors.fill: parent; color: "#8c020d13" }
                Row {
                    x: 22; anchors.verticalCenter: parent.verticalCenter; spacing: 12
                    Repeater { model: 4; delegate: Rectangle { required property int index; anchors.bottom: parent.bottom; width: (mini.width - 80) / 4; height: width * (index === 0 ? 1.5 : 1.25); radius: Theme.soft(9); color: index === 0 ? mini.on : mini.off } }
                }
            }
            // the taskbar
            Item {
                visible: mini.art !== "games"
                y: mini.line; width: parent.width; height: mini.bar
                Rectangle { anchors.fill: parent; color: "#03131b" }
                Rectangle { width: parent.width; height: 2; color: mini.on; visible: !pane.visible }
                Rectangle { visible: pane.visible; width: pane.x + 1; height: 2; color: mini.on }
                Rectangle { visible: pane.visible; x: pane.x + pane.width - 1; width: parent.width - x; height: 2; color: mini.on }
                FacetLogo { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 17; ink: mini.art === "start" ? mini.on : "#ffffff" }
                Row {
                    x: 48; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                    Repeater { model: 4; delegate: Rectangle { required property int index; width: 16; height: 16; radius: 5; color: mini.art === "bar" ? mini.on : mini.off } }
                }
                Rectangle { anchors.centerIn: parent; width: 54; height: 9; radius: 4.5; color: mini.art === "bar" ? "#ffffff" : mini.off }
                Rectangle { anchors.verticalCenter: parent.verticalCenter; x: parent.width - width - 14; width: 52; height: 7; radius: 3.5; color: mini.art === "deck" ? mini.on : mini.off }
            }
        }

        ColumnLayout {
            x: card.side ? plate.width + 52 : 32
            y: card.side ? 56 : plate.height + 38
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
                spacing: 6
                Repeater {
                    model: tour.pages.length
                    delegate: Rectangle {
                        required property int index
                        width: index === tour.page ? 24 : 8
                        height: 8
                        radius: 4
                        color: index === tour.page ? Theme.accentMid : Theme.over(0.2)
                        Behavior on width { NumberAnimation { duration: Theme.motionFast } }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                FButton {
                    text: tour.page === 0 ? "Look around" : (tour.page === tour.pages.length - 1 ? "Start using Sunholm" : "Next")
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
