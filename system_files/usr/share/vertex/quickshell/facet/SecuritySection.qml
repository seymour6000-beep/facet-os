import QtQuick
import QtQuick.Layouts
import Quickshell

// Control-deck card: is this PC protected? Scan buttons and game-hosting switch.
ColumnLayout {
    id: card
    spacing: 8

    Component.onCompleted: Security.refresh()

    readonly property var st: Security.status

    function line(ok, text) { return (ok ? "✓  " : "!  ") + text; }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Icon {
            facet: Security.protectedOk ? "shield-ok" : "shield-warn"
            names: Security.protectedOk ? ["security-high-symbolic", "security-high"] : ["security-medium-symbolic", "security-medium"]
            size: 20
            tint: Security.protectedOk ? Theme.good : Theme.warn
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Text {
                text: "Security"
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }
            Text {
                Layout.fillWidth: true
                text: Security.summary
                color: Security.protectedOk ? Theme.good : Theme.warn
                font.family: Theme.font
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }
    }

    // Checklist
    Repeater {
        model: card.st === null ? [] : [
            card.line(card.st.firewall.on, card.st.firewall.on ? (card.st.firewall.hosting ? "Firewall on (game hosting open)" : "Firewall on — incoming connections blocked") : "Firewall off"),
            card.line(card.st.antivirus.installed && card.st.antivirus.ageDays >= 0 && card.st.antivirus.ageDays <= 7,
                      !card.st.antivirus.installed ? "Virus scanner missing"
                      : (card.st.antivirus.ageDays < 0 ? "Virus definitions downloading…" : "Virus definitions " + (card.st.antivirus.ageDays === 0 ? "up to date" : card.st.antivirus.ageDays + " day(s) old"))),
            card.line(true, "Automatic security updates"),
            card.line(card.st.secureBoot === "on", card.st.secureBoot === "on" ? "Secure Boot on" : (card.st.secureBoot === "off" ? "Secure Boot off (turn on in your PC's firmware)" : "Secure Boot status unknown")),
            card.line(card.st.selinux === "enforcing", card.st.selinux === "enforcing" ? "App protection (SELinux) on" : "App protection (SELinux) " + card.st.selinux),
            card.line(card.st.encrypted, card.st.encrypted ? "Disk encrypted" : "Disk not encrypted (choose it when installing)")
        ]
        delegate: Text {
            required property var modelData
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: modelData
            color: modelData.charAt(0) === "✓" ? Theme.dim : Theme.warn
            font.family: Theme.font
            font.pixelSize: 12
        }
    }

    Text {
        Layout.fillWidth: true
        visible: card.st !== null && card.st.lastScan !== null
        wrapMode: Text.WordWrap
        text: card.st !== null && card.st.lastScan !== null
              ? "Last scan " + Qt.formatDateTime(new Date(card.st.lastScan.when * 1000), "ddd MMM d, " + Theme.timeFormat) + ": " + card.st.lastScan.message
              : ""
        color: card.st !== null && card.st.lastScan !== null && card.st.lastScan.found > 0 ? Theme.bad : Theme.faint
        font.family: Theme.font
        font.pixelSize: 11
    }

    RowLayout {
        spacing: 8
        FButton {
            text: Security.scanning ? "Scanning…" : "Scan Downloads"
            primary: true
            enabled2: !Security.scanning
            onClicked: Security.scan(false)
        }
        FButton {
            text: "Scan everything"
            enabled2: !Security.scanning
            onClicked: Security.scan(true)
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: card.st !== null && card.st.firewall.on
        spacing: 10
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Text {
                text: "Game hosting"
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 13
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: "Opens ports so friends can join a server you host. Turn off when done."
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 11
            }
        }
        FSwitch {
            checked: card.st !== null && card.st.firewall.hosting === true
            enabled2: !Security.busy
            onToggled: checked => Security.setHosting(checked)
        }
    }

    Text {
        Layout.fillWidth: true
        visible: Security.message !== ""
        wrapMode: Text.WordWrap
        text: Security.message
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: 12
    }
}
