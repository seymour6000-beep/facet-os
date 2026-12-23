import QtQuick
import QtQuick.Shapes
import Quickshell

// Vertex 3.0: the sign-in screen's layout (Vertex 2 design,
// docs/v2/screens/01-signin.jpg), shared by the sign-in screen
// (/usr/share/vertex/greeter) and the lock screen (LockScreen.qml).
// Big clock with date and weather, the Prism card with your initial, name and
// password, the Vertex mark and version bottom-left, and network, power and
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

    function clear() { pw.text = ""; }
    function focusPassword() { pw.forceActiveFocus(); }

    readonly property real s: Math.max(0.5, height / 1440)

    Rectangle { anchors.fill: parent; color: Theme.ink }
    Image {
        anchors.fill: parent
        // 3.7.0: Northern Shore (was the Vertex 2 Ridgeline)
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
        y: 225 * view.s
        // 12-hour clock without AM/PM, as in the design ("3:48")
        text: (view.clock24 ? now.date.getHours() : (now.date.getHours() + 11) % 12 + 1) + ":" + ("0" + now.date.getMinutes()).slice(-2)
        color: "#f4f6ff"
        font.family: Theme.font
        font.weight: Font.Light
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
            color: "#e6ebff"
            font.family: Theme.font
            font.pixelSize: 31 * view.s
        }
    }

    // 3.2.0: holiday greeting under the date (Christmas, New Year)
    Text {
        visible: Theme.seasonGreeting !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        y: clock.y + clock.height + 56 * view.s
        text: Theme.seasonGreeting
        color: Theme.accentLight
        font.family: Theme.font
        font.weight: Font.DemiBold
        font.pixelSize: 26 * view.s
        font.letterSpacing: 1.5 * view.s
    }
    Seasonal {
        anchors.fill: parent
        season: Theme.season
        running: true
    }

    // 4.0: the card stands on a soft glow of your accent (4.1: a round glow pressed
    // flat, so it fades out all around; it used to end in a faint straight line)
    Shape {
        id: glow
        visible: view.main
        readonly property real r: card.width * 0.62
        width: r * 2
        height: r * 2
        x: card.x + card.width / 2 - r
        y: card.y + card.height - r
        transform: Scale { origin.x: glow.r; origin.y: glow.r; yScale: 0.17 }
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: glow.r; centerY: glow.r
                focalX: glow.r; focalY: glow.r
                centerRadius: glow.r
                GradientStop { position: 0.0; color: Theme.acc(0.22) }
                GradientStop { position: 0.45; color: Theme.acc2(0.09) }
                GradientStop { position: 0.8; color: Theme.acc2(0.015) }
                GradientStop { position: 1.0; color: Theme.acc2(0.0) }
            }
            PathPolyline { path: [Qt.point(0, 0), Qt.point(glow.r * 2, 0), Qt.point(glow.r * 2, glow.r * 2), Qt.point(0, glow.r * 2), Qt.point(0, 0)] }
        }
    }
    Prism {
        id: card
        visible: view.main
        width: 600 * view.s
        height: 320 * view.s
        anchors.horizontalCenter: parent.horizontalCenter
        y: 763 * view.s
        strong: true
        cut: 22 * view.s

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 40 * view.s
            spacing: 0

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 96 * view.s
                height: 96 * view.s
                Canvas {
                    anchors.fill: parent
                    onWidthChanged: requestPaint()
                        readonly property string accentKey: Theme.accentOverride + Theme.accentName + Theme.season
                        onAccentKeyChanged: requestPaint()
                    onPaint: {
                        var c = getContext("2d"), w = width, h = height, k = 18 * view.s;
                        c.reset();
                        var g = c.createLinearGradient(0, 0, w, h);
                        // 4.0: a cut crystal in your accent, lit from the top left
                        g.addColorStop(0, Theme.accent.toString());
                        g.addColorStop(1, Theme.accent2.toString());
                        c.fillStyle = g;
                        c.beginPath();
                        c.moveTo(k, 0); c.lineTo(w, 0); c.lineTo(w, h - k);
                        c.lineTo(w - k, h); c.lineTo(0, h); c.lineTo(0, k); c.closePath();
                        c.fill();
                        c.save(); c.clip();
                        c.fillStyle = "rgba(255,255,255,0.20)";
                        c.beginPath(); c.moveTo(0, 0); c.lineTo(w, 0); c.lineTo(w * 0.5, h * 0.42); c.lineTo(0, h * 0.62); c.closePath(); c.fill();
                        c.fillStyle = "rgba(6,10,26,0.26)";
                        c.beginPath(); c.moveTo(w, h * 0.30); c.lineTo(w, h); c.lineTo(w * 0.22, h); c.lineTo(w * 0.5, h * 0.42); c.closePath(); c.fill();
                        c.restore();
                    }
                }
                Text {
                    anchors.centerIn: parent
                    text: (view.userName || "?").charAt(0).toUpperCase()
                    color: "#f4f6ff"
                    font.family: Theme.font
                    font.weight: Font.DemiBold
                    font.pixelSize: 40 * view.s
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: view.canSwitchUser && !view.busy
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: { pw.text = ""; view.switchUser(); }
                }
            }
            Item { width: 1; height: 18 * view.s }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: view.userName
                color: "#f4f6ff"
                font.family: Theme.font
                font.weight: Font.DemiBold
                font.pixelSize: 30 * view.s
            }
            Item { width: 1; height: 26 * view.s }

            Rectangle {
                width: 500 * view.s
                height: 60 * view.s
                id: field
                color: Qt.rgba(1, 1, 1, 0.06)
                radius: Theme.cornerR(12, 4)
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
                border.width: pw.activeFocus || view.failed ? 1 : 0
                border.color: view.failed ? Theme.bad : Theme.edgeLit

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
                    color: Theme.faint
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
                    }
                    MouseArea {
                        id: goMouse
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { view.submit(pw.text); pw.text = ""; }
                    }
                }
            }
            Item { width: 1; height: 12 * view.s }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: view.busy ? view.busyText : view.message
                color: view.failed ? "#fca5a5" : Theme.dim
                font.family: Theme.font
                font.pixelSize: 17 * view.s
            }
        }
    }

    // bottom-left: the Vertex mark and version
    Row {
        visible: view.main
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 62 * view.s
        anchors.bottomMargin: 50 * view.s
        spacing: 14 * view.s
        FacetLogo {
            width: 38 * view.s
            height: 38 * view.s
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Vertex"
            color: "#f4f6ff"
            font.family: Theme.font
            font.weight: Font.DemiBold
            font.pixelSize: 24 * view.s
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: view.version + (view.desktopNote !== "" ? "  ·  " + view.desktopNote : "")
            color: view.desktopNote !== "" ? Theme.warn : Theme.faint
            font.family: Theme.font
            font.pixelSize: 19 * view.s
            MouseArea {
                anchors.fill: parent
                anchors.margins: -10
                onClicked: view.versionClicked()
            }
        }
    }

    // bottom-right: network, power, Restart into Windows
    Row {
        visible: view.main
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 60 * view.s
        anchors.bottomMargin: 50 * view.s
        spacing: 30 * view.s

        Icon {
            anchors.verticalCenter: parent.verticalCenter
            facet: "net-wired"
            size: 22 * view.s
            tint: Theme.dim
        }
        Item {
            visible: view.showPower
            width: 24 * view.s
            height: 24 * view.s
            anchors.verticalCenter: parent.verticalCenter
            Icon { anchors.centerIn: parent; facet: "power"; size: 22 * view.s; tint: Theme.dim }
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
                Icon { facet: "windows"; size: 20 * view.s; tint: Theme.dim; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    text: "Restart into Windows"
                    color: wma.containsMouse ? Theme.text : Theme.dim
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
