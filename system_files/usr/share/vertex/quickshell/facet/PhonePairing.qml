import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// 5.2: Settings > Phone link > Add a phone. Finds phones with KDE Connect open on this
// network, asks one to pair (or says yes when the phone asked) and shows the code to
// compare. Until 5.1 this opened KDE Connect's own window.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    property var found: []
    property bool looked: false
    property string asked: ""            // the one you asked: gone from the list means it said yes
    onShownChanged: { looked = false; found = []; asked = ""; }

    Process {
        id: look
        command: ["facet-phone", "nearby"]
        stdout: StdioCollector {
            onStreamFinished: {
                var l = [];
                try { l = JSON.parse(text) || []; } catch (e) { l = []; }
                sec.found = l;
                sec.looked = true;
                if (sec.asked !== "" && !l.some(p => p.id === sec.asked)) { sec.asked = ""; Phone.refresh(); }
            }
        }
    }
    Process { id: act; onExited: look.running = true }
    Timer { running: sec.shown && Phone.home; interval: 3000; repeat: true; triggeredOnStart: true; onTriggered: if (!look.running && !act.running) look.running = true }
    function go(what, pid) {
        if (act.running) return;
        if (what === "pair") asked = pid;
        act.command = ["facet-phone", what, pid];
        act.running = true;
    }

    SectionHeading { text: "Add a phone" }
    SectionNote {
        text: !Phone.home ? "Turn on Phone link on this network first."
            : "Install \"KDE Connect\" on the phone (Google Play for Android, App Store for iPhone) and open it on the same Wi-Fi. It shows up here by itself. iPhones can share files, the clipboard and links; Android phones can also show notifications and texts."
    }
    Repeater {
        model: Phone.home ? sec.found : []
        delegate: RowLayout {
            id: ph
            required property var modelData
            Layout.fillWidth: true
            spacing: 8
            SettingRow {
                Layout.fillWidth: true
                title: ph.modelData.name
                detail: ph.modelData.state === "asked" ? "Accept it on the phone." + (ph.modelData.code !== "" ? " Both should show this code: " + ph.modelData.code : "")
                    : ph.modelData.state === "asks" ? "Wants to pair with this PC." + (ph.modelData.code !== "" ? " Check that the phone shows this code: " + ph.modelData.code : "")
                    : "Ready to pair"
                action: ph.modelData.state === "asked" ? "" : ph.modelData.state === "asks" ? "Accept" : "Pair"
                onActivated: sec.go("pair", ph.modelData.id)
            }
            FButton { visible: ph.modelData.state !== "no"; text: ph.modelData.state === "asks" ? "No" : "Cancel"; onClicked: { sec.asked = ""; sec.go("unpair", ph.modelData.id); } }
        }
    }
    SectionNote { visible: Phone.home && sec.looked && sec.found.length === 0; text: "Looking… no new phones in reach yet." }
}
