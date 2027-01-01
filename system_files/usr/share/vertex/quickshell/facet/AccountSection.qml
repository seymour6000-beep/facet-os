import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// 4.5: Settings > Account: your own name and password (account.py), without KDE's page.
// 3.5: and your picture.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    property string editing: ""          // "", "name" or "password"
    property string working: ""
    property string said: ""
    property bool bad: false
    property bool keyringOld: false      // the keyring still opens with the old password
    readonly property string helper: "/usr/libexec/facet/account.py"
    onShownChanged: { close(); said = ""; keyringOld = false; if (shown) Ui.refreshName(); takeFace(); }
    // the photo you chose in the file window (Ui.pickFace), once Settings is back
    function takeFace() { if (shown && Ui.facePicked !== "") { var f = Ui.facePicked; Ui.facePicked = ""; cutter.open("file://" + f.split("/").map(encodeURIComponent).join("/")); } }
    Connections { target: Ui; function onFacePickedChanged() { sec.takeFace(); } function onFaceUse() { if (sec.shown && cutter.source !== "") cutter.save(); } }

    function close() {
        cutter.source = "";
        editing = "";
        oldField.text = "";
        newField.text = "";
        againField.text = "";
        nameField.text = "";
    }
    function tell(text, wrong) { said = text; bad = wrong; }
    function start(what, args) {
        if (proc.running) return;
        said = "";
        working = what;
        proc.command = [helper].concat(args);
        proc.running = true;
    }
    function saveName() {
        var n = nameField.text.trim();
        if (n === "") { tell("Type a name first.", true); return; }
        start("name", ["name", n]);
    }
    function savePassword() {
        if (oldField.text === "") { tell("Type your current password first.", true); oldField.focusInput(); return; }
        if (newField.text === "") { tell("Type a new password.", true); newField.focusInput(); return; }
        if (newField.text !== againField.text) { tell("The two new passwords aren't the same.", true); againField.focusInput(); return; }
        start("password", ["password"]);
    }

    Process {
        id: proc
        stdinEnabled: true
        // passwords go in through here only: never on the command line, never in a log
        onStarted: if (sec.working === "password") {
            write(JSON.stringify({ old: oldField.text, "new": newField.text }) + "\n");
        }
        stdout: StdioCollector {
            onStreamFinished: {
                var r = null;
                var what = sec.working;
                try { r = JSON.parse(this.text); } catch (e) { r = null; }
                sec.working = "";
                if (!r || !r.ok) {
                    sec.tell(r && r.error ? r.error : "That didn't work.", true);
                    if (what === "password") { newField.text = ""; againField.text = ""; }
                    return;
                }
                if (what === "face") { Ui.refreshFace(); sec.close(); sec.tell(Ui.faceWasOff ? "Back to your initial." : r.signin === false ? "Saved, but the sign-in screen can't show it yet." : "That's your picture now.", false); }
                else if (what === "name") { Ui.refreshName(); sec.close(); sec.tell("Your name is changed.", false); }
                else if (what === "password") {
                    sec.close();
                    sec.keyringOld = r.keyring === true;
                    sec.tell("Your password is changed. Use the new one from now on.", false);
                }
                else if (what === "keyring") { sec.keyringOld = false; sec.said = ""; }
            }
        }
    }

    FaceCard {
        Layout.fillWidth: true
        busy: sec.working === "face"
        cutting: cutter.source !== ""
        onChoose: Ui.pickFace()
        onOurs: id => { sec.close(); sec.said = ""; cutter.open(Theme.wallpaperFile(id, 2048, 1536)); }
        onRemove: { Ui.faceWasOff = true; sec.close(); sec.start("face", ["face", "--off"]); }
    }
    FaceCutter {
        id: cutter
        Layout.fillWidth: true
        busy: sec.working === "face"
        onCancelled: source = ""
        onFailed: words => { source = ""; sec.tell(words, true); }
        onCut: path => { Ui.faceWasOff = false; sec.start("face", ["face", path]); }
    }

    SettingRow {
        title: "Your name"
        detail: Ui.accountName + ". Shown on the sign-in and lock screens and in Start."
        action: sec.editing === "name" ? "Cancel" : "Change"
        onActivated: {
            var opening = sec.editing !== "name";
            sec.close();
            sec.said = "";
            if (opening) { sec.editing = "name"; nameField.text = Ui.accountName; nameField.focusInput(); }
        }
    }
    RowLayout {
        visible: sec.editing === "name"
        Layout.fillWidth: true
        spacing: 10
        FField { id: nameField; Layout.fillWidth: true; placeholder: "Your name"; icon: "user"; closesPanels: false; onEscaped: sec.close(); onAccepted: sec.saveName() }
        FButton { text: sec.working === "name" ? "Saving…" : "Save"; primary: true; onClicked: sec.saveName() }
    }

    SettingRow {
        title: "Password"
        detail: "The one you sign in and unlock with."
        action: sec.editing === "password" ? "Cancel" : "Change"
        onActivated: {
            var opening = sec.editing !== "password";
            sec.close();
            sec.said = "";
            if (opening) { sec.editing = "password"; oldField.focusInput(); }
        }
    }
    ColumnLayout {
        visible: sec.editing === "password"
        Layout.fillWidth: true
        spacing: 8
        FField { id: oldField; Layout.fillWidth: true; password: true; placeholder: "Current password"; icon: "lock"; closesPanels: false; onEscaped: sec.close(); onAccepted: newField.focusInput() }
        FField { id: newField; Layout.fillWidth: true; password: true; placeholder: "New password (8 characters or more)"; icon: "lock"; closesPanels: false; onEscaped: sec.close(); onAccepted: againField.focusInput() }
        FField { id: againField; Layout.fillWidth: true; password: true; placeholder: "New password again"; icon: "lock"; closesPanels: false; onEscaped: sec.close(); onAccepted: sec.savePassword() }
        FButton { Layout.alignment: Qt.AlignRight; text: sec.working === "password" ? "Changing…" : "Change password"; primary: true; onClicked: sec.savePassword() }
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
    SettingRow {
        visible: sec.keyringOld
        title: "Update the keyring too"
        detail: "The keyring keeps your saved passwords, and still opens with your old password. Give it the new one so it doesn't ask at every sign-in."
        action: sec.working === "keyring" ? "Waiting…" : "Update"
        onActivated: sec.start("keyring", ["keyring"])
    }
}
