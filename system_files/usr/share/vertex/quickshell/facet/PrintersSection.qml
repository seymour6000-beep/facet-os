import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// 3.5.0: Settings > Printers. Your printers, which one is the default, a test
// page, and adding a new one.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    onShownChanged: if (shown) q.load(["printers"])
    readonly property var st: q.result || ({ available: true, printers: [] })
    property string tested: ""

    SysQuery { id: q }

    SectionNote {
        visible: sec.st.printers.length === 0
        text: "No printers yet. Most Wi-Fi and USB printers are found by themselves once they're on; click Look for printers if yours isn't."
    }
    Repeater {
        model: sec.st.printers
        delegate: RowLayout {
            id: pr
            required property var modelData
            Layout.fillWidth: true
            spacing: 8
            SettingRow {
                Layout.fillWidth: true
                title: pr.modelData.name.replace(/_/g, " ")
                detail: (pr.modelData.default ? "Default · " : "") + (pr.modelData.state === "ready" ? "Ready" : pr.modelData.state === "printing" ? "Printing" : "Turned off or paused")
                    + (sec.tested === pr.modelData.name ? " · test page sent" : "")
                action: pr.modelData.default ? "" : "Make default"
                onActivated: q.act(["printers", "default", pr.modelData.name])
            }
            FButton {
                text: "Test page"
                onClicked: { sec.tested = pr.modelData.name; q.act(["printers", "test", pr.modelData.name]); }
            }
            FButton {
                text: "Remove"
                danger: true
                onClicked: q.act(["printers", "remove", pr.modelData.name])
            }
        }
    }
    // ── adding one (5.2: all here; until 5.1 this opened KDE's settings) ──
    property var found: []
    property bool looked: false
    property string adding: ""
    property string problem: ""
    function add(name, uri) {
        if (adder.running) { problem = "Still adding the other one. Try again in a moment."; return; }
        adding = uri;
        problem = "";
        adder.command = ["facet-system", "printers", "add", name, uri];
        adder.running = true;
    }
    Process {
        id: finder
        command: ["facet-system", "printers", "find"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { sec.found = JSON.parse(text) || []; } catch (e) { sec.found = []; }
                sec.looked = true;
            }
        }
    }
    Process {
        id: adder
        stdout: StdioCollector {
            onStreamFinished: {
                var r = null;
                try { r = JSON.parse(text); } catch (e) { r = null; }
                if (r && r.ok) { sec.found = sec.found.filter(p => p.uri !== sec.adding); addrField.text = ""; q.load(); }
                else sec.problem = r ? r.error : "Couldn't add that printer.";
                sec.adding = "";
            }
        }
    }
    Process {
        id: address
        property string host: ""
        stdout: StdioCollector {
            onStreamFinished: {
                var r = null;
                try { r = JSON.parse(text); } catch (e) { r = null; }
                if (r && r.ok) sec.add("Printer " + address.host, r.uri);
                else sec.problem = "That doesn't look like a printer's address. It's something like 192.168.1.40.";
            }
        }
    }
    function addAddress() {
        var h = addrField.text.trim();
        if (h === "" || address.running) return;
        address.host = h.substring(h.indexOf("://") < 0 ? 0 : h.indexOf("://") + 3).split("/")[0];
        address.command = ["facet-system", "printers", "address", h];
        address.running = true;
    }

    SectionHeading { text: "Add a printer" }
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        FButton {
            text: finder.running ? "Looking…" : "Look for printers"
            primary: true
            enabled2: !finder.running
            onClicked: if (!finder.running) { sec.looked = false; sec.problem = ""; finder.running = true; }
        }
        SectionNote { text: finder.running ? "Looking on your network and USB…" : "Turn the printer on first. You'll be asked for your password when you add it." }
    }
    SectionNote { visible: sec.looked && sec.found.length === 0 && !finder.running; text: "No new printers found. Make sure it's on and on the same network, then try again, or type its address below." }
    Repeater {
        model: sec.found
        delegate: SettingRow {
            required property var modelData
            Layout.fillWidth: true
            title: modelData.name
            detail: sec.adding === modelData.uri ? "Adding…" : modelData.model !== "" ? modelData.model : "Ready to add"
            action: sec.adding === modelData.uri ? "…" : "Add"
            onActivated: sec.add(modelData.name, modelData.uri)
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 40
            radius: Theme.cornerR(10, 2)
            color: Theme.field
            border.width: 1
            border.color: addrField.activeFocus ? Theme.acc(0.6) : Theme.edge
            TextInput {
                id: addrField
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 14
                clip: true
                selectByMouse: true
                selectionColor: Theme.accent
                onAccepted: sec.addAddress()
                Text { visible: addrField.text === ""; anchors.verticalCenter: parent.verticalCenter; text: "Or its address, like 192.168.1.40"; color: Theme.faint; font: addrField.font }
            }
        }
        FButton { text: adder.running && sec.found.length === 0 ? "Adding…" : "Add"; onClicked: sec.addAddress() }
    }
    Text { visible: sec.problem !== ""; Layout.fillWidth: true; text: sec.problem; color: Theme.warn; font.family: Theme.font; font.pixelSize: 13; wrapMode: Text.WordWrap }
    SettingRow {
        title: "Older printers"
        detail: "A printer from before about 2015 may need its own driver. The printer setup tool can help with that."
        action: "Open"
        onActivated: { Ui.settingsOpen = false; Ui.run(["facet-system", "printers", "older"]); }
    }
}
