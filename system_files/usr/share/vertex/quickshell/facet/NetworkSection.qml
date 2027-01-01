import QtQuick
import QtQuick.Layouts
import Quickshell
import "lib/logic.js" as Logic

// Wi-Fi / Ethernet card for the control deck.
ColumnLayout {
    id: sec
    spacing: 8

    property string expanded: ""      // SSID whose row is open
    property bool otherOpen: false    // "Other network…" form open
    property bool showList: true      // Wi-Fi list (the deck hides it while on a cable)

    function rowClicked(n) {
        otherOpen = false;
        if (n.enterprise && !n.saved && !n.active) {
            Net.message = "“" + n.ssid + "” needs a username and password. Opening network settings…";
            Net.messageIsError = false;
            Ui.run(["facet-open", "network-settings"]);
            return;
        }
        if (n.active || (n.secure && !n.saved)) {
            expanded = expanded === n.ssid ? "" : n.ssid;
        } else {
            expanded = "";
            Net.connectTo(n.ssid, "", false);
        }
    }


    // Header
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Icon {
            facet: Net.wired ? "net-wired" : Net.wifiEnabled && Net.activeSsid !== "" ? "wifi-" + Math.max(0, Math.min(3, Math.round(Net.activeSignal / 33))) : "wifi-off"
            name: Net.icon
            names: ["network-wireless"]
            size: 20
            tint: Theme.text
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Text {
                text: "Internet"
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 16
                font.weight: Font.DemiBold
            }
            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: Net.summary + (Net.connectivity === "portal" ? " · sign-in page needed" : "")
                color: Net.online ? Theme.good : Theme.dim
                font.family: Theme.font
                font.pixelSize: 14
                elide: Text.ElideRight
            }
        }
        IconButton {
            visible: Net.hasWifi && Net.wifiEnabled
            implicitWidth: 30
            implicitHeight: 30
            facet: "restart"
            icons: ["view-refresh-symbolic", "view-refresh"]
            iconSize: 16
            tint: Theme.text
            rotation: Net.scanning ? 360 : 0
            Behavior on rotation { NumberAnimation { duration: 800 } }
            onClicked: Net.scan(true)
        }
        FSwitch {
            visible: Net.hasWifi
            checked: Net.wifiEnabled
            enabled2: !Net.busy
            onToggled: checked => Net.setWifi(checked)
        }
    }

    // Captive portal (hotel/café Wi-Fi): open the sign-in page in Chrome.
    FButton {
        visible: Net.connectivity === "portal"
        text: "Open Wi-Fi sign-in page"
        primary: true
        onClicked: {
            Ui.run(["facet-chrome", "http://neverssl.com"]);
            Ui.deckOpen = false;
        }
    }

    // Network list
    Repeater {
        model: sec.showList && Net.hasWifi && Net.wifiEnabled ? Net.networks.slice(0, 10) : []
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool open: sec.expanded === modelData.ssid
            Layout.fillWidth: true
            implicitHeight: rowCol.implicitHeight + 16
            radius: Theme.cornerR(12)
            color: modelData.active ? Theme.acc(0.16) : (rowMouse.containsMouse || open ? Theme.hover : "transparent")

            MouseArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: sec.rowClicked(row.modelData)
            }

            ColumnLayout {
                id: rowCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 8
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Icon {
                        facet: "wifi-" + Math.max(0, Math.min(3, Math.round(row.modelData.signal / 33)))
                        name: Logic.wifiIcon(row.modelData.signal, true)
                        names: ["network-wireless"]
                        size: 18
                        tint: Theme.text
                    }
                    Text {
                        Layout.fillWidth: true
                        text: row.modelData.ssid
                        textFormat: Text.PlainText
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 15
                        font.weight: row.modelData.active ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                    }
                    Text {
                        text: row.modelData.active ? "Connected" : (row.modelData.saved ? "Saved" : "")
                        color: row.modelData.active ? Theme.good : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 12
                    }
                    Icon {
                        visible: row.modelData.secure
                        facet: "lock"
                        names: ["object-locked-symbolic", "lock", "object-locked"]
                        size: 13
                        tint: Theme.dim
                    }
                }

                // Connected network: disconnect / forget
                RowLayout {
                    visible: row.open && row.modelData.active
                    spacing: 8
                    FButton {
                        text: "Disconnect"
                        enabled2: !Net.busy
                        onClicked: { Net.disconnect(); sec.expanded = ""; }
                    }
                    FButton {
                        text: "Forget"
                        enabled2: !Net.busy
                        onClicked: { Net.forget(row.modelData.ssid); sec.expanded = ""; }
                    }
                }

                // New secured network: password
                RowLayout {
                    visible: row.open && !row.modelData.active
                    Layout.fillWidth: true
                    spacing: 8
                    FField {
                        id: pw
                        Layout.fillWidth: true
                        password: true
                        placeholder: "Password"
                        onAccepted: if (text.length > 0) { Net.connectTo(row.modelData.ssid, text, false); text = ""; sec.expanded = ""; }
                        onVisibleChanged: if (visible) focusInput()
                    }
                    FButton {
                        text: "Connect"
                        primary: true
                        enabled2: pw.text.length > 0 && !Net.busy
                        onClicked: { Net.connectTo(row.modelData.ssid, pw.text, false); pw.text = ""; sec.expanded = ""; }
                    }
                }
            }
        }
    }

    // Hidden network
    Text {
        visible: sec.showList && Net.hasWifi && Net.wifiEnabled
        text: sec.otherOpen ? "Hide" : "Other network…"
        color: Theme.accent
        font.family: Theme.font
        font.pixelSize: 14
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: { sec.otherOpen = !sec.otherOpen; sec.expanded = ""; }
        }
    }
    ColumnLayout {
        visible: sec.otherOpen
        Layout.fillWidth: true
        spacing: 8
        FField {
            id: hiddenSsid
            Layout.fillWidth: true
            placeholder: "Network name (SSID)"
            onVisibleChanged: if (visible) focusInput()
        }
        FField {
            id: hiddenPw
            Layout.fillWidth: true
            password: true
            placeholder: "Password (leave empty if none)"
            onAccepted: joinHidden.clicked()
        }
        FButton {
            id: joinHidden
            text: "Join"
            primary: true
            enabled2: hiddenSsid.text.length > 0 && !Net.busy
            onClicked: {
                Net.connectTo(hiddenSsid.text, hiddenPw.text, true);
                hiddenPw.text = "";
                sec.otherOpen = false;
            }
        }
    }

    Text {
        visible: !Net.hasWifi && !Net.wired
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: "No network adapter is connected. Plug in an Ethernet cable, or check that your Wi-Fi adapter is supported."
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: 14
    }

    // Status message
    Text {
        visible: Net.message !== ""
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: Net.message
        color: Net.messageIsError ? Theme.bad : Theme.dim
        font.family: Theme.font
        font.pixelSize: 14
    }

    Text {
        // 6.0.1: from the control deck this is Alloy's own page; there, the full editor
        // (fixed addresses, work networks)
        readonly property bool own: !Ui.settingsOpen && Quickshell.env("VERTEX_COMPOSITOR") === "niri"
        id: more
        text: own || Quickshell.env("VERTEX_COMPOSITOR") !== "niri" ? "Network settings…" : "More network options…"
        color: Theme.accentLight
        font.family: Theme.font
        font.pixelSize: 14
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: { if (more.own) Ui.openSettings("internet"); else Ui.run(["facet-open", "network-settings"]); Ui.deckOpen = false; }
        }
    }
}
