import QtQuick
import "store.js" as Store

PageShell {
    id: pp
    eyebrow: "Passwords"
    heading: "Saved passwords"
    sub: "Kept in your PC's keyring, not in a file. Aphelion fills them in when you ask."
    property var rows: []
    property var never: []
    property var shown: ({})
    function reload() { rows = Store.allLogins(search.text); never = Store.neverList(); }
    Component.onCompleted: reload()

    Column {
        width: parent.width
        spacing: 10
        Row {
            spacing: 14
            SearchField { id: search; width: 420; placeholder: "Search passwords"; onEdited: pp.reload() }
            Text { anchors.verticalCenter: parent.verticalCenter; text: pp.rows.length + (pp.rows.length === 1 ? " password" : " passwords"); color: Theme.faint; font.family: Theme.font; font.pixelSize: 14 }
        }
        Text {
            visible: pp.rows.length === 0
            width: parent.width
            wrapMode: Text.Wrap
            text: search.text ? "No saved passwords match that." : "No saved passwords yet. When you sign in somewhere, Aphelion offers to save it, or bring yours over from Chrome."
            color: Theme.faint; font.family: Theme.font; font.pixelSize: 16; topPadding: 12
        }
        Repeater {
            model: pp.rows
            delegate: Item {
                id: pr
                required property var modelData
                width: parent.width; height: 52
                readonly property string pw: pp.shown[modelData.id] || ""
                CutRect { anchors.fill: parent; cut: 10; fill: pm.containsMouse ? Theme.hover : Qt.rgba(1, 1, 1, 0.025); stroke: Theme.edge }
                MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
                Favicon { x: 16; anchors.verticalCenter: parent.verticalCenter; url: pr.modelData.origin; title: pr.modelData.host; size: 20 }
                Text { x: 50; width: parent.width * 0.3 - 50; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: pr.modelData.host.replace(/^www\./, ""); color: Theme.text; font.family: Theme.font; font.pixelSize: 16 }
                Text { x: parent.width * 0.3; width: parent.width * 0.3 - 12; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: pr.modelData.username || "(no user name)"; textFormat: Text.PlainText; color: Theme.dim; font.family: Theme.font; font.pixelSize: 15 }
                Text {
                    x: parent.width * 0.6; width: parent.width * 0.4 - 150; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter
                    text: pr.pw !== "" ? pr.pw : "••••••••••"
                    textFormat: Text.PlainText
                    color: Theme.text; font.family: pr.pw !== "" ? Theme.mono : Theme.font; font.pixelSize: 15
                }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                    IconBtn {
                        icon: pr.pw !== "" ? "eye-off" : "eye"; iconSize: 16; tip: pr.pw !== "" ? "Hide" : "Show"
                        onClicked: {
                            var id = pr.modelData.id;
                            if (pr.pw !== "") { var s = Object.assign({}, pp.shown); delete s[id]; pp.shown = s; return; }
                            pp.win.browser.call(["password-get", String(id)], "", function (r) {
                                if (r.ok) { var s2 = Object.assign({}, pp.shown); s2[id] = r.password; pp.shown = s2; }
                                else pp.win.toast("Couldn't show it", r.message || "");
                            });
                        }
                    }
                    IconBtn {
                        icon: "copy"; iconSize: 15; tip: "Copy password"
                        onClicked: pp.win.browser.call(["password-get", String(pr.modelData.id)], "", function (r) { if (r.ok) { Host.copySecret(r.password); pp.win.toast("Password copied", "It's on the clipboard, and isn't kept in the Super+V list."); } else pp.win.toast("Couldn't copy it", r.message || ""); })
                    }
                    IconBtn {
                        icon: "trash"; iconSize: 15; tip: "Delete"
                        onClicked: pp.win.browser.call(["password-delete", String(pr.modelData.id)], "", function (r) { if (!r.ok) pp.win.toast("Password not deleted", r.message || ""); pp.reload(); })
                    }
                }
            }
        }
        Text {
            visible: pp.never.length > 0
            topPadding: 22
            text: "Never saved for"
            color: Theme.faint; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold
        }
        Flow {
            width: parent.width
            spacing: 8
            Repeater {
                model: pp.never
                delegate: Item {
                    required property var modelData
                    width: nl.implicitWidth + 50; height: 32
                    CutRect { anchors.fill: parent; cut: 8; fill: Theme.field; stroke: Theme.edge }
                    Text { id: nl; x: 12; anchors.verticalCenter: parent.verticalCenter; text: modelData.host; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
                    IconBtn { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; icon: "close"; iconSize: 11; tip: "Offer to save passwords here again"; onClicked: { Store.removeNever(modelData.host); pp.reload(); } }
                }
            }
        }
    }
}
