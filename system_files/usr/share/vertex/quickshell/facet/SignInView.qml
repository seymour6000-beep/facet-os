import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io

// Aphelion's sign-in screen, shared by the sign-in screen (/usr/share/vertex/greeter) and the
// lock screen (LockScreen.qml). The time is in the sky. The line of light lies on the horizon and
// curves up over you: your picture, your name and the password. The mark is at the bottom left,
// the keyboard, Windows and the power at the right.
Item {
    id: view

    property string userName: ""
    property string face: ""              // 3.5: your picture (a file:// address), or nothing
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
    readonly property real lift: Math.max(0, fieldY + 160 * s - (height - keysH))
    Process {
        running: true
        command: ["/usr/libexec/facet/tablet.py", "look"]
        stdout: StdioCollector { onStreamFinished: { try { var r = JSON.parse(this.text); view.hasTouch = r.touch; view.needsKeys = r.keys; } catch (e) {} } }
    }
    function clear() { pw.text = ""; }
    function focusPassword() { pw.forceActiveFocus(); }

    readonly property real s: Math.max(0.42, Math.min(height / 1440, width / (width < height ? 900 : 1500)))
    readonly property bool wide: width >= 1900 * s           // (a narrow or upright screen: shorter words)
    readonly property real lineY: Math.min(height * 0.555, height - 560 * s)      // Far Sun's horizon
    readonly property real fieldW: Math.min(560 * s, width * 0.84)
    readonly property real fieldY: lineY + 238 * s
    readonly property bool hasFace: facePic.ok
    readonly property real faceD: 184 * s
    readonly property real archW: 560 * s
    readonly property real archH: 136 * s
    // Over Far Sun the water shows. Over any other picture it's dark glass, like the taskbar.
    readonly property bool sea: Theme.signInWallpaper === "farsun"
    readonly property bool soft: GraphicsInfo.api === GraphicsInfo.Software
    readonly property color said: Theme.plateText
    readonly property color quiet: Theme.plateDim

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

    // over any picture but our own: a little darker, so the time can always be read
    Rectangle {
        visible: !view.sea
        width: parent.width
        height: view.main ? view.lineY : parent.height
        gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0.02, 0.05, 0.07, 0.62) } GradientStop { position: 1; color: Qt.rgba(0.02, 0.05, 0.07, 0.44) } }
    }

    SystemClock { id: now; precision: SystemClock.Minutes }
    // what's under the line
    Item {
        id: under
        visible: view.main
        y: view.lineY - view.lift
        width: view.width
        height: view.height - y
        Item {
            anchors.fill: parent
            clip: true
            Loader {
                active: !view.sea && Theme.glass && !view.soft && view.main
                y: -under.y
                width: view.width
                height: view.height
                sourceComponent: MultiEffect { source: pic; blurEnabled: true; blur: 1; blurMax: 48; autoPaddingEnabled: false }
            }
        }
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                strokeColor: "transparent"
                fillGradient: LinearGradient {
                    y1: -view.archH
                    y2: under.height
                    GradientStop { position: 0; color: view.sea ? Qt.rgba(0.01, 0.05, 0.075, 0.42) : Theme.glassDeep }
                    GradientStop { position: 1; color: view.sea ? Qt.rgba(0.01, 0.04, 0.06, 0.50) : Theme.glassDeep2 }
                }
                PathSvg { path: "M0 0" + light.over(0, false) + "L" + under.width + " " + under.height + "L0 " + under.height + "Z" }
            }
        }
        LightLine {
            id: light
            width: parent.width
            x0: (view.width - view.archW) / 2
            x1: (view.width + view.archW) / 2
            slope: 168 * view.s
            rise: view.archH
        }
    }

    // the time and the day, in the sky
    Item {
        id: sky
        width: parent.width
        height: view.main ? view.lineY - view.archH : view.height
        y: -view.lift
        readonly property color ink: Theme.plateText
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: (parent.height - height) / 2
            spacing: -14 * view.s
            Text {
                id: clock
                anchors.horizontalCenter: parent.horizontalCenter
                // 12-hour clock without AM/PM, as in the design ("3:48")
                text: (view.clock24 ? now.date.getHours() : (now.date.getHours() + 11) % 12 + 1) + ":" + ("0" + now.date.getMinutes()).slice(-2)
                color: sky.ink
                font.family: Theme.font
                font.weight: Font.Light
                font.pixelSize: 264 * view.s
                font.letterSpacing: -4 * view.s
                renderType: Text.CurveRendering          // (big letters come out rough otherwise)
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, view.width * 0.92)
                elide: Text.ElideRight
                text: Qt.formatDate(now.date, "dddd, MMMM d") + (view.main && view.weather ? ", " + view.weather.current.temp + "° in " + view.weather.place : "")
                textFormat: Text.PlainText
                color: sky.ink
                font.family: Theme.font
                font.weight: Font.Medium
                font.pixelSize: 38 * view.s
            }
        }
    }

    // your picture, or your initial, in the curve of the line
    Item {
        id: face
        visible: view.main && view.userName !== ""
        x: (view.width - width) / 2
        y: view.lineY - view.lift - view.archH + 30 * view.s
        width: view.faceD
        height: view.faceD
        Rectangle {
            visible: !view.hasFace
            anchors.fill: parent
            radius: width / 2
            gradient: Gradient { GradientStop { position: 0; color: Theme.glow } GradientStop { position: 1; color: Theme.accentMid } }
            Text { anchors.centerIn: parent; text: view.userName.charAt(0).toUpperCase(); color: "#04202c"; font.family: Theme.font; font.weight: Font.DemiBold; font.pixelSize: 84 * view.s }
        }
        FacePic { id: facePic; anchors.fill: parent; circle: true; source: view.face; edge: Theme.glows(0.75) }
    }
    // your name (click it to sign in as someone else, when there is someone else)
    Text {
        id: who
        visible: view.main
        x: card.x
        y: view.lineY - view.lift + 128 * view.s + (80 * view.s - height) / 2
        width: view.fieldW
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: view.userName
        textFormat: Text.PlainText
        color: view.said
        font.family: Theme.font
        font.weight: Font.DemiBold
        font.pixelSize: 52 * view.s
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
        x: (view.width - width) / 2
        y: view.fieldY - view.lift
        width: view.fieldW
        height: 76 * view.s
        Item {
            id: field
            anchors.fill: parent
            SlantBox { anchors.fill: parent; loose: true; round: 16 * view.s; metal: false; color: Qt.rgba(0.01, 0.05, 0.075, 0.72); edge: view.failed ? Theme.bad : Theme.glows(pw.activeFocus ? 0.55 : 0.28) }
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
                color: Theme.plateText
                selectionColor: Theme.accent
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
                color: Theme.plateDim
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
                    tint: eyeMouse.containsMouse ? Theme.plateText : Theme.plateDim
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
                width: 60 * view.s
                height: 60 * view.s
                anchors.right: parent.right
                anchors.rightMargin: 8 * view.s
                anchors.verticalCenter: parent.verticalCenter
                round: 12 * view.s
                color: goMouse.pressed ? Theme.accentMid : goMouse.containsMouse ? Theme.glow : Qt.lighter(Theme.accentMid, 1.1)
                opacity: view.busy ? 0.5 : 1
                Icon {
                    anchors.centerIn: parent
                    facet: "chevron-right"
                    size: 26 * view.s
                    tint: "#04202c"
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
        x: card.x
        y: card.y + card.height + 18 * view.s
        width: view.fieldW
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: view.busy ? view.busyText : view.message
        color: view.failed ? Theme.bad : view.quiet
        font.family: Theme.font
        font.pixelSize: 25 * view.s
    }

    // bottom left: the mark and version
    Row {
        visible: view.main && !view.keysOpen
        x: 64 * view.s
        y: view.height - 84 * view.s - height / 2
        spacing: 18 * view.s
        FacetLogo {
            width: 84 * view.s
            height: 84 * view.s
            colored: true
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Aphelion"
            color: Theme.plateText
            font.family: Theme.font
            font.weight: Font.DemiBold
            font.pixelSize: 34 * view.s
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: view.version + (view.desktopNote !== "" ? "  " + view.desktopNote : "")
            color: view.desktopNote !== "" ? "#f0c33c" : Theme.plateDim
            font.family: Theme.font
            font.pixelSize: 24 * view.s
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

    // bottom right: the keyboard, Windows and the power
    component Plate: Item {
        id: pl
        property string text: ""
        property string facet: ""
        signal hit()
        width: plRow.implicitWidth + 44 * view.s
        height: 76 * view.s
        SlantBox { anchors.fill: parent; round: 14 * view.s; metal: false; color: plMouse.pressed ? Theme.glows(0.28) : plMouse.containsMouse ? Theme.glows(0.18) : Theme.glows(0.0) }
        Row {
            id: plRow
            anchors.centerIn: parent
            spacing: 14 * view.s
            Icon { anchors.verticalCenter: parent.verticalCenter; facet: pl.facet; size: 30 * view.s; ownInk: Theme.plateText }
            Text { visible: pl.text !== ""; anchors.verticalCenter: parent.verticalCenter; text: pl.text; color: Theme.plateText; font.family: Theme.font; font.pixelSize: 27 * view.s; font.weight: Font.Medium }
        }
        MouseArea { id: plMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pl.hit() }
    }
    property bool powerOpen: false
    Row {
        visible: view.main && !view.keysOpen
        anchors.right: parent.right
        anchors.rightMargin: 44 * view.s
        y: view.height - 84 * view.s - height / 2
        layoutDirection: Qt.RightToLeft
        spacing: 8 * view.s
        Plate { visible: view.showPower; facet: view.powerOpen ? "close" : "power"; onHit: view.powerOpen = !view.powerOpen }
        Plate { visible: view.powerOpen; facet: "power"; text: "Shut down"; onHit: { view.powerOpen = false; view.shutDown(); } }
        Plate { visible: view.powerOpen; facet: "restart"; text: "Restart"; onHit: { view.powerOpen = false; view.restart(); } }
        Plate { visible: !view.powerOpen; facet: "windows"; text: view.wide ? "Restart into Windows" : "Windows"; onHit: view.restartWindows() }
        Plate { visible: view.hasTouch && !view.powerOpen; facet: "keyboard"; onHit: view.keysOpen = true }
    }
}
