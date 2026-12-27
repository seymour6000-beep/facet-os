import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import Quickshell.Wayland

// 5.1: "Enter your password", when something needs it (installing, changing the
// system, mounting a disk). Until 5.0 this was KDE's window. The shell is the
// desktop's password helper (polkit agent): polkit checks the password, this only
// asks for it and passes it on. It is never kept or written anywhere.
// Loaded from shell.qml through a LazyLoader; if it can't take the job, KDE's helper is started
// instead (polkit-fallback), so there is always one.
Scope {
    id: root
    // CI's picture of it: no real question behind it
    readonly property bool demo: Quickshell.env("FACET_DEMO") === "1"
    property bool demoOpen: false
    QtObject {
        id: demoFlow
        property string message: "Authentication is required to change software settings"
        property string actionId: "org.example.demo"
        property string inputPrompt: "Password: "
        property string supplementaryMessage: ""
        property bool supplementaryIsError: false
        property bool isResponseRequired: true
        property bool responseVisible: false
        property bool failed: false
        property bool isCompleted: false
        property var identities: []
        property var selectedIdentity: null
        signal authenticationFailed()
        function submit(t) { failed = true; authenticationFailed(); }
        function cancelAuthenticationRequest() { root.demoOpen = false; }
    }

    // One question at a time. A second one that arrives while you're typing is turned down
    // (its app can ask again), as KDE's window does: Quickshell 0.3 would drop the first
    // one without an answer, and the app that asked it would wait for ever.
    property var current: null
    PolkitAgent {
        id: agent
        onAuthenticationRequestStarted: {
            if (root.current && !root.current.isCompleted) agent.flow.cancelAuthenticationRequest();
            else root.current = agent.flow;
        }
    }
    readonly property var flow: demo && demoOpen ? demoFlow : current
    readonly property bool open: flow !== null && flow !== undefined
    property bool wrong: false
    property bool more: false
    property bool gaveUp: false

    function useKde() {
        gaveUp = true;
        Quickshell.execDetached(["/usr/libexec/facet/polkit-fallback"]);
    }
    // someone else has the job already (KDE's helper from before an update), or polkit isn't there
    Timer { running: true; interval: 8000; onTriggered: if (!agent.isRegistered && !root.gaveUp) root.useKde() }

    IpcHandler {
        target: "password"
        function demo(): void { root.demoOpen = root.demo; }
        function close(): void { root.demoOpen = false; }
        function registered(): bool { return agent.isRegistered; }
    }

    Connections {
        target: root.open ? root.flow : null
        ignoreUnknownSignals: true
        function onAuthenticationFailed() { root.wrong = true; pw.text = ""; if (!Theme.reduceMotion) shake.restart(); focusSoon.restart(); }
        function onIsCompletedChanged() { if (root.current && root.current.isCompleted) root.current = null; }
        function onIsResponseRequiredChanged() { if (root.flow && root.flow.isResponseRequired) focusSoon.restart(); }
    }
    Timer { id: focusSoon; interval: 1; onTriggered: pw.forceActiveFocus() }

    function submit() {
        if (!open || !flow.isResponseRequired) return;
        wrong = false;
        var t = pw.text;
        pw.text = "";
        flow.submit(t);
    }
    function cancel() { pw.text = ""; if (open) flow.cancelAuthenticationRequest(); }
    // polkit's wording for "run a program": what it is in plain words
    function plain(f) {
        var t = String(f.message || "");
        if (f.actionId === "org.freedesktop.policykit.exec") {
            var prog = t.split("/").length > 1 ? t.substring(t.indexOf("/")).split(/[^A-Za-z0-9_.+\/-]/)[0] : "";      // the first path in it
            return prog !== "" ? "To run “" + prog.substring(prog.lastIndexOf("/") + 1) + "” as administrator." : t;
        }
        return t.replace(/^(Authentication is (required|needed) to |Enter your password to )/i, "To ").replace(/^To (\w)/, (a, c) => "To " + c) + (/[.!?]$/.test(t) || t === "" ? "" : ".");
    }

    PanelWindow {
        id: win
        visible: root.open
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "facet-password"
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        onVisibleChanged: { pw.text = ""; root.wrong = false; root.more = false; if (visible) focusSoon.restart(); }

        // clicks outside do nothing: a password question isn't closed by accident
        Rectangle { anchors.fill: parent; color: Qt.rgba(0.01, 0.015, 0.04, 0.45); MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: pw.forceActiveFocus() } }

        VCard {
            id: card
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -Math.round(Ui.oskHeight / 2)
            width: 500
            height: col.implicitHeight + 52
            strong: true
            facets: true
            cut: Theme.cutFor(Theme.cornerStyle, false) > 0 ? 16 : 0
            radius: 20

            ColumnLayout {
                id: col
                x: 28
                y: 26
                width: parent.width - 56
                spacing: 16
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16
                    Rectangle {
                        Layout.preferredWidth: 46
                        Layout.preferredHeight: 46
                        Layout.alignment: Qt.AlignTop
                        radius: Theme.cornerR(13, 3)
                        color: Theme.acc(0.18)
                        border.width: 1
                        border.color: Theme.lit(0.4)
                        Icon { anchors.centerIn: parent; facet: "lock"; size: 22; tint: Theme.accentLight }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: "Enter your password"; color: Theme.text; font.family: Theme.font; font.pixelSize: 19; font.weight: Font.DemiBold }
                        Text {
                            Layout.fillWidth: true
                            text: root.open ? root.plain(root.flow) : ""
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            maximumLineCount: 5
                            elide: Text.ElideRight
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 14
                        }
                    }
                }

                // whose password (only when there's a choice)
                Flow {
                    visible: root.open && root.flow.identities.length > 1
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: root.open && root.flow.identities.length > 1 ? root.flow.identities : []
                        delegate: Rectangle {
                            id: who
                            required property var modelData
                            readonly property bool on: root.open && root.flow.selectedIdentity === modelData
                            width: whoText.implicitWidth + 24
                            height: 32
                            radius: Theme.cornerR(9, 2)
                            color: on ? Theme.acc(0.3) : whoMouse.containsMouse ? Theme.hover : Theme.field
                            border.width: 1
                            border.color: on ? Theme.lit(0.5) : Theme.edge
                            Text { id: whoText; anchors.centerIn: parent; text: who.modelData.displayName || who.modelData.string || ""; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 13 }
                            MouseArea { id: whoMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (!who.on) { root.wrong = false; pw.text = ""; root.flow.selectedIdentity = who.modelData; root.wrong = false; } }
                        }
                    }
                }

                // the password, held in the line of light
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 50
                    transform: Translate { id: nudge }
                    SequentialAnimation {
                        id: shake
                        NumberAnimation { target: nudge; property: "x"; to: -9; duration: 45 }
                        NumberAnimation { target: nudge; property: "x"; to: 8; duration: 70 }
                        NumberAnimation { target: nudge; property: "x"; to: -5; duration: 60 }
                        NumberAnimation { target: nudge; property: "x"; to: 0; duration: 60 }
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.cornerR(11, 2)
                        color: Theme.field
                        border.width: 1
                        border.color: root.wrong ? Theme.bad : Theme.halo ? Theme.edge : Theme.acc(0.6)
                    }
                    HaloLine { visible: Theme.halo && !root.wrong; y: parent.height - 1; width: parent.width }
                    TextInput {
                        id: pw
                        anchors.left: parent.left
                        anchors.right: eye.left
                        anchors.leftMargin: 16
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        echoMode: (root.open && root.flow.responseVisible) || eyeMouse.pressed ? TextInput.Normal : TextInput.Password
                        passwordCharacter: "•"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 17
                        font.letterSpacing: echoMode === TextInput.Password ? 4 : 0
                        clip: true
                        focus: true
                        onAccepted: root.submit()
                        Keys.onEscapePressed: root.cancel()
                    }
                    Text {
                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        visible: pw.text === ""
                        // "Password: " from the system, or what else it asks for (a code from your phone)
                        text: !root.open ? "" : !root.flow.isResponseRequired ? "Checking…" : String(root.flow.inputPrompt || "Password").replace(/:\s*$/, "")
                        textFormat: Text.PlainText
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 15
                    }
                    Item {
                        id: eye
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 26
                        height: 40
                        Icon { visible: pw.text !== ""; anchors.centerIn: parent; facet: eyeMouse.pressed ? "eye" : "eye-off"; size: 18; tint: eyeMouse.containsMouse ? Theme.text : Theme.dim }
                        MouseArea { id: eyeMouse; anchors.fill: parent; hoverEnabled: true; enabled: pw.text !== ""; cursorShape: Qt.PointingHandCursor }
                    }
                }

                Text {
                    readonly property string extra: root.open ? String(root.flow.supplementaryMessage || "") : ""
                    visible: root.wrong || extra !== ""
                    Layout.fillWidth: true
                    text: extra !== "" ? extra : "That password isn't right. Try again."
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: root.wrong || (root.open && root.flow.supplementaryIsError) ? Theme.bad : Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 13
                }
                Text {
                    visible: root.more
                    Layout.fillWidth: true
                    text: root.open ? root.flow.message + "\n" + root.flow.actionId : ""
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 12
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Text {
                        text: root.more ? "Use the backup window" : "Details"
                        color: detMouse.containsMouse ? Theme.text : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 13
                        font.underline: detMouse.containsMouse
                        MouseArea {
                            id: detMouse
                            anchors.fill: parent
                            anchors.margins: -8
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!root.more) { root.more = true; pw.forceActiveFocus(); return; }
                                root.cancel();
                                Ui.passwordByKde = true;        // shell.qml lets go of the job, then KDE's helper takes it
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    FButton { implicitHeight: 42; text: "Cancel"; onClicked: root.cancel() }
                    FButton { implicitHeight: 42; text: "OK"; primary: true; onClicked: root.submit() }
                }
            }
        }
    }
}
