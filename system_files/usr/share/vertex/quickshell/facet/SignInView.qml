import QtQuick
import Quickshell
import Quickshell.Io

// Alloy's sign-in screen, shared by the sign-in screen (/usr/share/vertex/greeter) and
// the lock screen (LockScreen.qml). A dark sheet from the left, like Start's: the time,
// the date and the weather at the top, your name and password under them, the Alloy mark
// at the bottom. The rest is your picture, with the power plates at the bottom right.
Item {
    id: view

    property string userName: ""
    property bool busy: false
    property string busyText: "Signing in…"
    property bool failed: false
    property string message: ""
    property string version: ""
    property var weather: null            // facet-weather "now" result, or null
    property bool main: true              // the screen with the card and buttons
    property string desktopNote: ""       // e.g. "on KDE" (sign-in screen only)
    property bool showPower: true
    property bool canSwitchUser: false
    property bool clock24: false          // 3.5.0: the lock screen follows Settings

    signal submit(string password)
    signal switchUser()
    signal versionClicked()
    signal shutDown()
    signal restart()
    signal restartWindows()

    // 6.3: the on-screen keyboard. It opens by itself on a tablet without its keyboard, and with
    // the button at the bottom on any touch screen. It types straight into the box below.
    property bool hasTouch: false
    property bool needsKeys: false
    property bool keysOpen: false
    onNeedsKeysChanged: keysOpen = needsKeys
    readonly property real keysH: keysOpen && main ? Math.max(220, Math.min(380, height * (height > width ? 0.3 : 0.42))) : 0
    readonly property real lift: Math.max(0, fieldY + 150 * s - (height - keysH))
    Process {
        running: true
        command: ["/usr/libexec/facet/tablet.py", "look"]
        stdout: StdioCollector { onStreamFinished: { try { var r = JSON.parse(this.text); view.hasTouch = r.touch; view.needsKeys = r.keys; } catch (e) {} } }
    }
    function clear() { pw.text = ""; }
    function focusPassword() { pw.forceActiveFocus(); }

    readonly property real s: Math.max(0.5, height / 1440)
    readonly property bool wide: width >= 1500 * s          // (a narrow or upright screen: the sheet covers it)
    readonly property real sheetW: wide ? 1280 * s : width
    readonly property real lean: wide ? 400 * s : 0          // how far the sheet's edge leans over its height
    readonly property real pad: Math.min(120 * s, width * 0.08)
    readonly property real fieldY: 900 * s
    readonly property real fieldW: Math.min(620 * s, width - 2 * pad)
    readonly property color said: main ? Theme.plateText : Theme.text
    readonly property color quiet: main ? Theme.plateDim : Theme.dim

    Rectangle { anchors.fill: parent; color: Theme.metalMid }
    Image {
        id: pic
        width: parent.width
        height: parent.height
        source: Theme.wallpaperFile(Theme.signInWallpaper, view.width, view.height)
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(view.width, view.height)
        asynchronous: true
        smooth: true
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motionSlow; easing.type: Easing.OutCubic } }
    }

    SystemClock { id: now; precision: SystemClock.Minutes }
    // a soft shadow, the edge in your accent, then the sheet itself
    Repeater {
        model: view.main && view.wide ? 7 : 0
        SlantBox {
            required property int index
            width: view.sheetW + (62 + index * 9) * view.s
            height: view.height
            slant: view.lean
            flatLeft: true
            color: Qt.rgba(0.04, 0.07, 0.09, 0.05)
        }
    }
    SlantBox {
        visible: view.main && view.wide
        width: view.sheetW + 58 * view.s
        height: view.height
        slant: view.lean
        flatLeft: true
        color: Theme.accent                 // 2.0: a blade in your accent, like the one in the background
        color2: Qt.darker(Theme.accent, 1.45)
    }
    SlantBox {
        visible: view.main
        width: view.sheetW
        height: view.height
        slant: view.lean
        flatLeft: true
        flatRight: !view.wide
        color: Theme.plateTop
        color2: Theme.plateBottom
    }

    Text {
        id: clock
        x: view.pad - 6 * view.s
        y: 170 * view.s
        opacity: view.lift > 60 * view.s ? 0 : 1
        // 12-hour clock without AM/PM, as in the design ("3:48")
        text: (view.clock24 ? now.date.getHours() : (now.date.getHours() + 11) % 12 + 1) + ":" + ("0" + now.date.getMinutes()).slice(-2)
        color: view.said
        font.family: Theme.font
        font.weight: Font.Bold
        font.pixelSize: 250 * view.s
    }
    Column {
        x: view.pad
        y: clock.y + clock.height - 4 * view.s
        opacity: clock.opacity
        spacing: 6 * view.s
        Text {
            text: Qt.formatDate(now.date, "dddd, MMMM d")
            color: view.said
            font.family: Theme.font
            font.weight: Font.DemiBold
            font.pixelSize: 40 * view.s
        }
        Text {
            visible: view.weather !== null
            text: view.weather ? (view.weather.current.temp + "° in " + view.weather.place) : ""
            color: view.quiet
            font.family: Theme.font
            font.pixelSize: 30 * view.s
        }
    }

    // 2.0: your initial on a plate, and your name beside it
    SlantBox {
        id: face
        visible: view.main && view.userName !== ""
        x: view.pad
        y: view.fieldY - view.lift - height - 30 * view.s
        width: 128 * view.s
        height: 96 * view.s
        flatLeft: true
        loose: true
        round: 14 * view.s
        color: Theme.accent
        color2: Qt.darker(Theme.accent, 1.3)
        Text { anchors.centerIn: parent; anchors.horizontalCenterOffset: -8 * view.s; text: view.userName.charAt(0).toUpperCase(); color: "#ffffff"; font.family: Theme.font; font.weight: Font.DemiBold; font.pixelSize: 52 * view.s }
    }
    // your name (click it to sign in as someone else, when there is someone else)
    Text {
        id: who
        visible: view.main
        x: view.pad + 148 * view.s
        y: face.y + (face.height - height) / 2
        width: view.fieldW - 148 * view.s
        elide: Text.ElideRight
        text: view.userName
        textFormat: Text.PlainText
        color: view.said
        font.family: Theme.font
        font.weight: Font.DemiBold
        font.pixelSize: 46 * view.s
        MouseArea {
            anchors.fill: parent
            anchors.margins: -12
            enabled: view.canSwitchUser && !view.busy
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: { pw.text = ""; view.switchUser(); }
        }
    }
    Item {
        id: card
        visible: view.main
        x: view.pad
        y: view.fieldY - view.lift
        width: view.fieldW
        height: 76 * view.s
        Item {
            id: field
            anchors.fill: parent
            SlantBox { anchors.fill: parent; flatLeft: true; loose: true; round: 14 * view.s; color: view.failed ? "#f6d9d4" : "#f4f6f7" }
            // a wrong password gives the field a small shake
            transform: Translate { id: nudge }
            SequentialAnimation {
                id: shake
                NumberAnimation { target: nudge; property: "x"; to: -9 * view.s; duration: 45 }
                NumberAnimation { target: nudge; property: "x"; to: 8 * view.s; duration: 70 }
                NumberAnimation { target: nudge; property: "x"; to: -5 * view.s; duration: 60 }
                NumberAnimation { target: nudge; property: "x"; to: 0; duration: 60 }
            }
            Connections {
                target: view
                function onFailedChanged() { if (view.failed && !Theme.reduceMotion) shake.restart(); }
            }
            TextInput {
                id: pw
                anchors.left: parent.left
                anchors.right: eye.left
                anchors.leftMargin: 22 * view.s
                anchors.rightMargin: 12 * view.s
                anchors.verticalCenter: parent.verticalCenter
                echoMode: eyeMouse.pressed ? TextInput.Normal : TextInput.Password
                passwordCharacter: "•"
                color: "#1b2227"
                font.family: Theme.font
                font.pixelSize: 26 * view.s
                font.letterSpacing: 6 * view.s
                focus: view.main
                enabled: !view.busy
                onAccepted: { view.submit(text); text = ""; }
                Component.onCompleted: if (view.main) forceActiveFocus()
            }
            Text {
                anchors.left: pw.left
                anchors.verticalCenter: parent.verticalCenter
                visible: pw.text === "" && !view.busy
                text: "Password"
                color: "#56646c"
                font.family: Theme.font
                font.pixelSize: 25 * view.s
            }
            // hold to see what you typed
            Item {
                id: eye
                anchors.right: go.left
                anchors.rightMargin: 10 * view.s
                anchors.verticalCenter: parent.verticalCenter
                width: 32 * view.s
                height: 44 * view.s
                visible: pw.text !== ""
                Icon {
                    anchors.centerIn: parent
                    facet: eyeMouse.pressed ? "eye" : "eye-off"
                    size: 20 * view.s
                    tint: eyeMouse.containsMouse ? "#1b2227" : "#56646c"
                }
                MouseArea {
                    id: eyeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                }
            }
            SlantBox {
                id: go
                width: 116 * view.s
                height: parent.height
                anchors.right: parent.right
                round: 14 * view.s
                color: goMouse.pressed ? Qt.darker(Theme.accentMid, 1.2) : goMouse.containsMouse ? Qt.lighter(Theme.accentMid, 1.12) : Theme.accentMid
                opacity: view.busy ? 0.5 : 1
                Icon {
                    anchors.centerIn: parent
                    facet: "chevron-right"
                    size: 26 * view.s
                    tint: "#ffffff"
                }
                MouseArea {
                    id: goMouse
                    hoverEnabled: true
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { view.submit(pw.text); pw.text = ""; }
                }
            }
        }
    }
    Text {
        visible: view.main
        x: view.pad
        y: card.y + card.height + 20 * view.s
        width: view.fieldW
        wrapMode: Text.WordWrap
        text: view.busy ? view.busyText : view.message
        color: view.failed ? "#ffb4a6" : view.quiet
        font.family: Theme.font
        font.pixelSize: 25 * view.s
    }

    // bottom-left: the Alloy mark and version
    Row {
        visible: view.main && !view.keysOpen
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: view.pad
        anchors.bottomMargin: 60 * view.s
        spacing: 14 * view.s
        FacetLogo {
            width: 38 * view.s
            height: 38 * view.s
            ink: view.said
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Alloy"
            color: view.said
            font.family: Theme.font
            font.weight: Font.DemiBold
            font.pixelSize: 24 * view.s
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: view.version + (view.desktopNote !== "" ? "  ·  " + view.desktopNote : "")
            color: view.desktopNote !== "" ? "#f0c33c" : view.quiet
            font.family: Theme.font
            font.pixelSize: 19 * view.s
            MouseArea {
                anchors.fill: parent
                anchors.margins: -10
                onClicked: view.versionClicked()
            }
        }
    }

    // 6.3: the on-screen keyboard
    Rectangle {
        visible: view.keysH > 0
        anchors.bottom: parent.bottom
        width: parent.width
        height: view.keysH
        color: Theme.solid
        Osk {
            anchors.fill: parent
            anchors.margins: 6
            full: false
            onTyped: t => { if (!view.busy) pw.insert(pw.cursorPosition, t); }
            onPressed: (mods, code) => {
                if (view.busy) return;
                if (code === 14) { if (pw.cursorPosition > 0) pw.remove(pw.cursorPosition - 1, pw.cursorPosition); }
                else if (code === 28) pw.accepted();
            }
            onClosed: view.keysOpen = false
        }
    }

    // bottom right, on the picture: plates for the keyboard, Windows and the power
    component Plate: Item {
        id: pl
        property string text: ""
        property string facet: ""
        signal hit()
        width: plRow.implicitWidth + 84 * view.s
        height: 64 * view.s
        SlantBox {
            anchors.fill: parent
            color: plMouse.containsMouse ? Theme.accentMid : Theme.plateTop
            color2: plMouse.containsMouse ? Theme.accentMid : Theme.plateBottom
        }
        Row {
            id: plRow
            anchors.centerIn: parent
            spacing: 14 * view.s
            Icon { anchors.verticalCenter: parent.verticalCenter; facet: pl.facet; size: 26 * view.s; ownInk: Theme.plateText }
            Text { visible: pl.text !== ""; anchors.verticalCenter: parent.verticalCenter; text: pl.text; color: Theme.plateText; font.family: Theme.font; font.pixelSize: 24 * view.s; font.weight: Font.DemiBold }
        }
        MouseArea { id: plMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pl.hit() }
    }
    property bool powerOpen: false
    Flow {
        visible: view.main && !view.keysOpen
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: view.wide ? 48 * view.s : view.pad
        anchors.bottomMargin: view.wide ? 48 * view.s : 130 * view.s
        layoutDirection: Qt.RightToLeft
        width: view.wide ? view.width - view.sheetW : view.width - 2 * view.pad
        spacing: -26 * view.s
        Plate { visible: view.showPower; facet: view.powerOpen ? "close" : "power"; onHit: view.powerOpen = !view.powerOpen }
        Plate { visible: view.powerOpen; facet: "power"; text: "Shut down"; onHit: { view.powerOpen = false; view.shutDown(); } }
        Plate { visible: view.powerOpen; facet: "restart"; text: "Restart"; onHit: { view.powerOpen = false; view.restart(); } }
        Plate { visible: !view.powerOpen; facet: "windows"; text: "Restart into Windows"; onHit: view.restartWindows() }
        Plate { visible: view.hasTouch && !view.powerOpen; facet: "keyboard"; onHit: view.keysOpen = true }
    }
}
