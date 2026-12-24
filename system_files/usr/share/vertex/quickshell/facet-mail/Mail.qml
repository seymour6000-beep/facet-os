import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Facet Mail (1.5.0): your Gmail in Facet's glass look. Folders on the left,
// messages in the middle, the open message on the right. Mail is shown as
// plain text: nothing inside an email is loaded or run (no tracking images,
// no scripts). Talks to /usr/libexec/facet/mail.py.
FloatingWindow {
    id: win

    property string mailto: ""
    property var accounts: []
    property string account: ""
    property var folders: []
    property string folder: "INBOX"
    property var messages: []
    property var current: null          // the open message
    property bool loading: false
    property string status: ""
    property bool adding: false
    property bool composing: false
    property bool sending: false
    property string replyId: ""
    property string search: ""
    property int listSerial: 0          // only the newest answer counts
    property bool discardAsked: false
    property string startBody: ""

    readonly property bool hasAccount: accounts.length > 0

    title: composing ? "New message — Vertex Mail" : (current ? current.subject + " — Vertex Mail" : "Vertex Mail")
    implicitWidth: 1500
    implicitHeight: 900
    color: Theme.room

    onVisibleChanged: if (!visible) Qt.quit()
    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: if (!win.visible) Qt.quit()
    }

    Component.onCompleted: loadAccounts()

    // ---- talking to the mail helper ----
    Component {
        id: callComp
        Process {
            id: proc
            property var done: null
            property string input: ""
            stdinEnabled: input !== ""
            onRunningChanged: {
                if (running && input !== "") { write(input); stdinEnabled = false; }
            }
            stdout: StdioCollector {
                onStreamFinished: {
                    var r = null;
                    try { r = JSON.parse(this.text); } catch (e) { r = { ok: false, message: "Something went wrong." }; }
                    if (proc.done) proc.done(r);
                    proc.destroy();
                }
            }
        }
    }
    function call(args, input, done) {
        var p = callComp.createObject(win, { command: ["/usr/libexec/facet/mail.py"].concat(args), input: input || "", done: done });
        p.running = true;
    }

    function loadAccounts(show) {
        call(["accounts"], "", function (r) {
            win.accounts = r.accounts || [];
            if (win.accounts.length > 0) {
                win.useAccount(show && win.accounts.some(a => a.email === show) ? show : win.accounts[0].email);
                if (win.mailto !== "") { compose(win.mailto, "", "", ""); win.mailto = ""; }
            } else {
                win.adding = true;
            }
        });
    }
    function useAccount(email) {
        account = email;
        search = "";
        searchField.text = "";
        call(["folders", email], "", function (r) { win.folders = r.folders || []; });
        openFolder("INBOX");
    }
    function openFolder(id) {
        folder = id;
        current = null;
        messages = [];
        loading = true;
        status = "";
        var my = ++listSerial;
        call(search !== "" ? ["search", account, id, search] : ["list", account, id, "80"], "", function (r) {
            if (my !== win.listSerial) return;
            win.loading = false;
            if (r.ok) win.messages = r.messages || [];
            else { win.messages = []; win.status = r.message || ""; }
        });
    }
    function openMessage(item) {
        status = "";
        var my = listSerial;
        current = { uid: item.uid, subject: item.subject, from: item.from, date: item.date, body: "", loading: true, attachments: [] };
        call(["read", account, folder, item.uid], "", function (r) {
            // you've moved on to another message or folder since
            if (my !== win.listSerial || !win.current || win.current.uid !== item.uid) return;
            if (r.ok) {
                r.loading = false;
                win.current = r;
                var list = win.messages.slice();
                for (var i = 0; i < list.length; i++) if (list[i].uid === item.uid) { list[i] = Object.assign({}, list[i], { unread: false }); }
                win.messages = list;
            } else {
                win.current = null;
                win.status = r.message || "";
            }
        });
    }
    function compose(to, subject, body, replyTo) {
        toField.text = to;
        ccField.text = "";
        subjectField.text = subject;
        bodyArea.text = body;
        startBody = bodyArea.text;
        replyId = replyTo || "";
        composing = true;
        discardAsked = false;
        status = "";
        if (to === "") toField.focusIt(); else bodyArea.focusIt();
    }
    function closeCompose() {
        if (sending) return;
        if (!discardAsked && bodyArea.text !== startBody && bodyArea.text.trim() !== "") {
            discardAsked = true;
            status = "This message isn't sent. Press × again to throw it away.";
            return;
        }
        composing = false;
        status = "";
    }
    function quoted(item) {
        return "\n\n" + "On " + niceDate(item.date) + ", " + item.from.name + " wrote:\n> " + String(item.body || "").split("\n").join("\n> ");
    }
    function reply(all) {
        if (!current || current.loading) return;
        var subj = current.subject.toLowerCase().indexOf("re:") === 0 ? current.subject : "Re: " + current.subject;
        var to = current.reply_to || current.from.address;
        compose(to, subj, quoted(current), current.message_id);
        if (all) {
            var skip = {};
            skip[to.toLowerCase()] = skip[account.toLowerCase()] = true;
            ccField.text = (current.others || []).filter(function (a) {
                var k = a.toLowerCase(), first = !skip[k];
                skip[k] = true;
                return first;
            }).join(", ");
        }
    }
    function forward() {
        if (!current || current.loading) return;
        var files = (current.attachments || []).length;
        compose("", "Fwd: " + current.subject, "\n\n---------- Forwarded message ----------\nFrom: " + current.from.name
                + " <" + current.from.address + ">\nSubject: " + current.subject + "\n\n" + current.body, "");
        if (files > 0) status = "The attached " + (files === 1 ? "file isn't" : "files aren't") + " forwarded, just the text.";
    }
    function send() {
        if (sending) return;
        sending = true;
        status = "Sending…";
        var req = JSON.stringify({ to: toField.text, cc: ccField.text, subject: subjectField.text, body: bodyArea.text, in_reply_to: replyId });
        call(["send", account], req, function (r) {
            win.sending = false;
            win.status = r.message || "";
            if (r.ok) { win.composing = false; if (win.folder === "[Gmail]/Sent Mail") openFolder(win.folder); }
        });
    }
    function niceDate(iso) {
        if (!iso) return "";
        var when = new Date(iso);
        var today = new Date();
        if (when.toDateString() === today.toDateString()) return Qt.formatTime(when, Theme.timeFormat);
        if (when.getFullYear() === today.getFullYear()) return Qt.formatDate(when, "MMM d");
        return Qt.formatDate(when, "MMM d, yyyy");
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.themeName === "dark" ? "#111830" : Theme.win }
            GradientStop { position: 1; color: Theme.room }
        }
    }

    // =============================================================== add account
    Item {
        anchors.fill: parent
        visible: win.adding

        Glass {
            anchors.centerIn: parent
            width: 560
            height: addCol.implicitHeight + 64
            radius: Theme.radius
            strong: true
            revealed: win.adding

            ColumnLayout {
                id: addCol
                anchors.fill: parent
                anchors.margins: 32
                spacing: 14

                RowLayout {
                    spacing: 12
                    Icon { facet: "mail"; size: 30 }
                    Text {
                        text: win.hasAccount ? "Add a Gmail account" : "Welcome to Vertex Mail"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 22
                        font.weight: Font.DemiBold
                    }
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: "Vertex Mail uses a Google app password: a 16-letter password just for Vertex Mail, so it never sees your real Google password. "
                          + "Make one on Google's page (2-Step Verification must be on), then paste it here. Outlook and Hotmail are coming in a later update."
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 14
                    lineHeight: 1.25
                }
                RowLayout {
                    spacing: 10
                    Rectangle {
                        implicitWidth: googleText.implicitWidth + 32
                        implicitHeight: 40
                        radius: Theme.cornerR(20, 5)
                        color: googleMouse.containsMouse ? Theme.hover : Theme.over(0.08)
                        border.width: 1
                        border.color: Theme.edge
                        Text {
                            id: googleText
                            anchors.centerIn: parent
                            text: "Open Google's app password page"
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 13
                        }
                        MouseArea {
                            id: googleMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached(["xdg-open", "https://myaccount.google.com/apppasswords"])
                        }
                    }
                }
                MailField { id: addEmail; Layout.fillWidth: true; placeholder: "you@gmail.com" }
                MailField {
                    id: addPass
                    Layout.fillWidth: true
                    placeholder: "App password (16 letters)"
                    echoMode: TextInput.Password
                    onAccepted: addBtn.go()
                }
                Text {
                    Layout.fillWidth: true
                    visible: win.status !== ""
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    text: win.status
                    color: win.status.indexOf("added") > 0 ? Theme.good : Theme.warn
                    font.family: Theme.font
                    font.pixelSize: 13
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        visible: win.hasAccount
                        implicitWidth: 100
                        implicitHeight: 42
                        radius: Theme.cornerR(21, 6)
                        color: cancelMouse.containsMouse ? Theme.hover : "transparent"
                        border.width: 1
                        border.color: Theme.edge
                        Text { anchors.centerIn: parent; text: "Cancel"; color: Theme.text; font.family: Theme.font; font.pixelSize: 14 }
                        MouseArea { id: cancelMouse; anchors.fill: parent; hoverEnabled: true; onClicked: { win.adding = false; win.status = ""; } }
                    }
                    Rectangle {
                        id: addBtn
                        property bool busy: false
                        function go() {
                            if (busy) return;
                            busy = true;
                            win.status = "Checking with Gmail…";
                            win.call(["add-gmail", addEmail.text], addPass.text, function (r) {
                                addBtn.busy = false;
                                win.status = r.message || "";
                                if (r.ok) { addPass.text = ""; win.adding = false; win.status = ""; win.loadAccounts(addEmail.text.trim().toLowerCase()); addEmail.text = ""; }
                            });
                        }
                        implicitWidth: 150
                        implicitHeight: 42
                        radius: Theme.cornerR(21, 6)
                        opacity: busy ? 0.6 : 1
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Theme.accent }
                            GradientStop { position: 1; color: Theme.accent2 }
                        }
                        Text { anchors.centerIn: parent; text: "Add account"; color: "white"; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: addBtn.go() }
                    }
                }
            }
        }
    }

    // =============================================================== mail
    Item {
        anchors.fill: parent
        visible: win.hasAccount && !win.adding

        // ---- folders ----
        Column {
            id: rail
            x: 18
            y: 18
            width: 220
            spacing: 4

            Row {
                spacing: 10
                Icon { facet: "mail"; size: 24; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    text: "Mail"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                }
            }
            Item { width: 1; height: 6 }
            Rectangle {
                width: rail.width
                height: 44
                radius: Theme.cornerR(22, 6)
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Theme.accent }
                    GradientStop { position: 1; color: Theme.accent2 }
                }
                Row {
                    anchors.centerIn: parent
                    spacing: 8
                    Icon { facet: "compose"; size: 18; anchors.verticalCenter: parent.verticalCenter }
                    Text { text: "New message"; color: "white"; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.compose("", "", "", "") }
            }
            Item { width: 1; height: 8 }
            Repeater {
                model: win.folders
                Rectangle {
                    required property var modelData
                    readonly property bool here: win.folder === modelData.id
                    width: rail.width
                    height: 38
                    radius: Theme.cornerR(12, 4)
                    color: here ? Theme.pressed : (fMouse.containsMouse ? Theme.hover : "transparent")
                    Rectangle {
                        visible: parent.here
                        width: 3
                        height: 16
                        radius: 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.accent
                    }
                    Text {
                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: modelData.name
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 14
                    }
                    MouseArea { id: fMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { win.search = ""; searchField.text = ""; win.openFolder(modelData.id); } }
                }
            }
        }
        Column {
            x: 18
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 18
            width: 220
            spacing: 6
            Repeater {
                model: win.accounts
                Text {
                    required property var modelData
                    width: rail.width
                    elide: Text.ElideMiddle
                    text: modelData.email
                    textFormat: Text.PlainText
                    color: win.accounts.length > 1 && modelData.email === win.account ? Theme.text : Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 12
                    MouseArea {
                        anchors.fill: parent
                        enabled: win.accounts.length > 1
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: if (modelData.email !== win.account) win.useAccount(modelData.email)
                    }
                }
            }
            Row {
                spacing: 4
                Text {
                    text: "Add account"
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 12
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { win.status = ""; win.adding = true; } }
                }
                Text { text: "  ·  "; color: Theme.faint; font.pixelSize: 12 }
                Text {
                    text: removeConfirm ? "Really remove?" : "Remove"
                    property bool removeConfirm: false
                    color: removeConfirm ? Theme.bad : Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 12
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!parent.removeConfirm) { parent.removeConfirm = true; return; }
                            parent.removeConfirm = false;
                            win.call(["remove", win.account], "", function (r) { win.messages = []; win.current = null; win.loadAccounts(); });
                        }
                    }
                }
            }
        }

        // ---- message list ----
        Item {
            id: listPane
            anchors.left: rail.right
            anchors.leftMargin: 18
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(420, Math.min(560, parent.width * 0.3))

            RowLayout {
                id: listHead
                x: 0
                y: 18
                width: parent.width
                spacing: 8
                MailField {
                    id: searchField
                    Layout.fillWidth: true
                    placeholder: "Search mail"
                    onAccepted: { win.search = text.trim(); win.openFolder(win.folder); }
                }
                IconButton { facet: "update"; onClicked: win.openFolder(win.folder) }
            }

            ListView {
                id: list
                anchors.top: listHead.bottom
                anchors.topMargin: 12
                anchors.bottom: parent.bottom
                width: parent.width
                clip: true
                spacing: 4
                model: win.messages
                boundsBehavior: Flickable.StopAtBounds
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool open: win.current !== null && win.current.uid === modelData.uid
                    width: list.width
                    height: 74
                    radius: Theme.cornerR(12, 4)
                    color: open ? Theme.pressed : (rowMouse.containsMouse ? Theme.hover : Theme.over(0.03))
                    border.width: open ? 1 : 0
                    border.color: Theme.acc(0.5)
                    Rectangle {
                        visible: modelData.unread
                        x: 8
                        y: rowCol.y + 5
                        width: 7
                        height: 7
                        radius: 4
                        color: Theme.accent
                    }
                    Column {
                        id: rowCol
                        x: 24
                        y: Math.round((parent.height - height) / 2)
                        width: parent.width - 36
                        spacing: 4
                        RowLayout {
                            width: parent.width
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: win.folder === "[Gmail]/Sent Mail" ? "To: " + modelData.to : modelData.from.name
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 14
                                font.weight: modelData.unread ? Font.DemiBold : Font.Normal
                            }
                            Text {
                                text: win.niceDate(modelData.date)
                                color: Theme.faint
                                font.family: Theme.font
                                font.pixelSize: 12
                            }
                        }
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: modelData.subject
                            textFormat: Text.PlainText
                            color: modelData.unread ? Theme.text : Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 13
                        }
                    }
                    MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.openMessage(modelData) }
                }
            }
            Text {
                anchors.centerIn: list
                width: list.width - 40
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: win.messages.length === 0
                textFormat: Text.PlainText
                text: win.loading ? "Getting your mail…" : (win.status !== "" ? win.status : (win.search !== "" ? "Nothing matches \"" + win.search + "\"" : "No mail here"))
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 14
            }
        }

        // ---- reading pane ----
        Item {
            id: readPane
            anchors.left: listPane.right
            anchors.leftMargin: 18
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.top: parent.top
            anchors.topMargin: 18
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 18

            Glass {
                anchors.fill: parent
                radius: Theme.radius
                revealed: true
            }
            Column {
                anchors.centerIn: parent
                visible: win.current === null
                spacing: 10
                Icon { facet: "mail"; size: 48; anchors.horizontalCenter: parent.horizontalCenter }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: win.status !== "" && win.messages.length > 0 ? win.status : "Pick a message to read it"
                    textFormat: Text.PlainText
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 15
                }
            }
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 28
                visible: win.current !== null
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: win.current ? win.current.subject : ""
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Rectangle {
                        implicitWidth: 40
                        implicitHeight: 40
                        radius: 20
                        gradient: Gradient {
                            GradientStop { position: 0; color: Theme.accent }
                            GradientStop { position: 1; color: Theme.accent2 }
                        }
                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: win.current ? String(win.current.from.name || "?").charAt(0).toUpperCase() : ""
                            color: "white"
                            font.family: Theme.font
                            font.pixelSize: 17
                            font.weight: Font.Bold
                        }
                    }
                    Column {
                        Layout.fillWidth: true
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: win.current ? win.current.from.name : ""
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                        }
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: win.current ? win.current.from.address + "  ·  " + win.niceDate(win.current.date) : ""
                            color: Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                    }
                    IconButton { facet: "reply"; onClicked: win.reply(false) }
                    IconButton { facet: "reply-all"; onClicked: win.reply(true) }
                    IconButton { facet: "forward"; onClicked: win.forward() }
                }
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.edge }

                Flickable {
                    id: bodyFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentHeight: bodyText.implicitHeight + 20
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    TextEdit {
                        id: bodyText
                        width: bodyFlick.width
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        textFormat: TextEdit.PlainText
                        text: win.current ? (win.current.loading ? "Opening…" : win.current.body) : ""
                        color: Theme.text
                        selectionColor: Theme.accent
                        font.family: Theme.font
                        font.pixelSize: 15
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 8
                    visible: win.current !== null && (win.current.attachments || []).length > 0
                    Repeater {
                        model: win.current ? (win.current.attachments || []) : []
                        Rectangle {
                            required property var modelData
                            required property int index
                            width: attRow.implicitWidth + 24
                            height: 38
                            radius: Theme.cornerR(19, 5)
                            color: attMouse.containsMouse ? Theme.hover : Theme.over(0.06)
                            border.width: 1
                            border.color: Theme.edge
                            Row {
                                id: attRow
                                anchors.centerIn: parent
                                spacing: 8
                                Icon { facet: "files"; size: 16; anchors.verticalCenter: parent.verticalCenter }
                                Text {
                                    width: Math.min(implicitWidth, 420)
                                    elide: Text.ElideMiddle
                                    textFormat: Text.PlainText
                                    text: modelData.name + "  (" + Math.max(1, Math.round(modelData.size / 1024)) + " KB)"
                                    color: Theme.text
                                    font.family: Theme.font
                                    font.pixelSize: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                            MouseArea {
                                id: attMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.call(["attachment", win.account, win.folder, win.current.uid, String(index)], "", function (r) {
                                    win.status = r.ok ? "Saved to Downloads" : (r.message || "");
                                    if (r.ok) Quickshell.execDetached(["dolphin", "--select", r.path]);
                                })
                            }
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: win.status !== "" && !win.composing
                    text: win.status
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 12
                }
            }
        }
    }

    // =============================================================== compose
    Item {
        anchors.fill: parent
        visible: win.composing
        z: 20

        Rectangle { anchors.fill: parent; color: Qt.rgba(0.02, 0.03, 0.06, 0.55) }
        MouseArea { anchors.fill: parent }

        Glass {
            anchors.centerIn: parent
            width: Math.min(parent.width - 80, 900)
            height: Math.min(parent.height - 80, 720)
            radius: Theme.radius
            strong: true
            revealed: win.composing

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 26
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: win.replyId !== "" ? "Reply" : "New message"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 20
                        font.weight: Font.DemiBold
                    }
                    IconButton { facet: "close"; onClicked: win.closeCompose() }
                }
                MailField { id: toField; Layout.fillWidth: true; placeholder: "To" }
                MailField { id: ccField; Layout.fillWidth: true; placeholder: "Cc (optional)" }
                MailField { id: subjectField; Layout.fillWidth: true; placeholder: "Subject" }
                MailArea { id: bodyArea; Layout.fillWidth: true; Layout.fillHeight: true; placeholder: "Write your message" }
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: win.status
                        color: win.status === "Sent" ? Theme.good : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        implicitWidth: 130
                        implicitHeight: 44
                        radius: Theme.cornerR(22, 6)
                        opacity: win.sending ? 0.6 : 1
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Theme.accent }
                            GradientStop { position: 1; color: Theme.accent2 }
                        }
                        Row {
                            anchors.centerIn: parent
                            spacing: 8
                            Icon { facet: "send"; size: 18; anchors.verticalCenter: parent.verticalCenter }
                            Text { text: "Send"; color: "white"; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; enabled: !win.sending; onClicked: win.send() }
                    }
                }
            }
        }
    }
}
