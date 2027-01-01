import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io

// Alloy's sign-in screen, shared by the sign-in screen (/usr/share/vertex/greeter) and
// the lock screen (LockScreen.qml). 2.4: the taskbar, big: a band of glass under a metal rail
// across your picture, and the block of metal standing on it, with the time, the date and the
// weather, your name and the password. The Alloy mark is at the left end of the band, the
// keyboard, Windows and the power at the right.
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
    readonly property bool wide: width >= 1900 * s           // (a narrow or upright screen: the buttons go below the block)
    readonly property real mid: Math.max(560 * s, Math.min(height * 0.5, height - 560 * s))     // the middle of the block
    // the block: `blockW` across its shoulders, its sides lean out by `lean`
    readonly property real blockW: Math.min(760 * s, width * 0.80)
    readonly property real blockH: 830 * s
    readonly property real lean: Math.min(250 * s, (width - blockW) / 2)
    readonly property real blockY: mid - blockH / 2
    readonly property real bandH: 236 * s
    readonly property real bandY: blockY + blockH - bandH
    readonly property real fieldW: Math.min(620 * s, blockW * 0.94)
    readonly property real fieldY: blockY + 610 * s
    // 3.5: your picture is a block of its own, leaning on the other one. Where there's no room
    // for it (an upright or small screen, or the keyboard is open) it's on the plate by your name.
    readonly property bool hasFace: facePic.ok
    readonly property real faceW: Math.min(430 * s, (width - blockW) / 2 - lean - 42 * s)
    readonly property bool bigFace: hasFace && faceW >= 250 * s && keysH === 0
    readonly property real faceH: faceW * 600 / 430
    readonly property real faceLean: lean * faceH / blockH
    readonly property real faceX: (width - blockW) / 2 - lean - 26 * s - faceW
    readonly property bool markUp: !wide || (bigFace && faceX < 380 * s)      // no room for the mark on the band
    readonly property bool soft: GraphicsInfo.api === GraphicsInfo.Software
    readonly property color said: Theme.text
    readonly property color quiet: Theme.dim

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
    // the band of glass: your picture behind it, out of focus
    Item {
        id: band
        visible: view.main
        y: view.bandY - view.lift
        width: view.width
        height: view.bandH
        clip: true
        Loader {
            active: Theme.glass && !view.soft && view.main
            y: -band.y
            width: view.width
            height: view.height
            sourceComponent: MultiEffect { source: pic; blurEnabled: true; blur: 1; blurMax: 48; autoPaddingEnabled: false }
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.glassDeep }
                GradientStop { position: 1; color: Theme.glassDeep2 }
            }
        }
        Rectangle { width: parent.width; height: Math.max(3, 7 * view.s); gradient: Gradient { GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } } }
    }
    // the block
    Item {
        id: block
        visible: view.main
        x: (view.width - width) / 2
        y: view.blockY - view.lift
        width: view.blockW + 2 * view.lean
        height: view.blockH
        function shape(o) {
            var r = 26 * view.s, w = width, h = height, l = view.lean, d = Math.hypot(l, h), ux = l / d, uy = h / d;
            return "M" + (-o) + " " + h + "L" + (l - ux * r - o).toFixed(1) + " " + (uy * r - o).toFixed(1) + "Q" + (l - o) + " " + (-o) + " " + (l + r - o).toFixed(1) + " " + (-o)
                + "H" + (w - l - r + o).toFixed(1) + "Q" + (w - l + o) + " " + (-o) + " " + (w - l + ux * r + o).toFixed(1) + " " + (uy * r - o).toFixed(1) + "L" + (w + o) + " " + h + "Z";
        }
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: Qt.rgba(0.02, 0.05, 0.07, 0.032); PathSvg { path: block.shape(36 * view.s) } }
            ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: Qt.rgba(0.02, 0.05, 0.07, 0.032); PathSvg { path: block.shape(31 * view.s) } }
            ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: Qt.rgba(0.02, 0.05, 0.07, 0.032); PathSvg { path: block.shape(26 * view.s) } }
            ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: Qt.rgba(0.02, 0.05, 0.07, 0.032); PathSvg { path: block.shape(21 * view.s) } }
            ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: Qt.rgba(0.02, 0.05, 0.07, 0.032); PathSvg { path: block.shape(17 * view.s) } }
            ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: Qt.rgba(0.02, 0.05, 0.07, 0.032); PathSvg { path: block.shape(13 * view.s) } }
            ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: Qt.rgba(0.02, 0.05, 0.07, 0.032); PathSvg { path: block.shape(9 * view.s) } }
            ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: Qt.rgba(0.02, 0.05, 0.07, 0.032); PathSvg { path: block.shape(5 * view.s) } }
            ShapePath {
                strokeWidth: Math.max(1, 2 * view.s)
                strokeColor: Theme.light ? "#ffffff" : Theme.rail
                fillGradient: LinearGradient {
                    y1: 0
                    y2: block.height
                    GradientStop { position: 0; color: Theme.metalTop }
                    GradientStop { position: 1; color: Theme.metalBottom }
                }
                PathSvg { path: block.shape(0) }
            }
        }
        Grain { visible: !view.soft; anchors.fill: parent; slantLeft: view.lean; slantRight: -view.lean; strength: Theme.grain * 0.9; sheen: Theme.sheen * 0.7 }
    }

    Text {
        id: clock
        anchors.horizontalCenter: parent.horizontalCenter
        y: view.blockY - view.lift + 6 * view.s
        // 12-hour clock without AM/PM, as in the design ("3:48")
        text: (view.clock24 ? now.date.getHours() : (now.date.getHours() + 11) % 12 + 1) + ":" + ("0" + now.date.getMinutes()).slice(-2)
        color: view.said
        style: view.main ? Text.Normal : Text.Raised
        styleColor: Qt.rgba(1, 1, 1, 0.3)
        font.family: Theme.font
        font.weight: Font.Bold
        font.pixelSize: 250 * view.s
        font.features: { "tnum": 1 }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: clock.y + clock.height - 18 * view.s
        spacing: 20 * view.s
        Text {
            text: Qt.formatDate(now.date, "dddd, MMMM d")
            color: view.said
            font.family: Theme.font
            font.weight: Font.DemiBold
            font.pixelSize: 34 * view.s
        }
        Text {
            visible: view.main && view.weather !== null && view.blockW > 700 * view.s
            text: view.weather ? (view.weather.current.temp + "° in " + view.weather.place) : ""
            color: view.quiet
            font.family: Theme.font
            font.weight: Font.Medium
            font.pixelSize: 34 * view.s
        }
    }

    // 3.5: your picture, standing on the band
    Item {
        visible: view.main && view.bigFace
        x: view.faceX
        y: view.blockY + view.blockH - height - view.lift
        width: view.faceW + view.faceLean
        height: view.faceH
        Repeater {
            model: view.soft ? 0 : 7
            SlantBox {
                required property int index
                readonly property real o: (35 - 5 * index) * view.s
                x: -o
                y: -o
                width: parent.width + 2 * o
                height: parent.height + o
                slant: view.faceLean
                round: 26 * view.s
                loose: true
                feet: true
                metal: false
                color: Qt.rgba(0.02, 0.05, 0.07, 0.035)
            }
        }
        FacePic { id: facePic; anchors.fill: parent; slant: view.faceLean; round: 24 * view.s; feet: true; source: view.face; edge: Theme.light ? "#ffffff" : Theme.rail }
    }
    // 2.0: your initial on a plate, and your name beside it
    SlantBox {
        id: face
        visible: view.main && view.userName !== "" && !view.bigFace
        x: (view.width - view.fieldW) / 2
        y: view.fieldY - view.lift - height - 34 * view.s
        width: 128 * view.s
        height: 96 * view.s
        flatLeft: true
        loose: true
        round: 14 * view.s
        color: view.hasFace ? "transparent" : Theme.accentOnDark
        color2: view.hasFace ? color : Qt.darker(Theme.accentOnDark, 1.3)
        FacePic { anchors.fill: parent; anchors.rightMargin: 10 * view.s; visible: view.hasFace; round: 14 * view.s; source: view.hasFace && !view.bigFace ? view.face : "" }
        Text { visible: !view.hasFace; anchors.centerIn: parent; anchors.horizontalCenterOffset: -8 * view.s; text: view.userName.charAt(0).toUpperCase(); color: "#ffffff"; font.family: Theme.font; font.weight: Font.DemiBold; font.pixelSize: 52 * view.s }
    }
    // your name (click it to sign in as someone else, when there is someone else)
    Text {
        id: who
        visible: view.main
        x: view.bigFace ? card.x : face.x + 148 * view.s
        y: view.bigFace ? card.y - height - 18 * view.s : face.y + (face.height - height) / 2
        width: view.bigFace ? view.fieldW : view.fieldW - 148 * view.s
        elide: Text.ElideRight
        text: view.userName
        textFormat: Text.PlainText
        color: view.said
        font.family: Theme.font
        font.weight: Font.DemiBold
        font.pixelSize: (view.bigFace ? 62 : 46) * view.s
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
            SlantBox { x: -2 * view.s; y: -2 * view.s; width: parent.width + 4 * view.s; height: parent.height + 4 * view.s; flatLeft: true; loose: true; round: 15 * view.s; metal: false; color: Qt.rgba(0.02, 0.05, 0.07, 0.30) }
            SlantBox { anchors.fill: parent; flatLeft: true; loose: true; round: 14 * view.s; color: view.failed ? "#f6d9d4" : "#fafbfc" }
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
        x: card.x
        y: card.y + card.height + 18 * view.s
        width: view.fieldW
        wrapMode: Text.WordWrap
        text: view.busy ? view.busyText : view.message
        color: view.failed ? Theme.bad : view.quiet
        font.family: Theme.font
        font.pixelSize: 25 * view.s
    }

    // the left end of the band: the Alloy mark and version
    Row {
        visible: view.main && !view.keysOpen
        x: 60 * view.s
        y: !view.markUp ? band.y + (band.height - height) / 2 + 3 * view.s : 50 * view.s
        spacing: 18 * view.s
        FacetLogo {
            width: 58 * view.s
            height: 58 * view.s
            ink: !view.markUp ? Theme.plateText : Theme.text
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Alloy"
            color: !view.markUp ? Theme.plateText : Theme.text
            font.family: Theme.font
            font.weight: Font.DemiBold
            font.pixelSize: 34 * view.s
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: view.version + (view.desktopNote !== "" ? "  ·  " + view.desktopNote : "")
            color: view.desktopNote !== "" ? "#f0c33c" : !view.markUp ? Theme.plateDim : Theme.dim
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

    // the right end of the band: plates for the keyboard, Windows and the power
    component Plate: Item {
        id: pl
        property string text: ""
        property string facet: ""
        signal hit()
        width: plRow.implicitWidth + 84 * view.s
        height: 84 * view.s
        SlantBox {
            anchors.fill: parent
            color: plMouse.containsMouse ? Theme.accentOnDark : view.wide ? Qt.rgba(1, 1, 1, 0.12) : Theme.plateTop
            color2: plMouse.containsMouse ? Qt.darker(Theme.accentOnDark, 1.25) : view.wide ? color : Theme.plateBottom
            edge: view.wide && !plMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
        }
        Row {
            id: plRow
            anchors.centerIn: parent
            spacing: 14 * view.s
            Icon { anchors.verticalCenter: parent.verticalCenter; facet: pl.facet; size: 32 * view.s; ownInk: Theme.plateText }
            Text { visible: pl.text !== ""; anchors.verticalCenter: parent.verticalCenter; text: pl.text; color: Theme.plateText; font.family: Theme.font; font.pixelSize: 28 * view.s; font.weight: Font.DemiBold }
        }
        MouseArea { id: plMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pl.hit() }
    }
    property bool powerOpen: false
    Row {
        visible: view.main && !view.keysOpen
        anchors.right: parent.right
        anchors.rightMargin: 40 * view.s
        y: view.wide ? band.y + (band.height - height) / 2 + 3 * view.s : view.height - height - 34 * view.s
        layoutDirection: Qt.RightToLeft
        spacing: Theme.leanBy > 0 ? -30 * view.s : 8
        Plate { visible: view.showPower; facet: view.powerOpen ? "close" : "power"; onHit: view.powerOpen = !view.powerOpen }
        Plate { visible: view.powerOpen; facet: "power"; text: "Shut down"; onHit: { view.powerOpen = false; view.shutDown(); } }
        Plate { visible: view.powerOpen; facet: "restart"; text: "Restart"; onHit: { view.powerOpen = false; view.restart(); } }
        Plate { visible: !view.powerOpen; facet: "windows"; text: view.width < 2300 * view.s ? "Windows" : "Restart into Windows"; onHit: view.restartWindows() }
        Plate { visible: view.hasTouch && !view.powerOpen; facet: "keyboard"; onHit: view.keysOpen = true }
    }
}
