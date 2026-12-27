import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io

// Alloy 5.0 "Halo": the sign-in screen's layout, shared by the sign-in screen
// (/usr/share/vertex/greeter) and the lock screen (LockScreen.qml).
// Big clock with date and weather, your name, the password in the line of light, the Alloy mark and version bottom-left, and network, power and
// "Restart into Windows" bottom-right.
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
    readonly property real lift: Math.max(0, halo.restY + 70 * s - (height - keysH))
    Process {
        running: true
        command: ["/usr/libexec/facet/tablet.py", "look"]
        stdout: StdioCollector { onStreamFinished: { try { var r = JSON.parse(this.text); view.hasTouch = r.touch; view.needsKeys = r.keys; } catch (e) {} } }
    }
    function clear() { pw.text = ""; }
    function focusPassword() { pw.forceActiveFocus(); }

    readonly property real s: Math.max(0.5, height / 1440)
    // Alloy: the dark ends of the strip, when the screen is wide enough for them
    readonly property bool ends: main && width >= 1500 * s
    readonly property color endText: ends ? Theme.plateText : Theme.text
    readonly property color endDim: ends ? Theme.plateDim : Theme.dim

    Rectangle { anchors.fill: parent; color: Theme.light ? "#c9ced2" : "#1d252a" }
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
    Text {
        id: clock
        anchors.horizontalCenter: parent.horizontalCenter
        y: 250 * view.s - Math.min(view.lift, 190 * view.s)
        opacity: view.lift > 330 * view.s ? 0 : 1
        // 12-hour clock without AM/PM, as in the design ("3:48")
        text: (view.clock24 ? now.date.getHours() : (now.date.getHours() + 11) % 12 + 1) + ":" + ("0" + now.date.getMinutes()).slice(-2)
        color: Theme.text
        font.family: Theme.font
        font.weight: Font.ExtraLight
        font.pixelSize: 222 * view.s
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: clock.y + clock.height + 6 * view.s
        spacing: 10 * view.s
        Text {
            text: Qt.formatDate(now.date, "dddd, MMMM d")
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 31 * view.s
        }
        Text {
            visible: view.weather !== null
            text: "·"
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 31 * view.s
        }
        Text {
            visible: view.weather !== null
            text: view.weather ? (view.weather.current.temp + "° " + view.weather.place) : ""
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 31 * view.s
        }
    }

    // Alloy: the taskbar's cut metal, made tall: dark ends, your name and password in the middle
    Item {
        id: halo
        readonly property real restY: Math.round(1240 * view.s)
        readonly property real lineY: Math.round(restY - view.lift)
        readonly property real w: Math.round(Math.min(1000 * view.s, view.width - 60 * view.s))
        readonly property real h: Math.round(104 * view.s)
        readonly property real l: Math.round((view.width - w) / 2)
        anchors.fill: parent
        BarCut {
            visible: view.main
            readonly property real tall: Math.round(468 * view.s)
            y: Math.round(view.height - tall - view.lift)
            width: view.width
            height: tall
            // (a narrow or upright screen has no room for the dark ends)
            readonly property real side: Math.max(0, halo.l - 60 * view.s)
            leftEnd: !view.ends ? -20 : Math.min(1000 * view.s, side)
            rightStart: !view.ends ? width + slant + 20 : width - Math.min(740 * view.s, side)
        }
    }
    // your name (click it to sign in as someone else, when there is someone else)
    Text {
        visible: view.main
        anchors.horizontalCenter: parent.horizontalCenter
        y: halo.lineY - halo.h - 62 * view.s
        text: view.userName
        color: Theme.text
        font.family: Theme.font
        font.weight: Font.DemiBold
        font.pixelSize: 32 * view.s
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
        x: halo.l
        y: halo.lineY - halo.h
        width: halo.w
        height: halo.h
        Rectangle {
            anchors.centerIn: parent
            width: parent.width - 36 * view.s
            height: 60 * view.s
            id: field
            color: Theme.light ? "#ffffff" : Qt.rgba(1, 1, 1, 0.08)
            radius: 4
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
            border.width: view.failed ? 2 : 1
            border.color: view.failed ? Theme.bad : Theme.over(0.35)

            TextInput {
                id: pw
                anchors.left: parent.left
                anchors.right: eye.left
                anchors.leftMargin: 22 * view.s
                anchors.rightMargin: 12 * view.s
                anchors.verticalCenter: parent.verticalCenter
                echoMode: eyeMouse.pressed ? TextInput.Normal : TextInput.Password
                passwordCharacter: "•"
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 22 * view.s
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
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 20 * view.s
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
                    tint: eyeMouse.containsMouse ? Theme.text : Theme.dim
                }
                MouseArea {
                    id: eyeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                }
            }
            Rectangle {
                id: go
                radius: Theme.cornerR(9, 3)
                scale: goMouse.pressed ? 0.94 : 1
                Behavior on scale { NumberAnimation { duration: 90 } }
                anchors.right: parent.right
                anchors.rightMargin: 10 * view.s
                anchors.verticalCenter: parent.verticalCenter
                width: 44 * view.s
                height: 44 * view.s
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Theme.accent }
                    GradientStop { position: 1; color: Theme.accent2 }
                }
                opacity: view.busy ? 0.5 : 1
                Icon {
                    anchors.centerIn: parent
                    facet: "chevron-right"
                    size: 20 * view.s
                    tint: Theme.plateText
                }
                MouseArea {
                    id: goMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { view.submit(pw.text); pw.text = ""; }
                }
            }
        }
    }
    Text {
        visible: view.main
        anchors.horizontalCenter: parent.horizontalCenter
        y: halo.lineY + 26 * view.s
        text: view.busy ? view.busyText : view.message
        color: view.failed ? Theme.bad : Theme.dim
        font.family: Theme.font
        font.pixelSize: 18 * view.s
    }

    // bottom-left: the Alloy mark and version
    Row {
        visible: view.main && !view.keysOpen
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 62 * view.s
        anchors.bottomMargin: 50 * view.s
        spacing: 14 * view.s
        FacetLogo {
            width: 38 * view.s
            height: 38 * view.s
            ink: view.endText
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Alloy"
            color: view.endText
            font.family: Theme.font
            font.weight: Font.DemiBold
            font.pixelSize: 24 * view.s
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: view.version + (view.desktopNote !== "" ? "  ·  " + view.desktopNote : "")
            color: view.desktopNote !== "" ? "#f0c33c" : view.endDim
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
        HaloLine { y: 0; width: parent.width }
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

    // bottom-right: network, power, Restart into Windows
    Row {
        visible: view.main && !view.keysOpen
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 60 * view.s
        anchors.bottomMargin: 50 * view.s
        spacing: 30 * view.s

        Icon {
            anchors.verticalCenter: parent.verticalCenter
            facet: "net-wired"
            size: 22 * view.s
            tint: view.endDim
        }
        Item {
            visible: view.hasTouch
            width: 24 * view.s
            height: 24 * view.s
            anchors.verticalCenter: parent.verticalCenter
            Icon { anchors.centerIn: parent; facet: "keyboard"; size: 22 * view.s; tint: view.endDim }
            MouseArea { anchors.fill: parent; anchors.margins: -14; onClicked: view.keysOpen = true }
        }
        Item {
            visible: view.showPower
            width: 24 * view.s
            height: 24 * view.s
            anchors.verticalCenter: parent.verticalCenter
            Icon { anchors.centerIn: parent; facet: "power"; size: 22 * view.s; tint: view.endDim }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -10
                cursorShape: Qt.PointingHandCursor
                onClicked: powerMenu.visible = !powerMenu.visible
            }
            Prism {
                id: powerMenu
                visible: false
                strong: true
                cut: 10 * view.s
                width: 220 * view.s
                height: 112 * view.s
                anchors.bottom: parent.top
                anchors.bottomMargin: 18 * view.s
                anchors.right: parent.right
                Column {
                    anchors.fill: parent
                    anchors.margins: 8 * view.s
                    Repeater {
                        model: [["Shut down", "power"], ["Restart", "restart"]]
                        delegate: Rectangle {
                            required property var modelData
                            width: parent.width
                            height: 48 * view.s
                            color: ma.containsMouse ? Theme.hover : "transparent"
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                x: 14 * view.s
                                spacing: 12 * view.s
                                Icon { facet: modelData[1]; size: 18 * view.s; anchors.verticalCenter: parent.verticalCenter }
                                Text { text: modelData[0]; color: Theme.text; font.family: Theme.font; font.pixelSize: 18 * view.s; anchors.verticalCenter: parent.verticalCenter }
                            }
                            MouseArea {
                                id: ma
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: { powerMenu.visible = false; if (modelData[1] === "power") view.shutDown(); else view.restart(); }
                            }
                        }
                    }
                }
            }
        }
        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: wrow.width
            height: wrow.height
            Row {
                id: wrow
                spacing: 10 * view.s
                Icon { facet: "windows"; size: 20 * view.s; tint: view.endDim; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    text: "Restart into Windows"
                    color: wma.containsMouse ? view.endText : view.endDim
                    font.family: Theme.font
                    font.pixelSize: 19 * view.s
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
            MouseArea {
                id: wma
                anchors.fill: parent
                anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: view.restartWindows()
            }
        }
    }
}
