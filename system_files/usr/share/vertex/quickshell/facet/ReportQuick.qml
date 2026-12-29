import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// 4.1: "What went wrong?" (Greg picked it from mock-ups). A small card above the
// clock: tap what it's about, type a line, Send. facet-report adds what's needed
// to fix it and takes your personal details out. The picture of the screen was
// taken before the card opened and is only sent if you turn it on.
// Not connected to GitHub yet: Send opens the filled-in page in Chrome, as before;
// "Connect once" sets it up so it goes straight there.
PanelWindow {
    id: win

    property string topic: ""
    property bool withPicture: false
    property string step: "write"        // write, sending, sent, connect
    property string problem: ""
    property bool connected: false
    property bool viaBrowser: false
    property int number: 0
    readonly property bool done: step === "sent"

    visible: Ui.reportQuick
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    BackgroundEffect.blurRegion: Theme.glass && visible ? card.glassArea : null
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "vertex-report-quick"
    // Connecting happens in Chrome, and a locked keyring may ask for its password: then
    // the card steps aside. It stays on top, but clicks and typing go where you want them.
    readonly property bool aside: step === "connect" || step === "sending"
    WlrLayershell.keyboardFocus: !visible ? WlrKeyboardFocus.None : aside ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
    mask: Region { item: win.aside ? card : whole }
    Item { id: whole; anchors.fill: parent }

    onVisibleChanged: {
        if (!visible) return;
        problem = "";
        withPicture = false;
        // what you typed stays if it couldn't be sent
        if (step === "sent") { words.text = ""; topic = ""; }
        if (step !== "sending" && step !== "connect") step = "write";      // half way through connecting: carry on there
        statusProc.running = true;
        if (step === "write") words.forceActiveFocus();
    }
    onStepChanged: if (step === "sent") esc.forceActiveFocus(); else if (step === "connect") tokenField.focusInput()
    function send() {
        if (step === "sending") return;
        if (words.text.trim() === "") { problem = "Type a line about what went wrong."; words.forceActiveFocus(); return; }
        problem = "";
        step = "sending";
        var c = ["facet-report", "quick-send", topic, words.text.trim()];
        if (withPicture && Ui.reportPicture !== "") c.push(Ui.reportPicture);
        sendProc.command = c;
        sendProc.running = true;
    }
    function answer(txt) {
        var r = null;
        try { r = JSON.parse(txt); } catch (e) {}
        if (r && r.ok) {
            viaBrowser = r.browser === true;
            number = r.number || 0;
            step = "sent";
            if (viaBrowser) Ui.reportQuick = false;      // the page is open in Chrome
            return;
        }
        step = "write";
        var why = r ? r.why : "";
        if (why === "expired") { connected = false; problem = "GitHub needs connecting again. Then press Send."; step = "connect"; }
        else problem = why === "offline" ? "Couldn't reach GitHub. Your words are kept: try again when you're online."
                     : why === "keyring" ? "Your keyring is locked, so it couldn't be sent. Unlock it and try again."
                     : "It couldn't be sent. Try again in a moment.";
    }

    Process {
        id: statusProc
        command: ["/usr/libexec/facet/reports.py", "status"]
        stdout: StdioCollector { onStreamFinished: { try { win.connected = JSON.parse(text).connected === true; } catch (e) { win.connected = false; } } }
    }
    Process {
        id: sendProc
        stdout: StdioCollector { onStreamFinished: win.answer(text) }
    }
    Process {
        id: connectProc
        property string secret: ""
        command: ["/usr/libexec/facet/reports.py", "connect"]
        stdinEnabled: true
        onStarted: { write(secret + "\n"); secret = ""; stdinEnabled = false; }
        stdout: StdioCollector {
            onStreamFinished: {
                var r = null;
                try { r = JSON.parse(text); } catch (e) {}
                if (r && r.ok) { win.connected = true; win.problem = ""; tokenField.text = ""; win.step = "write"; words.forceActiveFocus(); }
                else win.problem = r && r.message ? r.message : "That didn't work. Try again.";
            }
        }
        onExited: stdinEnabled = true
    }

    // click outside: close (never while it's being sent)
    MouseArea { anchors.fill: parent; onClicked: if (!win.aside) Ui.reportQuick = false }

    LiftCard {          // 5.0: rises out of the taskbar's line of light
        id: card
        strong: true
        revealed: win.visible
        revealOrigin: Item.BottomRight
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: lifted ? 34 : Theme.gap + 4
        anchors.bottomMargin: Theme.barHeight + Theme.gap + gap
        width: Math.min(win.width - 24, 560)
        height: col.implicitHeight + 48

        MouseArea { anchors.fill: parent }
        Item { id: esc; Keys.onEscapePressed: Ui.reportQuick = false }      // for when there's nothing to type in

        ColumnLayout {
            id: col
            x: 26
            y: 24
            width: parent.width - 52
            spacing: 16

            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Icon { facet: win.done ? "check" : "bug"; size: 24; tint: win.done ? Theme.good : Theme.text }
                Text {
                    Layout.fillWidth: true
                    text: win.step === "sent" ? "Sent. Thank you!" : win.step === "connect" ? "Connect GitHub once" : "What went wrong?"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                }
                IconButton {
                    implicitWidth: 36
                    implicitHeight: 36
                    facet: "close"
                    iconSize: 16
                    tint: Theme.text
                    onClicked: Ui.reportQuick = false
                }
            }

            // ── write ──
            Flow {
                visible: win.step === "write" || win.step === "sending"
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: [
                        { label: "Sound", facet: "sound" }, { label: "Screen", facet: "display" }, { label: "A game", facet: "controller" },
                        { label: "An app", facet: "apps" }, { label: "Internet", facet: "internet" }, { label: "Something else", facet: "more" }
                    ]
                    delegate: Rectangle {
                        id: chip
                        required property var modelData
                        readonly property bool on: win.topic === modelData.label
                        width: chipRow.implicitWidth + 26
                        height: 38
                        radius: Theme.cornerR(10, 3)
                        color: on ? Theme.acc(0.24) : chipMouse.containsMouse ? Theme.hover : Theme.field
                        border.width: 1
                        border.color: on ? Theme.lit(0.7) : Theme.edge
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                        Row {
                            id: chipRow
                            anchors.centerIn: parent
                            spacing: 8
                            Icon { anchors.verticalCenter: parent.verticalCenter; facet: chip.modelData.facet; size: 17; tint: Theme.text }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: chip.modelData.label; color: Theme.text; font.family: Theme.font; font.pixelSize: 16 }
                        }
                        MouseArea {
                            id: chipMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { win.topic = chip.on ? "" : chip.modelData.label; words.forceActiveFocus(); }
                        }
                    }
                }
            }
            Rectangle {
                visible: win.step === "write" || win.step === "sending"
                Layout.fillWidth: true
                implicitHeight: 108
                radius: Theme.cornerR(12, 4)
                color: Theme.field
                border.width: words.activeFocus ? 1.5 : 1
                border.color: words.activeFocus ? Theme.acc(0.8) : Theme.edge
                Flickable {
                    id: wordsFlick
                    anchors.fill: parent
                    anchors.margins: 14
                    contentHeight: words.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    TextEdit {
                        id: words
                        width: wordsFlick.width
                        height: Math.max(implicitHeight, wordsFlick.height)
                        readOnly: win.step === "sending"
                        wrapMode: TextEdit.Wrap
                        textFormat: TextEdit.PlainText
                        color: Theme.text
                        selectionColor: Theme.accent
                        font.family: Theme.font
                        font.pixelSize: 17
                        onCursorRectangleChanged: {
                            if (words.cursorRectangle.y < wordsFlick.contentY) wordsFlick.contentY = words.cursorRectangle.y;
                            else if (words.cursorRectangle.y + words.cursorRectangle.height > wordsFlick.contentY + wordsFlick.height)
                                wordsFlick.contentY = words.cursorRectangle.y + words.cursorRectangle.height - wordsFlick.height;
                        }
                        Keys.onEscapePressed: if (win.step !== "sending") Ui.reportQuick = false
                        Keys.onPressed: event => {
                            if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ControlModifier)) { win.send(); event.accepted = true; }
                        }
                        Text {
                            visible: words.text === ""
                            text: "Like: no sound from my headset after I woke the PC up"
                            color: Theme.faint
                            font: words.font
                            width: parent.width
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }
            Rectangle {
                visible: win.step === "write" || win.step === "sending"
                Layout.fillWidth: true
                implicitHeight: 88
                radius: Theme.cornerR(12, 4)
                color: Theme.over(0.04)
                opacity: Ui.reportPicture !== "" && win.connected ? 1 : 0.6
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 14
                    Rectangle {
                        Layout.preferredWidth: 153
                        Layout.preferredHeight: 64
                        color: Theme.shade(0.3)
                        border.width: 1
                        border.color: win.withPicture ? Theme.lit(0.8) : Theme.edge
                        clip: true
                        Image {
                            anchors.fill: parent
                            anchors.margins: 1
                            source: Ui.reportPicture !== "" ? "file://" + Ui.reportPicture : ""
                            fillMode: Image.PreserveAspectCrop
                            opacity: win.withPicture ? 1 : 0.5
                            cache: false
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        Text { text: "Picture of your screen"; color: Theme.text; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.DemiBold }
                        Text {
                            Layout.fillWidth: true
                            text: Ui.reportPicture === "" ? "Couldn't take one this time" : !win.connected ? "Works once GitHub is connected"
                                : win.withPicture ? "Anyone can see it: reports are public" : "Off unless you turn it on"
                            color: win.withPicture ? Theme.warn : Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 14
                            wrapMode: Text.WordWrap
                        }
                    }
                    FSwitch {
                        checked: win.withPicture
                        enabled2: Ui.reportPicture !== "" && win.connected && win.step === "write"
                        onToggled: on => win.withPicture = on
                    }
                }
            }
            RowLayout {
                visible: win.step === "write" || win.step === "sending"
                Layout.fillWidth: true
                spacing: 9
                Icon { facet: "shield-ok"; size: 16; tint: Theme.good }
                Text { Layout.fillWidth: true; text: "Your name, passwords and network are taken out first."; color: Theme.dim; font.family: Theme.font; font.pixelSize: 15; wrapMode: Text.WordWrap }
            }

            // ── connect ──
            Repeater {
                model: win.step !== "connect" ? [] : [
                    "Press Open GitHub. The page is already filled in.",
                    "Under Repository access, pick Only select repositories, then facet-os.",
                    "Press Generate token at the bottom, copy it, and paste it here."
                ]
                delegate: RowLayout {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    spacing: 12
                    Rectangle {
                        Layout.alignment: Qt.AlignTop
                        implicitWidth: 26; implicitHeight: 26
                        radius: Theme.cornerR(13, 3)
                        color: Theme.acc(0.24)
                        border.width: 1
                        border.color: Theme.lit(0.5)
                        Text { anchors.centerIn: parent; text: index + 1; color: Theme.text; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold }
                    }
                    Text { Layout.fillWidth: true; text: modelData; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; wrapMode: Text.WordWrap }
                }
            }
            FField {
                id: tokenField
                visible: win.step === "connect"
                Layout.fillWidth: true
                implicitHeight: 42
                password: true
                icon: "key"
                placeholder: "Paste it here"
                closesPanels: false
                onEscaped: Ui.reportQuick = false
                onAccepted: win.connect()
            }
            Text {
                visible: win.step === "connect"
                Layout.fillWidth: true
                text: "It can only read and write Alloy bug reports, nothing else. It stays in this PC's keyring and lasts a year."
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 15
                wrapMode: Text.WordWrap
            }

            // ── sent ──
            Text {
                visible: win.step === "sent"
                Layout.fillWidth: true
                text: "Reports are looked at every Tuesday at 1 am. You'll get a pop-up when this one is fixed."
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 17
                wrapMode: Text.WordWrap
            }

            Text {
                visible: win.problem !== ""
                Layout.fillWidth: true
                text: win.problem
                textFormat: Text.PlainText
                color: Theme.warn
                font.family: Theme.font
                font.pixelSize: 15
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text {
                    visible: win.step === "write" || win.step === "sending"
                    text: win.connected ? (win.withPicture ? "See the words that are sent" : "See what's sent") : "Connect GitHub once"
                    color: linkMouse.containsMouse ? Theme.text : win.connected ? Theme.dim : Theme.accentLight
                    font.family: Theme.font
                    font.pixelSize: 15
                    MouseArea {
                        id: linkMouse
                        anchors.fill: parent
                        anchors.margins: -8
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (win.step === "sending") return;
                            win.problem = "";
                            if (!win.connected) { win.step = "connect"; return; }
                            Ui.run(["facet-report", "quick-review", win.topic, words.text.trim()]);
                            Ui.reportQuick = false;
                        }
                    }
                }
                Item { Layout.fillWidth: true }
                FButton {
                    visible: win.step === "connect"
                    implicitHeight: 42
                    text: "Open GitHub"
                    onClicked: Ui.run(["facet-chrome", "https://github.com/settings/personal-access-tokens/new?name=Alloy%20bug%20reports&description=Lets%20Alloy%20OS%20send%20bug%20reports&target_name=seymour6000-beep&expires_in=366&issues=write"])
                }
                FButton {
                    implicitHeight: 42
                    visible: win.step !== "sending"
                    text: win.step === "connect" ? "Back" : win.step === "sent" ? "Your reports" : "Cancel"
                    onClicked: {
                        if (win.step === "connect") { win.problem = ""; win.step = "write"; words.forceActiveFocus(); }
                        else if (win.step === "sent") Ui.openReports();
                        else Ui.reportQuick = false;
                    }
                }
                FButton {
                    implicitHeight: 42
                    implicitWidth: 112
                    primary: true
                    enabled2: win.step !== "sending" && !connectProc.running
                    text: win.step === "sending" ? "Sending…" : win.step === "connect" ? (connectProc.running ? "Checking…" : "Connect") : win.step === "sent" ? "Done" : "Send"
                    onClicked: {
                        if (win.step === "connect") win.connect();
                        else if (win.step === "sent") Ui.reportQuick = false;
                        else win.send();
                    }
                }
            }
        }
    }
    function connect() {
        if (connectProc.running) return;
        if (tokenField.text.trim() === "") { problem = "Paste the token first."; return; }
        problem = "";
        connectProc.secret = tokenField.text.trim().split(/\s/)[0];
        connectProc.running = true;
    }
}
