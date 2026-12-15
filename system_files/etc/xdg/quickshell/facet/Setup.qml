import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "lib/logic.js" as Logic

// First-boot account setup: your name, a 4-digit PIN, and automatic sign-in.
// Opens on the first Facet login (before the Welcome tour), or any time with
// "Facet Account Setup" in the launcher / qs -c facet ipc call setup open.
PanelWindow {
    id: setup

    // Hidden while the password dialog is up, so it can take the keyboard.
    visible: Ui.setupOpen && Ui.splashDone && !saver.running
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-setup"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property int step: 0            // 0 name, 1 PIN, 2 confirm PIN, 3 sign-in option
    property string pin: ""
    property string entry: ""       // digits typed on the current PIN step
    property bool autoLogin: false   // 1.3.2: off unless you choose it
    property string error: ""

    onVisibleChanged: if (visible) focusStep()

    function focusStep() {
        if (step === 0) nameField.focusInput();
        else keys.forceActiveFocus();
    }
    function goto(n) {
        step = n;
        entry = "";
        error = "";
        Qt.callLater(focusStep);
    }
    function typeDigit(d) {
        if (step !== 1 && step !== 2) return;
        if (entry.length >= 4) return;
        entry += d;
        if (entry.length === 4) Qt.callLater(pinComplete);
    }
    function backspace() {
        if (entry.length > 0) entry = entry.slice(0, -1);
    }
    // Moves on the moment the 4th digit is typed — no Enter needed.
    function pinComplete() {
        if (step === 1) {
            pin = entry;
            goto(2);
        } else if (step === 2) {
            if (entry === pin) {
                goto(3);
            } else {
                pin = "";
                goto(1);
                error = "Those PINs didn't match. Choose your PIN again.";
                shake.start();
            }
        }
    }
    function save() {
        error = "";
        saver.secret = pin;
        saver.command = ["pkexec", "/usr/libexec/facet/account-setup", nameField.text.trim(), autoLogin ? "on" : "off"];
        saver.running = true;
    }

    Process {
        id: saver
        property string secret: ""
        stdinEnabled: true
        onStarted: {
            write(secret + "\n");
            secret = "";
        }
        stdout: StdioCollector {
            onStreamFinished: {
                var r = Logic.parse(this.text, null);
                if (r && r.ok) {
                    setup.pin = "";
                    Ui.setupOpen = false;
                    Quickshell.execDetached(["facet-setup-done"]);
                } else {
                    setup.goto(3);
                    setup.error = r && r.message ? r.message
                        : "Not saved — the password wasn't entered. Click Finish to try again.";
                }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#070a14" }
            GradientStop { position: 1; color: "#0b1024" }
        }
        MouseArea { anchors.fill: parent }
    }

    // Keyboard for the PIN steps: digits, number pad and Backspace.
    Item {
        id: keys
        focus: true
        Keys.onPressed: event => {
            if (event.text.length === 1 && event.text >= "0" && event.text <= "9") {
                setup.typeDigit(event.text);
                event.accepted = true;
            } else if (event.key === Qt.Key_Backspace) {
                setup.backspace();
                event.accepted = true;
            } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && setup.step === 3) {
                setup.save();
                event.accepted = true;
            }
        }
    }

    Glass {
        id: card
        strong: true
        width: Math.max(320, Math.min(parent.width - 40, 460))
        height: Math.max(420, Math.min(parent.height - 40, 600))
        anchors.centerIn: parent
        radius: 26

        SequentialAnimation {
            id: shake
            NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: -14; duration: 50 }
            NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: 14; duration: 80 }
            NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: -8; duration: 70 }
            NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: 0; duration: 60 }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 30
            spacing: 16

            FacetLogo {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 54
                implicitHeight: 54
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: setup.step === 0 ? "Welcome! What's your name?"
                    : setup.step === 1 ? "Choose a 4-digit PIN"
                    : setup.step === 2 ? "Type your PIN again"
                    : "Sign in automatically?"
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 22
                font.weight: Font.DemiBold
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: setup.step === 0 ? "This is how Facet OS will greet you."
                    : setup.step === 1 ? "You'll use it to unlock this PC. It unlocks the moment you type the 4th digit — no Enter needed."
                    : setup.step === 2 ? "Just to make sure."
                    : "Turn on to skip the sign-in screen at power-on: the PC goes straight to your lock screen, and your PIN opens it."
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 13
            }

            // Step 0: name
            FField {
                id: nameField
                visible: setup.step === 0
                Layout.fillWidth: true
                placeholder: "Your name"
                onAccepted: if (text.trim() !== "") setup.goto(1)
            }

            // Steps 1-2: PIN dots + keypad
            Row {
                visible: setup.step === 1 || setup.step === 2
                Layout.alignment: Qt.AlignHCenter
                spacing: 16
                Repeater {
                    model: 4
                    delegate: Rectangle {
                        required property int index
                        width: 16
                        height: 16
                        radius: 8
                        color: index < setup.entry.length ? Theme.accent : "transparent"
                        border.width: 2
                        border.color: index < setup.entry.length ? Theme.accent : Qt.rgba(1, 1, 1, 0.35)
                        Behavior on color { ColorAnimation { duration: 90 } }
                    }
                }
            }
            GridLayout {
                visible: setup.step === 1 || setup.step === 2
                Layout.alignment: Qt.AlignHCenter
                columns: 3
                rowSpacing: 10
                columnSpacing: 10
                Repeater {
                    model: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "⌫"]
                    delegate: Rectangle {
                        id: keyBtn
                        required property var modelData
                        implicitWidth: 64
                        implicitHeight: 48
                        radius: 14
                        visible: modelData !== ""
                        color: keyMouse.pressed ? Theme.pressed : (keyMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Theme.field)
                        border.width: 1
                        border.color: Theme.edge
                        Text {
                            anchors.centerIn: parent
                            text: keyBtn.modelData
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 20
                        }
                        MouseArea {
                            id: keyMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (keyBtn.modelData === "⌫") setup.backspace();
                                else setup.typeDigit(keyBtn.modelData);
                                keys.forceActiveFocus();
                            }
                        }
                    }
                }
            }

            // Step 3: auto sign-in
            RowLayout {
                visible: setup.step === 3
                Layout.fillWidth: true
                spacing: 12
                Text {
                    Layout.fillWidth: true
                    text: "Sign in automatically at power-on"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 14
                }
                FSwitch {
                    checked: setup.autoLogin
                    onToggled: checked => setup.autoLogin = checked
                }
            }
            Text {
                visible: setup.step === 3
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: "Next, Facet asks once for the password you made when installing. After that, your PIN replaces it everywhere."
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 12
            }

            Text {
                visible: setup.error !== ""
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: setup.error
                color: Theme.bad
                font.family: Theme.font
                font.pixelSize: 12
            }

            Item { Layout.fillHeight: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                FButton {
                    text: "Skip for now"
                    visible: setup.step === 0
                    onClicked: Ui.setupOpen = false
                }
                FButton {
                    text: "Back"
                    visible: setup.step > 0
                    onClicked: { setup.pin = ""; setup.goto(setup.step === 3 ? 1 : setup.step - 1); }
                }
                Item { Layout.fillWidth: true }
                FButton {
                    visible: setup.step === 0 || setup.step === 3
                    text: setup.step === 0 ? "Next" : (saver.running ? "Saving…" : "Finish")
                    primary: true
                    enabled2: setup.step === 0 ? nameField.text.trim() !== "" : !saver.running
                    onClicked: setup.step === 0 ? setup.goto(1) : setup.save()
                }
            }
        }
    }
}
