import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// 3.5.0: Settings > Bluetooth. Turn it on or off, see your devices (connected
// first, with battery when the device reports it), connect, disconnect or
// forget one, and add a new one.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    onShownChanged: if (shown) q.load(["bluetooth"])

    readonly property var st: q.result || ({ available: true, powered: false, devices: [] })
    property var found: []
    property bool scanned: false
    property string pairing: ""

    SysQuery { id: q }
    Process {
        id: scan
        command: ["facet-system", "bluetooth", "scan"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { sec.found = JSON.parse(text) || []; } catch (e) { sec.found = []; }
                sec.scanned = true;
            }
        }
    }
    Process {
        id: pair
        onExited: code => { sec.pairing = ""; sec.found = sec.found.filter(function (d) { return code !== 0 || d.mac !== pair.mac; }); q.load(); }
        property string mac: ""
    }
    Timer {     // devices connect and disconnect on their own; keep the list fresh
        interval: 5000
        running: sec.shown && sec.st.powered && !pair.running && !scan.running
        repeat: true
        onTriggered: q.load()
    }

    Text {
        visible: !sec.st.available
        Layout.fillWidth: true
        text: "This PC doesn't have Bluetooth, or it's switched off in the PC's settings (BIOS)."
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: 13
        wrapMode: Text.WordWrap
    }
    SettingRow {
        visible: sec.st.available
        title: "Bluetooth"
        detail: sec.st.powered ? "On. Your devices can connect." : "Off"
        switchable: true
        checked: sec.st.powered
        onToggled: on => q.act(["bluetooth", "power", on ? "on" : "off"])
    }

    SectionHeading { visible: sec.st.available && sec.st.powered; text: "Your devices" }
    SectionNote { visible: sec.st.available && sec.st.powered && sec.st.devices.length === 0; text: "No devices yet. Use Add a device below." }
    Repeater {
        model: sec.st.powered ? sec.st.devices : []
        delegate: RowLayout {
            id: dev
            required property var modelData
            Layout.fillWidth: true
            spacing: 8
            SettingRow {
                Layout.fillWidth: true
                title: dev.modelData.name
                detail: (dev.modelData.connected ? "Connected" : "Not connected") + (dev.modelData.battery ? " · " + dev.modelData.battery + "% battery" : "")
                action: q.acting ? "…" : (dev.modelData.connected ? "Disconnect" : "Connect")
                onActivated: q.act(["bluetooth", dev.modelData.connected ? "disconnect" : "connect", dev.modelData.mac])
            }
            FButton {
                text: "Forget"
                onClicked: q.act(["bluetooth", "forget", dev.modelData.mac])
            }
        }
    }

    SectionHeading { visible: sec.st.available && sec.st.powered; text: "Add a device" }
    RowLayout {
        visible: sec.st.available && sec.st.powered
        Layout.fillWidth: true
        spacing: 10
        FButton {
            text: scan.running ? "Looking…" : "Look for devices"
            primary: true
            enabled2: !scan.running
            onClicked: if (!scan.running) { sec.found = []; sec.scanned = false; scan.running = true; }
        }
        SectionNote { text: scan.running ? "Put your device in pairing mode now (usually: hold its power or Bluetooth button until a light flashes)." : "Put your device in pairing mode, then click Look for devices." }
    }
    SectionNote { visible: sec.scanned && sec.found.length === 0 && !scan.running; text: "Nothing new found. Make sure the device is in pairing mode and close by, then try again." }
    Repeater {
        model: sec.st.powered ? sec.found : []
        delegate: SettingRow {
            required property var modelData
            Layout.fillWidth: true
            title: modelData.name
            detail: sec.pairing === modelData.mac ? "Pairing… accept on the device if it asks" : "Ready to pair"
            action: sec.pairing === modelData.mac ? "…" : "Pair"
            onActivated: {
                if (pair.running) return;
                sec.pairing = modelData.mac;
                pair.mac = modelData.mac;
                pair.command = ["facet-system", "bluetooth", "pair", modelData.mac];
                pair.running = true;
            }
        }
    }
}
