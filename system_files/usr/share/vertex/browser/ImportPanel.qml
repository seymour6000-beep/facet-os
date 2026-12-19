import QtQuick

// "Bring everything from Chrome": finds Chrome, shows what will come over, then
// brings it in (browser.py import) and says how it went.
Item {
    id: ip
    property var win
    property var browser: win.browser
    property string stage: "look"       // look | ready | none | working | done | failed
    property var found: null
    property string profileDir: ""
    property bool openTabs: true
    property var result: null

    visible: false
    width: 640
    height: col.implicitHeight + 56
    z: 950

    function open() {
        visible = true;
        p.revealed = false; p.revealed = true;
        stage = "look";
        result = null;
        browser.call(["find"], "", function (r) {
            ip.found = r;
            if (!r.ok || !r.found) { ip.stage = "none"; return; }
            ip.profileDir = r.last;
            ip.stage = "ready";
        });
    }
    function close() { visible = false; }
    function go() {
        stage = "working";
        browser.importChrome(profileDir, openTabs, win);
    }
    Connections {
        target: ip.browser
        function onImportDone(r) {
            if (!ip.visible) return;
            ip.result = r;
            ip.stage = r.ok ? "done" : "failed";
        }
    }

    Prism { id: p; anchors.fill: parent; strong: true; fill: "#0c1124"; cut: 22; facets: true; revealOrigin: Item.Top }

    Column {
        id: col
        x: 28; y: 28
        width: parent.width - 56
        spacing: 16

        Row {
            spacing: 14
            Image { source: Qt.resolvedUrl("logo.svg"); width: 34; height: 34; sourceSize: Qt.size(68, 68) }
            Column {
                spacing: 2
                anchors.verticalCenter: parent.verticalCenter
                Text {
                    text: "BRING EVERYTHING FROM CHROME"
                    color: Theme.faint; font.family: Theme.font; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.3
                }
                Text {
                    text: ip.stage === "done" ? "You're all set" : ip.stage === "working" ? "Bringing it over…" : "Move in from Chrome"
                    color: Theme.text; font.family: Theme.font; font.pixelSize: 24; font.weight: Font.Bold
                }
            }
        }

        Text {
            visible: ip.stage === "look"
            text: "Looking for Chrome…"
            color: Theme.dim; font.family: Theme.font; font.pixelSize: 14
        }
        Text {
            visible: ip.stage === "none"
            width: parent.width
            wrapMode: Text.Wrap
            text: "Chrome isn't on this PC yet, or it has never been opened. Open Chrome once, then come back here."
            color: Theme.dim; font.family: Theme.font; font.pixelSize: 14
        }

        // what comes over
        Column {
            visible: ip.stage === "ready"
            width: parent.width
            spacing: 12
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: "Everything you use in Chrome comes across, and Chrome keeps its own copy, so nothing is taken away from it."
                color: Theme.dim; font.family: Theme.font; font.pixelSize: 14
            }
            Grid {
                columns: 2
                columnSpacing: 12
                rowSpacing: 10
                width: parent.width
                Repeater {
                    model: [
                        ["star", "Bookmarks", "and the bookmarks bar"],
                        ["key", "Saved passwords", "kept in your PC's keyring"],
                        ["lock", "Sign-ins", "stay signed in to websites"],
                        ["history", "History", "and your most visited sites"],
                        ["tab-new", "Open tabs", "pick up where you left off"],
                        ["search", "Search engine", "and your search shortcuts"],
                        ["puzzle", "Extensions", ip.browser.extensionsSupported ? "most work here too" : "needs a newer engine"],
                        ["shield-ok", "\"Never save\" sites", "for passwords"]
                    ]
                    delegate: Item {
                        required property var modelData
                        width: (col.width - 12) / 2
                        height: 50
                        CutRect { anchors.fill: parent; cut: 10; fill: Qt.rgba(1, 1, 1, 0.04); stroke: Theme.edge }
                        VIcon { x: 14; name: modelData[0]; size: 18; anchors.verticalCenter: parent.verticalCenter }
                        Column {
                            x: 44
                            anchors.verticalCenter: parent.verticalCenter
                            Text { text: modelData[1]; color: Theme.text; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold }
                            Text { text: modelData[2]; color: Theme.faint; font.family: Theme.font; font.pixelSize: 11 }
                        }
                    }
                }
            }
            // which Chrome person, when there's more than one
            Row {
                visible: !!ip.found && !!ip.found.profiles && ip.found.profiles.length > 1
                spacing: 8
                Text { text: "From"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                Repeater {
                    model: ip.found && ip.found.profiles ? ip.found.profiles : []
                    delegate: VButton {
                        required property var modelData
                        text: modelData.name
                        primary: ip.profileDir === modelData.dir
                        height: 30
                        onClicked: ip.profileDir = modelData.dir
                    }
                }
            }
            Row {
                spacing: 12
                VSwitch { checked: ip.openTabs; onToggled: v => ip.openTabs = v; anchors.verticalCenter: parent.verticalCenter }
                Text { text: "Open the tabs I had in Chrome"; color: Theme.text; font.family: Theme.font; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
            }
            Row {
                visible: !!ip.found && ip.found.running
                spacing: 10
                VIcon { name: "shield-warn"; size: 16; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    width: col.width - 30
                    wrapMode: Text.Wrap
                    text: "Chrome is open. Close it first so the last few minutes come across too."
                    color: Theme.warn; font.family: Theme.font; font.pixelSize: 12
                }
            }
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: "Your PC may ask once to let Vertex Browser open Chrome's key in KDE Wallet. That's how the passwords and sign-ins are unlocked."
                color: Theme.faint; font.family: Theme.font; font.pixelSize: 12
            }
        }

        // working
        Item {
            visible: ip.stage === "working"
            width: parent.width
            height: 90
            Image {
                id: spin
                anchors.centerIn: parent
                source: Qt.resolvedUrl("logo.svg")
                width: 48; height: 48
                sourceSize: Qt.size(96, 96)
                SequentialAnimation on opacity {
                    running: ip.stage === "working"; loops: Animation.Infinite
                    NumberAnimation { from: 1; to: 0.35; duration: 600; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.35; to: 1; duration: 600; easing.type: Easing.InOutSine }
                }
            }
        }

        // done
        Column {
            visible: ip.stage === "done" || ip.stage === "failed"
            width: parent.width
            spacing: 10
            Text {
                visible: ip.stage === "failed"
                width: parent.width
                wrapMode: Text.Wrap
                text: ip.result ? ip.result.message || "" : ""
                color: Theme.bad; font.family: Theme.font; font.pixelSize: 14
            }
            Flow {
                visible: ip.stage === "done"
                width: parent.width
                spacing: 10
                Repeater {
                    model: {
                        var c = ip.result && ip.result.counts ? ip.result.counts : {};
                        return [[c.bookmarks, "bookmarks"], [c.passwords, "passwords"], [c.cookies, "sign-in cookies"], [c.history, "pages of history"],
                                [c.tabs, "open tabs"], [c.extensions, "extensions"], [c.engines, "search engines"]].filter(x => x[0] !== undefined);
                    }
                    delegate: Item {
                        required property var modelData
                        width: 150; height: 64
                        CutRect { anchors.fill: parent; cut: 10; fill: Qt.rgba(1, 1, 1, 0.04); stroke: Theme.edge; lit: modelData[0] > 0; litAlpha: 0.5 }
                        Column {
                            x: 14; anchors.verticalCenter: parent.verticalCenter
                            Text { text: Number(modelData[0]).toLocaleString(Qt.locale(), "f", 0); color: Theme.text; font.family: Theme.font; font.pixelSize: 22; font.weight: Font.Bold }
                            Text { text: modelData[1]; color: Theme.dim; font.family: Theme.font; font.pixelSize: 11 }
                        }
                    }
                }
            }
            Repeater {
                model: ip.result && ip.result.notes ? ip.result.notes : []
                delegate: Text {
                    required property var modelData
                    width: col.width
                    wrapMode: Text.Wrap
                    text: "•  " + modelData
                    color: Theme.dim; font.family: Theme.font; font.pixelSize: 12
                }
            }
        }

        Row {
            spacing: 10
            layoutDirection: Qt.RightToLeft
            width: parent.width
            VButton {
                primary: true
                visible: ip.stage === "ready"
                text: "Bring it over"
                icon: "import"
                onClicked: ip.go()
            }
            VButton {
                primary: ip.stage !== "ready"
                visible: ip.stage !== "working"
                text: ip.stage === "done" ? "Done" : ip.stage === "ready" ? "Not now" : "Close"
                onClicked: ip.close()
            }
        }
    }
}
