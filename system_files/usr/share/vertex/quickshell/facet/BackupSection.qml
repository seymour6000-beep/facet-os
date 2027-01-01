import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// 4.2: Settings > Backup: your settings in one file, and back again (backup.py).
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    onShownChanged: if (shown) { said = ""; bad = false; skipped = []; ask = ""; refresh(); }
    property var places: []
    property var backups: []
    property string ask: ""              // the backup you clicked Restore on: asked once more
    property string working: ""          // "", "save" or the file being restored
    property string said: ""
    property bool bad: false
    property var skipped: []
    readonly property string helper: "/usr/libexec/facet/backup.py"
    signal restored(var now)

    function refresh() {
        if (!placesProc.running) placesProc.running = true;
        if (!listProc.running) listProc.running = true;
    }
    function start(args, what) {
        if (doProc.running) return;
        ask = "";
        said = "";
        skipped = [];
        working = what;
        doProc.command = [helper].concat(args);
        doProc.running = true;
    }
    function when(made) {
        var d = new Date(made * 1000);
        return made > 0 ? Qt.formatDate(d, "MMMM d, yyyy") + " at " + Qt.formatTime(d, Theme.timeFormat) : "";
    }

    Process {
        id: placesProc
        command: [sec.helper, "places"]
        stdout: StdioCollector { onStreamFinished: { try { sec.places = JSON.parse(this.text) || []; } catch (e) { sec.places = []; } } }
    }
    Process {
        id: listProc
        command: [sec.helper, "list"]
        stdout: StdioCollector { onStreamFinished: { try { sec.backups = JSON.parse(this.text) || []; } catch (e) { sec.backups = []; } } }
    }
    Process {
        id: doProc
        stdout: StdioCollector {
            onStreamFinished: {
                var r = null, saving = sec.working === "save";
                try { r = JSON.parse(this.text); } catch (e) { r = null; }
                sec.working = "";
                sec.bad = !(r && r.ok);
                if (sec.bad) sec.said = r && r.error ? r.error : saving ? "Couldn't save it." : "Couldn't restore it.";
                else if (saving) sec.said = "Saved as “" + r.name + "”.";
                else {
                    sec.said = "Your settings are back. The ones you had before are kept as “" + r.undo + "”.";
                    sec.skipped = r.skipped || [];
                    sec.restored(r.now || {});
                }
                sec.refresh();
            }
        }
    }

    Repeater {
        model: sec.places
        delegate: SettingRow {
            required property var modelData
            required property int index
            title: index === 0 ? "Save to this PC" : "Save to " + modelData.name
            detail: index === 0 ? "Goes in Documents, in the “Alloy backups” folder. Before a reinstall, put it on a USB stick instead." : "Straight onto the USB stick."
            action: sec.working === "save" ? "Saving…" : "Save"
            onActivated: sec.start(["save", modelData.id], "save")
        }
    }
    Text {
        Layout.fillWidth: true
        visible: sec.said !== ""
        text: sec.said
        textFormat: Text.PlainText
        color: sec.bad ? Theme.bad : Theme.accentLight
        font.family: Theme.font
        font.pixelSize: 15
        wrapMode: Text.WordWrap
    }
    Text {
        Layout.fillWidth: true
        visible: sec.skipped.length > 0
        text: "Not brought back: " + sec.skipped.join("; ") + "."
        textFormat: Text.PlainText
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: 15
        wrapMode: Text.WordWrap
    }

    SectionHeading { text: "Your backups" }
    SectionNote { visible: sec.backups.length === 0; text: "None yet. Aphelion looks in Documents, Downloads, the desktop and on USB sticks." }
    Repeater {
        model: sec.backups
        delegate: SettingRow {
            required property var modelData
            readonly property bool sure: sec.ask === modelData.path
            title: modelData.name
            detail: sure ? "This changes your settings to the ones in this backup. The ones you have now are saved first."
                : [sec.when(modelData.made), modelData.where, modelData.version !== "" ? "Aphelion " + modelData.version : ""].filter(x => x !== "").join(" · ")
            action: sec.working === modelData.path ? "Restoring…" : sure ? "Yes, restore" : "Restore"
            onActivated: { if (sure) sec.start(["restore", modelData.path], modelData.path); else if (sec.working === "") sec.ask = modelData.path; }
        }
    }
    SectionNote {
        text: "A backup holds your colours, taskbar, pinned apps, background, desktop icon spots and settings. It never holds passwords, accounts, Wi-Fi or your files. Screen settings aren't in it either: those depend on the screen."
    }
}
