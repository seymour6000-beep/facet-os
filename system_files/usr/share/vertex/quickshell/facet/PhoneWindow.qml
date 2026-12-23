import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Phone link, Vertex 2 (2.0.1): a Prism window in the middle of the screen with
// your phone on the left (its lock screen with the latest notifications) and,
// on the right, its name and battery, six big actions and "Latest from your
// phone". One per paired phone; opened from the phone's island on the taskbar
// or from Settings > Phone link. Esc or × closes it.
PanelWindow {
    id: win

    required property var modelData
    readonly property var ph: Phone.byId(modelData)      // modelData: the phone's id
    readonly property var notes: ph.notifications || []
    readonly property bool iphone: String(ph.name).toLowerCase().indexOf("iphone") >= 0
    readonly property var others: {
        var o = [];
        for (var i = 0; i < Phone.list.length; i++)
            if (Phone.list[i].id !== ph.id) o.push(Phone.list[i]);
        return o;
    }
    readonly property int sw: win.screen ? win.screen.width : 1920
    readonly property int sh: win.screen ? win.screen.height : 1080

    visible: Phone.isShown(ph.id)
    // No anchors: the compositor puts the window in the middle of the screen.
    implicitWidth: Math.min(1560, sw - 80)
    implicitHeight: Math.min(860, sh - 160)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-phone"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onVisibleChanged: if (visible) { frame.revealed = false; frame.revealed = true; keys.forceActiveFocus(); }

    function act(cmd) { if (win.ph.reachable) Phone.act([cmd, win.ph.id]); }
    function appFacet(app) {
        var a = String(app).toLowerCase();
        if (a.indexOf("mail") >= 0 || a.indexOf("outlook") >= 0) return "mail";
        if (a.indexOf("steam") >= 0) return "store";
        if (a.indexOf("phone") >= 0 || a.indexOf("call") >= 0 || a.indexOf("dialer") >= 0) return "phone";
        if (a.indexOf("photo") >= 0 || a.indexOf("camera") >= 0) return "photo";
        if (a.indexOf("music") >= 0 || a.indexOf("spotify") >= 0) return "music";
        if (a.indexOf("calendar") >= 0) return "calendar";
        return "chat";   // texts and everything else: a speech bubble
    }

    SystemClock {
        id: sysclock
        precision: SystemClock.Minutes
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Phone.toggle(win.ph.id)
    }

    Prism {
        id: frame
        anchors.fill: parent
        anchors.margins: 4
        strong: true
        facets: true
        revealOrigin: Item.TopLeft

        // ---- title bar
        Item {
            id: titleBar
            x: Theme.cut
            width: parent.width - Theme.cut - 14
            height: 54
            RowLayout {
                anchors.fill: parent
                spacing: 10
                Icon { facet: "phone"; size: 18 }
                Text {
                    text: "Phone link"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                Item { Layout.fillWidth: true }
                IconButton {
                    facet: "close"
                    iconSize: 16
                    implicitWidth: 36
                    implicitHeight: 36
                    onClicked: Phone.toggle(win.ph.id)
                }
            }
        }
        Rectangle {
            y: titleBar.height
            x: 1
            width: parent.width - 2
            height: 1
            color: Theme.edge
        }

        // ---- left: the phone itself
        Rectangle {
            id: side
            y: titleBar.height + 1
            x: 1
            width: Math.round(parent.width * 0.26)
            height: parent.height - y - Theme.cut
            color: Qt.rgba(0, 0, 0, 0.18)

            Rectangle {
                id: body
                anchors.centerIn: parent
                height: Math.min(parent.height - 80, 500)
                width: Math.round(height * 0.48)
                radius: 36
                color: "#05070d"
                border.width: 6
                border.color: "#1c2233"

                Rectangle {
                    id: screenArea
                    anchors.fill: parent
                    anchors.margins: 10
                    radius: 28
                    clip: true
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#1a2150" }
                        GradientStop { position: 0.55; color: "#2a2266" }
                        GradientStop { position: 1; color: "#0b0e1c" }
                    }
                    // the sign-in picture's shore, small (3.7.0)
                    Image {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width * 2.2
                        height: parent.height * 0.55
                        fillMode: Image.PreserveAspectCrop
                        source: Theme.wallpaperFile(Theme.signInWallpaper, 2560, 1080)
                        opacity: 0.55
                        asynchronous: true
                    }
                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height * 0.10
                        spacing: 2
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: (Theme.clock24 ? sysclock.date.getHours() : (sysclock.date.getHours() + 11) % 12 + 1) + ":" + ("0" + sysclock.date.getMinutes()).slice(-2)
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: Math.round(screenArea.width * 0.25)
                            font.weight: Font.Light
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDateTime(sysclock.date, "ddd, MMM d")
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 13
                        }
                    }
                    Column {
                        x: 10
                        y: parent.height * 0.38
                        width: parent.width - 20
                        spacing: 8
                        Repeater {
                            model: win.notes.slice(0, 2)
                            Rectangle {
                                required property var modelData
                                width: parent.width
                                height: noteText.implicitHeight + 16
                                radius: 10
                                color: Qt.rgba(0.04, 0.05, 0.10, 0.82)
                                Text {
                                    id: noteText
                                    x: 8
                                    y: 8
                                    width: parent.width - 16
                                    text: modelData.app + " · " + modelData.text
                                    textFormat: Text.PlainText
                                    color: Theme.text
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }
        }
        Rectangle {
            x: side.width + 1
            y: side.y
            width: 1
            height: side.height
            color: Theme.edge
        }

        // ---- right: name, actions, latest
        ColumnLayout {
            x: side.width + 48
            y: titleBar.height + 34
            width: parent.width - x - 48
            height: parent.height - y - 34
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        textFormat: Text.PlainText
                        text: win.ph.name
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 32
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Text {
                        text: !win.ph.reachable ? "Paired · not nearby right now"
                              : "Connected" + (win.ph.battery >= 0 ? " · " + win.ph.battery + "%" : "")
                                + (win.ph.charging ? " · charging" : "")
                        color: win.ph.reachable ? Theme.good : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 15
                    }
                }
                // more than one phone: hop to the next one
                Repeater {
                    model: win.others.slice(0, 1)
                    Rectangle {
                        required property var modelData
                        implicitWidth: swText.implicitWidth + 32
                        implicitHeight: 40
                        radius: Theme.cornerR(10, 4)
                        color: swMouse.pressed ? Theme.pressed : (swMouse.containsMouse ? Theme.hover : Qt.rgba(1, 1, 1, 0.06))
                        border.width: 1
                        border.color: Theme.edge
                        Text {
                            id: swText
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "Switch to " + modelData.name
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            id: swMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { var o = modelData.id; Phone.toggle(win.ph.id); Phone.toggle(o); }
                        }
                    }
                }
            }

            Item { implicitHeight: 30 }

            // six big actions, two rows of three
            GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: 14
                rowSpacing: 14
                Repeater {
                    model: [
                        { label: "Texts",         cmd: "texts",     facet: "chat" },
                        { label: "Phone files",   cmd: "browse",    facet: "folder" },
                        { label: "Send a file",   cmd: "send-pick", facet: "send" },
                        { label: "Ring it",       cmd: "ring",      facet: "sound" },
                        { label: "Clipboard",     cmd: "clipboard", facet: "clipboard" },
                        { label: "Recent photos", cmd: "browse",    facet: "photo" }
                    ]
                    Prism {
                        id: tile
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 86
                        cut: Theme.cutSmall
                        fill: tileMouse.pressed ? Theme.pressed
                              : (tileMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.05))
                        opacity: win.ph.reachable ? 1 : 0.4
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 20
                            anchors.rightMargin: 16
                            spacing: 14
                            Rectangle {
                                implicitWidth: 40
                                implicitHeight: 40
                                radius: Theme.cornerR(10, 4)
                                color: Theme.acc(0.14)
                                border.width: 1
                                border.color: Theme.lit(0.25)
                                Icon { anchors.centerIn: parent; facet: tile.modelData.facet; size: 20 }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: tile.modelData.label
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 16
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                        }
                        MouseArea {
                            id: tileMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: win.ph.reachable
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.act(tile.modelData.cmd)
                        }
                    }
                }
            }

            Item { implicitHeight: 34 }

            Text {
                text: "LATEST FROM YOUR PHONE"
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.letterSpacing: 1.4
            }
            Item { implicitHeight: 10 }

            ListView {
                id: latest
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: win.notes
                delegate: Item {
                    required property var modelData
                    width: ListView.view ? ListView.view.width : 0
                    height: 60
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 4
                        spacing: 16
                        Rectangle {
                            implicitWidth: 32
                            implicitHeight: 32
                            radius: Theme.cornerR(10, 4)
                            color: Qt.rgba(1, 1, 1, 0.05)
                            border.width: 1
                            border.color: Theme.edge
                            Icon { anchors.centerIn: parent; facet: win.appFacet(modelData.app); size: 16 }
                        }
                        Text {
                            textFormat: Text.PlainText
                            text: modelData.app
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            Layout.preferredWidth: 150
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.text
                            textFormat: Text.PlainText
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 15
                            elide: Text.ElideRight
                        }
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 1
                        color: Theme.edge
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 24
                    visible: latest.count === 0
                    width: parent.width - 40
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: win.iphone ? "iPhones don't share notifications with PCs."
                          : (win.ph.reachable ? "Nothing new on your phone." : "Bring your phone near this PC to see what's new.")
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 14
                }
            }
        }
    }
}
