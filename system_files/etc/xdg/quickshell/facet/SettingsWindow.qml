import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Facet Settings (1.2.0, redesigned 1.2.1): one calm window for the things you change. A column
// of pages on the left, the page on the right. KDE's full System Settings is
// one click away under "Advanced".
PanelWindow {
    id: win

    visible: Ui.settingsOpen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-settings"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    property var cfg: ({ wallpaper: "on", mouse: "flat", search: "on", motion: "full", warm: "on",
                         clips: "off", cliplen: "30", overlay: "off", needswindows: "on" })

    readonly property var pages: [
        { id: "display",    label: "Display",        facet: "display",    blurb: "Screen, resolution and night light" },
        { id: "sound",      label: "Sound",          facet: "sound",      blurb: "Volume and where sound plays" },
        { id: "internet",   label: "Internet",       facet: "internet",   blurb: "Cable, Wi-Fi and connection details" },
        { id: "appearance", label: "Appearance",     facet: "background", blurb: "Background, motion and taskbar" },
        { id: "weather",    label: "Weather",        facet: "weather-partly", blurb: "Your town, °C or °F, on or off" },
        { id: "gaming",     label: "Gaming",         facet: "controller", blurb: "Clips, FPS overlay, mouse and game boost" },
        { id: "phone",      label: "Phone link",     facet: "phone",      blurb: "Your phones on this PC" },
        { id: "files",      label: "Files & search", facet: "files",      blurb: "Fast file search" },
        { id: "security",   label: "Security",       facet: "shield-ok",  blurb: "Firewall and protection" },
        { id: "account",    label: "Account",        facet: "lock",       blurb: "Your name and password" },
        { id: "updates",    label: "Updates",        facet: "update",     blurb: "Vertex OS version and automatic updates" },
        { id: "about",      label: "About",          facet: "settings",   blurb: "This PC, bug reports and the tour" }
    ]
    readonly property var current: {
        for (var i = 0; i < pages.length; i++)
            if (pages[i].id === Ui.settingsPage) return pages[i];
        return pages[0];
    }
    // Width of the page list. Fixed so the page always gets the rest (1.2.1 fix:
    // in 1.2.0 the list stretched over the whole window and the page was blank).
    readonly property int navWidth: 236

    onVisibleChanged: {
        if (visible) {
            if (!getProc.running) getProc.running = true;
            Display.refresh();
            Net.refresh();
            Security.refresh();
            Updates.refresh();
            Phone.refresh();
            keys.forceActiveFocus();
            layoutCheck.restart();
        }
    }

    Connections {
        target: Ui
        function onSettingsPageChanged() {
            flick.contentY = 0;
            pageIn.restart();
            layoutCheck.restart();
        }
    }

    // Self-check: logs FACET-LAYOUT-FAIL if the page area ever gets squeezed
    // (the automatic desktop test fails the update on that line).
    Timer {
        id: layoutCheck
        interval: 600
        onTriggered: {
            if (!win.visible) return;
            var ok = nav.width <= win.navWidth + 1 && flick.width >= 400 && page.implicitHeight > 80;
            var msg = " settings page=" + Ui.settingsPage + " nav=" + Math.round(nav.width)
                      + " body=" + Math.round(flick.width) + " content=" + Math.round(page.implicitHeight);
            if (ok) console.info("FACET-LAYOUT-OK" + msg);
            else console.warn("FACET-LAYOUT-FAIL" + msg);
        }
    }

    function set(key, value) {
        var s = Object.assign({}, cfg);
        s[key] = value;
        cfg = s;
        Ui.run(["facet-settings", "set", key, value]);
        if (key === "motion") Theme.reduceMotion = value === "reduced";
    }

    // 1.3.3: accounts on this PC (Settings > Account)
    property var accounts: []
    property string confirmRemove: ""
    property string accountMsg: ""
    Process {
        id: accountsProc
        command: ["/usr/libexec/facet/accounts.py", "list"]
        stdout: StdioCollector {
            onStreamFinished: { try { win.accounts = JSON.parse(this.text); } catch (e) { win.accounts = []; } }
        }
    }
    Process {
        id: removeProc
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.accountMsg = JSON.parse(this.text).message; } catch (e) { win.accountMsg = ""; }
                accountsProc.running = true;
            }
        }
    }
    Connections {
        target: Ui
        function onSettingsPageChanged() {
            if (Ui.settingsPage === "account") { win.accountMsg = ""; win.confirmRemove = ""; accountsProc.running = true; }
            if (Ui.settingsPage === "weather") { win.placeResults = []; win.placeMsg = ""; weatherCfgProc.running = true; }
        }
    }

    // 1.6.0: weather (Settings > Weather)
    property var weatherCfg: ({ enabled: true, unit: "c", place: "Amherst", region: "Nova Scotia", country: "Canada" })
    property var placeResults: []
    property string placeMsg: ""
    Process {
        id: weatherCfgProc
        command: ["facet-weather", "config"]
        stdout: StdioCollector {
            onStreamFinished: { try { win.weatherCfg = JSON.parse(this.text); } catch (e) { } }
        }
    }
    Process {
        id: weatherSetProc
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.weatherCfg = JSON.parse(this.text); } catch (e) { }
                Weather.refresh(true);
            }
        }
    }
    Process {
        id: placeSearchProc
        stdout: StdioCollector {
            onStreamFinished: {
                var r = [];
                try { r = JSON.parse(this.text); } catch (e) { r = []; }
                if (!Array.isArray(r)) { win.placeResults = []; win.placeMsg = "Can't search right now. Check the internet and try again."; return; }
                win.placeResults = r;
                win.placeMsg = r.length === 0 ? "No places found. Try the town's full name." : "";
            }
        }
    }
    function weatherSet(args) {
        if (weatherSetProc.running) return;
        weatherSetProc.command = ["facet-weather", "set"].concat(args);
        weatherSetProc.running = true;
    }
    function searchPlace(name) {
        if (name.trim().length < 2 || placeSearchProc.running) return;
        placeMsg = "Searching…";
        placeSearchProc.command = ["facet-weather", "search", name.trim()];
        placeSearchProc.running = true;
    }

    Process {
        id: getProc
        command: ["facet-settings", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.cfg = JSON.parse(this.text); } catch (e) { }
                Theme.reduceMotion = win.cfg.motion === "reduced";
            }
        }
    }

    function setPhoneHome(on) {
        Phone.home = on;
        Ui.run(["facet-phone", "home", on ? "on" : "off"]);
    }
    function nextClipLength() {
        var list = ["15", "30", "60", "90", "120"];
        var i = list.indexOf(String(cfg.cliplen));
        set("cliplen", list[(i + 1) % list.length]);
    }

    // Invisible catcher (no darkening).
    MouseArea {
        anchors.fill: parent
        onClicked: Ui.settingsOpen = false
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Ui.settingsOpen = false
    }

    Glass {
        id: card
        strong: true
        revealed: win.visible
        width: Math.min(win.width - 40, 1180)
        height: Math.min(win.height - Theme.barHeight - 60, 800)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -Math.round(Theme.barHeight / 2)
        radius: 28

        MouseArea { anchors.fill: parent }

        // Soft glow behind the page, in the colour of Facet's crystal.
        Rectangle {
            x: win.navWidth + 40
            y: -height * 0.45
            width: card.width * 0.7
            height: card.height * 0.9
            radius: width / 2
            opacity: 0.16
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Theme.accent }
                GradientStop { position: 1.0; color: Theme.accent2 }
            }
        }

        // Page list: its own darker glass strip down the left.
        Rectangle {
            id: navStrip
            x: 10; y: 10
            width: win.navWidth + 16
            height: card.height - 20
            radius: 22
            color: Qt.rgba(0, 0, 0, 0.22)
            border.width: 1
            border.color: Theme.edge
        }

        ColumnLayout {
            id: nav
            x: navStrip.x + 8
            y: navStrip.y + 14
            width: win.navWidth
            height: navStrip.height - 22
            spacing: 3

            RowLayout {
                Layout.bottomMargin: 14
                Layout.leftMargin: 10
                spacing: 10
                FacetLogo { implicitWidth: 30; implicitHeight: 30 }
                ColumnLayout {
                    spacing: 0
                    Text {
                        text: "Settings"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 21
                        font.weight: Font.DemiBold
                    }
                    Text {
                        text: "Vertex OS " + Ui.version
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 12
                    }
                }
            }

            Repeater {
                model: win.pages
                delegate: Item {
                    id: pg
                    required property var modelData
                    readonly property bool cur: Ui.settingsPage === modelData.id
                    Layout.fillWidth: true
                    implicitHeight: 44

                    Rectangle {
                        anchors.fill: parent
                        radius: 13
                        color: pg.cur ? Qt.rgba(0.36, 0.55, 1, 0.16) : (pm.containsMouse ? Theme.hover : "transparent")
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                    }
                    // Lit edge on the current page.
                    Rectangle {
                        x: 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: pg.cur ? 22 : 0
                        radius: 2
                        color: Theme.accent
                        Behavior on height { NumberAnimation { duration: Theme.motionNormal; easing.type: Easing.OutBack } }
                    }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 12
                        // Crystal tile behind the icon.
                        Rectangle {
                            implicitWidth: 30
                            implicitHeight: 30
                            radius: 9
                            color: pg.cur ? "transparent" : Theme.field
                            gradient: pg.cur ? curGrad : null
                            Gradient {
                                id: curGrad
                                GradientStop { position: 0.0; color: Theme.accent }
                                GradientStop { position: 1.0; color: Theme.accent2 }
                            }
                            Icon {
                                anchors.centerIn: parent
                                facet: pg.modelData.facet
                                size: 17
                                tint: pg.cur ? "#ffffff" : Theme.dim
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: pg.modelData.label
                            color: pg.cur ? Theme.text : Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 15
                            font.weight: pg.cur ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }
                    }
                    MouseArea {
                        id: pm
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Ui.settingsPage = pg.modelData.id
                    }
                }
            }

            Item { Layout.fillHeight: true }

            DeckRow {
                Layout.fillWidth: true
                facet: "more"
                label: "Advanced"
                value: "KDE"
                onClicked: { Ui.settingsOpen = false; Ui.run(["facet-open", "advanced-settings"]); }
            }
        }

        // Page
        Flickable {
            id: flick
            x: navStrip.x + navStrip.width + 28
            y: 26
            width: card.width - x - 22
            height: card.height - y - 18
            contentHeight: page.implicitHeight + 24
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: page
                width: flick.width - 14
                spacing: 16

                // Pages slide up a little and fade in when you switch.
                ParallelAnimation {
                    id: pageIn
                    NumberAnimation { target: page; property: "opacity"; from: 0; to: 1; duration: Theme.motionNormal; easing.type: Easing.OutCubic }
                    NumberAnimation { target: page; property: "y"; from: 14; to: 0; duration: Theme.motionNormal; easing.type: Easing.OutCubic }
                }

                // Header: big crystal tile, page name and what's on it.
                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 6
                    spacing: 16
                    Rectangle {
                        implicitWidth: 54
                        implicitHeight: 54
                        radius: 16
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Theme.accent }
                            GradientStop { position: 1.0; color: Theme.accent2 }
                        }
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 1
                            radius: 15
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.28) }
                                GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.0) }
                            }
                        }
                        Icon { anchors.centerIn: parent; facet: win.current.facet; size: 26; tint: "#ffffff" }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            Layout.fillWidth: true
                            text: win.current.label
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 26
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: win.current.blurb
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 14
                            elide: Text.ElideRight
                        }
                    }
                    IconButton {
                        Layout.alignment: Qt.AlignTop
                        implicitWidth: 38
                        implicitHeight: 38
                        facet: "close"
                        iconSize: 18
                        tint: Theme.text
                        onClicked: Ui.settingsOpen = false
                    }
                }

                DisplaySection { Layout.fillWidth: true; visible: Ui.settingsPage === "display" }

                // Sound
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "sound"
                    spacing: 12
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        IconButton {
                            implicitWidth: 40; implicitHeight: 40
                            facet: Audio.muted ? "vol-muted" : "vol-2"
                            iconSize: 20; tint: Audio.muted ? Theme.bad : Theme.text
                            onClicked: Audio.toggleMute()
                        }
                        FSlider { Layout.fillWidth: true; value: Audio.volume; onMoved: v => Audio.setVolume(v) }
                        Text { text: Math.round(Audio.volume * 100) + "%"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
                    }
                    SettingRow { title: "Output"; detail: Audio.deviceName }
                    FButton { text: "More sound settings"; onClicked: { Ui.settingsOpen = false; Ui.run(["facet-open", "sound-settings"]); } }
                }

                NetworkSection { Layout.fillWidth: true; visible: Ui.settingsPage === "internet" }

                // Appearance
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "appearance"
                    spacing: 10
                    SettingRow {
                        title: "Animated background"
                        detail: "The aurora slowly drifts. Stops during games."
                        switchable: true
                        checked: win.cfg.wallpaper === "on"
                        onToggled: on => win.set("wallpaper", on ? "on" : "off")
                    }
                    SettingRow {
                        title: "Reduce motion"
                        detail: "Fewer animations in menus and windows."
                        switchable: true
                        checked: win.cfg.motion === "reduced"
                        onToggled: on => win.set("motion", on ? "reduced" : "full")
                    }
                    SettingRow {
                        title: "Faster first start"
                        detail: "After you sign in, Vertex quietly reads Chrome's files into memory so the first time you open it is quicker."
                        switchable: true
                        checked: win.cfg.warm !== "off"
                        onToggled: on => win.set("warm", on ? "on" : "off")
                    }
                    SettingRow {
                        title: "Auto-hide taskbar"
                        detail: "Slides away so windows and games get the whole screen. Touch the bottom edge to bring it back."
                        switchable: true
                        checked: Ui.taskbarAutoHide
                        onToggled: on => Ui.setTaskbarAutoHide(on)
                    }
                    SettingRow {
                        title: "Classic Plasma desktop"
                        detail: "Turns Vertex off for this account (run facet-session --facet to come back)."
                        action: "Switch"
                        onActivated: { Ui.settingsOpen = false; Ui.run(["facet-session", "--classic"]); }
                    }
                }

                // Weather (1.6.0)
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "weather"
                    spacing: 10
                    SettingRow {
                        title: "Show weather on the taskbar"
                        detail: "The temperature by the clock. Click it for the next 12 hours and 5 days."
                        switchable: true
                        checked: Weather.enabled
                        onToggled: on => Weather.setEnabled(on)
                    }
                    SettingRow {
                        title: "Temperature"
                        detail: win.weatherCfg.unit === "f" ? "Fahrenheit (°F), wind in mph" : "Celsius (°C), wind in km/h"
                        action: win.weatherCfg.unit === "f" ? "Use °C" : "Use °F"
                        onActivated: win.weatherSet(["unit", win.weatherCfg.unit === "f" ? "c" : "f"])
                    }
                    SettingRow {
                        title: "Your town"
                        detail: win.weatherCfg.place + (win.weatherCfg.region ? ", " + win.weatherCfg.region : "") + (win.weatherCfg.country ? ", " + win.weatherCfg.country : "")
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        FField {
                            id: placeField
                            Layout.fillWidth: true
                            placeholder: "Search for a town or city"
                            onAccepted: win.searchPlace(placeField.text)
                        }
                        FButton {
                            text: "Search"
                            onClicked: win.searchPlace(placeField.text)
                        }
                    }
                    Text {
                        visible: win.placeMsg !== ""
                        Layout.fillWidth: true
                        text: win.placeMsg
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 13
                        wrapMode: Text.WordWrap
                    }
                    Repeater {
                        model: win.placeResults
                        delegate: SettingRow {
                            required property var modelData
                            title: modelData.place
                            detail: [modelData.region, modelData.country].filter(x => x).join(", ")
                            action: "Use this"
                            onActivated: {
                                win.weatherSet(["place", modelData.place, modelData.region || "", modelData.country || "", String(modelData.lat), String(modelData.lon)]);
                                win.placeResults = [];
                                placeField.text = "";
                            }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "Weather from Open-Meteo. No account needed; only your town's location is sent."
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                }

                // Gaming
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "gaming"
                    spacing: 10
                    SettingRow {
                        title: "Mouse acceleration"
                        detail: "Off: the pointer moves exactly as far as your mouse (best for aiming)."
                        switchable: true
                        checked: win.cfg.mouse === "adaptive"
                        onToggled: on => win.set("mouse", on ? "adaptive" : "flat")
                    }
                    SettingRow {
                        title: "Save clips (Alt+F10)"
                        detail: "Keeps the last moments of your screen ready. Press Alt+F10 to save them to Videos > Clips. Uses the graphics card, so games don't slow down."
                        switchable: true
                        checked: win.cfg.clips === "on"
                        onToggled: on => win.set("clips", on ? "on" : "off")
                    }
                    SettingRow {
                        title: "Clip length"
                        detail: "How much Alt+F10 saves."
                        action: win.cfg.cliplen + " seconds"
                        onActivated: win.nextClipLength()
                    }
                    SettingRow {
                        title: "FPS overlay"
                        detail: "Frame rate, frame time, GPU and CPU load and temperature, and video memory in the top-left corner of games you start. Shift+F12 hides or shows it in a game."
                        switchable: true
                        checked: win.cfg.overlay === "on"
                        onToggled: on => win.set("overlay", on ? "on" : "off")
                    }
                    SettingRow {
                        title: "Needs Windows check"
                        detail: "When a game whose anti-cheat only works on Windows starts, offer to restart into Windows."
                        switchable: true
                        checked: win.cfg.needswindows === "on"
                        onToggled: on => win.set("needswindows", on ? "on" : "off")
                    }
                    SettingRow {
                        title: "Game boost (HDR, DLSS, full performance)"
                        detail: "In Steam: game > Properties > Launch Options:  facet-game %command%"
                    }
                    SettingRow {
                        title: "Controllers"
                        action: "Open"
                        onActivated: { Ui.settingsOpen = false; Ui.run(["facet-open", "controllers"]); }
                    }
                }

                // Phone link (1.4.0)
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "phone"
                    spacing: 10
                    SettingRow {
                        title: "Phone link on this network"
                        detail: Phone.network !== ""
                            ? "Lets your phones find this PC on \"" + Phone.network + "\". Only turn this on for your home network, never public Wi-Fi."
                            : "Not connected to a network."
                        switchable: Phone.network !== ""
                        checked: Phone.home
                        onToggled: on => win.setPhoneHome(on)
                    }
                    Repeater {
                        model: Phone.list
                        SettingRow {
                            required property var modelData
                            title: modelData.name
                            detail: (modelData.reachable ? "Connected" : "Paired — not nearby right now")
                                    + (modelData.battery >= 0 ? " · " + modelData.battery + "%" : "")
                            action: Phone.isShown(modelData.id) ? "Hide" : "Show on desktop"
                            onActivated: Phone.toggle(modelData.id)
                        }
                    }
                    SettingRow {
                        title: "Pair a phone"
                        detail: "Install \"KDE Connect\" on the phone (Google Play for Android, App Store for iPhone), open it on the same Wi-Fi, then accept the pairing on both. iPhones can share files, the clipboard and links; Android phones can also show notifications and texts."
                        action: "Pair"
                        onActivated: { Ui.settingsOpen = false; Ui.run(["facet-phone", "pair"]); }
                    }
                }

                // Files & search
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "files"
                    spacing: 10
                    SettingRow {
                        title: "Fast file search"
                        detail: "Keeps a list of file names (not what's inside them) so searching in Files is instant. Game and cache folders are skipped."
                        switchable: true
                        checked: win.cfg.search === "on"
                        onToggled: on => win.set("search", on ? "on" : "off")
                    }
                }

                SecuritySection { Layout.fillWidth: true; visible: Ui.settingsPage === "security" }

                // Account
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "account"
                    spacing: 10
                    SettingRow {
                        title: "Name and password"
                        detail: "Change your name, picture or the password you sign in with."
                        action: "Change"
                        onActivated: { Ui.settingsOpen = false; Ui.run(["systemsettings", "kcm_users"]); }
                    }

                    // 1.3.3: other accounts on this PC; an empty extra one can be removed.
                    Repeater {
                        model: win.accounts.filter(acct => !acct.you)
                        SettingRow {
                            required property var modelData
                            title: modelData.full !== modelData.name ? modelData.full + " (" + modelData.name + ")" : modelData.name
                            detail: win.confirmRemove === modelData.name
                                ? "Remove " + modelData.name + "? Vertex only does it if the account holds nothing of its own, and keeps a backup."
                                : (modelData.signed_in ? "Another account on this PC (signed in right now)." : "Another account on this PC.")
                            action: win.confirmRemove === modelData.name ? "Yes, remove" : "Remove"
                            onActivated: {
                                if (win.confirmRemove !== modelData.name) { win.confirmRemove = modelData.name; return; }
                                win.confirmRemove = "";
                                removeProc.command = ["pkexec", "/usr/libexec/facet/accounts.py", "remove", modelData.name];
                                removeProc.running = true;
                            }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: win.accountMsg !== ""
                        text: win.accountMsg
                        wrapMode: Text.Wrap
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 13
                    }
                }

                // Updates
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "updates"
                    spacing: 10
                    SettingRow {
                        title: "Vertex OS " + Ui.version
                        detail: Updates.ready ? "Vertex OS " + Updates.stagedVersion + " is ready. Restart your PC to install it." : "Check for updates, see what's new, or go back a version."
                        action: "Open Vertex Updates"
                        onActivated: Ui.openUpdates()
                    }
                    SettingRow {
                        title: "Install updates automatically"
                        detail: "Downloads quietly once a day. A pop-up tells you when it's ready."
                        switchable: true
                        checked: Updates.autoOn
                        onToggled: on => Updates.act(on ? "auto-on" : "auto-off")
                    }
                }

                // About
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "about"
                    spacing: 10
                    RowLayout {
                        spacing: 16
                        FacetLogo { implicitWidth: 64; implicitHeight: 64 }
                        ColumnLayout {
                            spacing: 2
                            Text { text: "Vertex OS " + Ui.version; color: Theme.text; font.family: Theme.font; font.pixelSize: 20; font.weight: Font.DemiBold }
                            Text { text: "Built on Bazzite · KDE Plasma · Linux"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
                        }
                    }
                    SettingRow {
                        title: "Report a problem"
                        action: "Report"
                        onActivated: { Ui.settingsOpen = false; Ui.run(["facet-report", "manual"]); }
                    }
                    SettingRow {
                        title: "Welcome tour"
                        action: "Show"
                        onActivated: { Ui.settingsOpen = false; Ui.welcomeOpen = true; }
                    }
                }
            }
        }
    }

    // Test-only preview picture of this window (FACET_SHOTS, 1.6.0).
    Connections {
        target: Ui
        function onShotRequested(name) {
            if (name === "settings" && Ui.shotDir !== "")
                { var p = card.mapToItem(null, 0, 0); console.info("FACET-SHOTPOS settings " + Math.round(p.x) + " " + Math.round(p.y) + " " + Math.round(card.width) + " " + Math.round(card.height)); var ok = card.grabToImage(function (r) { console.info("FACET-SHOTSAVE settings " + r.saveToFile(Ui.shotDir + "/settings.png")); }); console.info("FACET-SHOTGRAB settings " + ok); }
        }
    }
}
