import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// 6.0: Settings > Backup: go back to how things were before a change (backup.py undo).
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    property bool all: false
    property var points: []
    property string ask: ""
    property string working: ""
    property string said: ""
    property bool bad: false
    property var skipped: []
    signal restored(var now)
    onShownChanged: if (shown) { all = false; ask = ""; said = ""; skipped = []; refresh(); }
    function refresh() { if (!listProc.running) listProc.running = true; }
    function when(t) {
        var d = new Date(t * 1000), today = new Date();
        var dayBefore = new Date(today.getTime() - 86400000);
        var day = d.toDateString() === today.toDateString() ? "Today" : d.toDateString() === dayBefore.toDateString() ? "Yesterday" : Qt.formatDate(d, "MMMM d");
        return day + " at " + Qt.formatTime(d, Theme.timeFormat);
    }

    Connections { target: Core; function onUndoChanged() { if (sec.shown) sec.refresh(); } }
    Process {
        id: listProc
        command: ["/usr/libexec/facet/backup.py", "undo-list"]
        stdout: StdioCollector { onStreamFinished: { try { var l = JSON.parse(this.text); sec.points = Array.isArray(l) ? l : []; } catch (e) { sec.points = []; } } }
    }
    Process {
        id: undoProc
        stdout: StdioCollector {
            onStreamFinished: {
                var r = null;
                try { r = JSON.parse(this.text); } catch (e) { r = null; }
                sec.working = "";
                sec.bad = !(r && r.ok);
                sec.said = sec.bad ? (r && r.error ? r.error : "Couldn't go back.") : "Done. If you change your mind, going back is on the list too.";
                sec.skipped = !sec.bad && r.skipped ? r.skipped : [];
                if (!sec.bad) sec.restored(r.now || {});
                sec.refresh();
            }
        }
    }

    SectionHeading { text: "Go back" }
    SectionNote { text: Core.on ? "Vertex remembers your settings each time you change them. Pick a change to go back to just before it." : "Vertex Core isn't running, so new changes aren't being remembered." }
    SectionNote { visible: sec.points.length === 0 && Core.on; text: "Nothing to go back to yet." }
    Repeater {
        model: sec.all ? sec.points : sec.points.slice(0, 4)
        delegate: SettingRow {
            required property var modelData
            readonly property bool sure: sec.ask === modelData.id
            title: modelData.update !== "" ? "Before the update to " + modelData.update : "Before changing: " + (modelData.what.join(", ") || "settings")
            detail: sure ? "All your settings go back to how they were then, not just this one." : sec.when(modelData.made)
            action: sec.working === modelData.id ? "Going back…" : sure ? "Yes, go back" : "Go back"
            onActivated: {
                if (sec.working !== "") return;
                if (!sure) { sec.ask = modelData.id; return; }
                sec.ask = "";
                sec.said = "";
                sec.working = modelData.id;
                undoProc.command = ["/usr/libexec/facet/backup.py", "undo", modelData.id];
                undoProc.running = true;
            }
        }
    }
    FButton { visible: !sec.all && sec.points.length > 4; text: "Show " + (sec.points.length - 4) + " more"; onClicked: sec.all = true }
    Text {
        Layout.fillWidth: true
        visible: sec.said !== ""
        text: sec.said + (sec.skipped.length > 0 ? " Not brought back: " + sec.skipped.join("; ") + "." : "")
        textFormat: Text.PlainText
        color: sec.bad ? Theme.bad : Theme.accentLight
        font.family: Theme.font
        font.pixelSize: 13
        wrapMode: Text.WordWrap
    }
    SectionHeading { text: "Your own backups" }
}
