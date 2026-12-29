import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Alloy Settings (Greg picked it from mock-ups, Dec 27): six groups as slanted tabs
// across the top, the group's pages on the dark side with your desktop as it will look,
// and the page itself as plain lines on the right. (Until 6.0.1 a row here opened
// KDE's System Settings; every page people need is Alloy's own now.)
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
    exclusionMode: ExclusionMode.Ignore        // as big as the screen: the line's colours match up
    // the taskbar under it still takes clicks
    mask: Region { item: catcher }
    BackgroundEffect.blurRegion: Theme.glass && visible ? card.glassArea : null
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-settings"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    property var cfg: ({ wallpaper: "on", background: "on", mouse: "flat", search: "on", motion: "full", warm: "on", early: "on",
                         clips: "off", cliplen: "30", overlay: "off", needswindows: "on",
                         screenoff: "15", sleep: "0", drive: "5", wol: "none", nightmode: "off", nightwarm: "3500" })

    // 5.5: six groups; every page is in one of them (in this order)
    readonly property var groups: [
        { key: "screen",   title: "Screen & sound",     facet: "display" },
        { key: "look",     title: "Look",               facet: "palette" },
        { key: "devices",  title: "Devices",            facet: "mouse" },
        { key: "games",    title: "Games & apps",       facet: "controller" },
        { key: "net",      title: "Internet & safety",  facet: "shield-ok" },
        { key: "pc",       title: "This PC",            facet: "drive" }
    ]
    readonly property var pages: [
        { id: "display",      label: "Display",          facet: "display",         group: "screen",   blurb: "Screen, resolution and night light" },
        { id: "sound",        label: "Sound",            facet: "sound",           group: "screen",   blurb: "Speakers, microphone and each app's volume" },
        { id: "equalizer",    label: "Equalizer",        facet: "music",           group: "screen",   blurb: "Bass, voices, treble, and your headphones evened out" },
        { id: "power",        label: "Power & sleep",    facet: "power",           group: "screen",   blurb: "Screen off, sleep and waking from the network" },
        { id: "look",         label: "Theme & colours",  facet: "palette",         group: "look",     blurb: "Theme, accent colour, corner style and motion" },
        { id: "appearance",   label: "Background",       facet: "background",      group: "look",     blurb: "Background pictures, and your own photo" },
        { id: "taskbar",      label: "Taskbar",          facet: "taskbar",         group: "look",     blurb: "Style, size, and what's on it" },
        { id: "snapping",     label: "Window snapping",  facet: "desktops",        group: "look",     blurb: "Windows side by side, in corners and layouts" },
        { id: "weather",      label: "Weather",          facet: "weather-partly",  group: "look",     blurb: "Your town, °C or °F, on or off" },
        { id: "bluetooth",    label: "Bluetooth",        facet: "bluetooth",       group: "devices",  blurb: "Headphones, controllers and other devices" },
        { id: "controllers",  label: "Controllers",      facet: "controller",      group: "devices",  blurb: "Controllers and wheels, and whether they work" },
        { id: "keyboard",     label: "Keyboard",         facet: "keyboard",        group: "devices",  blurb: "Layout, key repeat and Num Lock" },
        { id: "mouse",        label: "Mouse",            facet: "mouse",           group: "devices",  blurb: "Pointer and scroll speed, acceleration and buttons" },
        { id: "tablet",       label: "Touch & tablet",   facet: "display",         group: "devices",  blurb: "Tablet mode, on-screen keyboard, turning the screen" },
        { id: "corsair",      label: "Corsair",          facet: "keyboard",        group: "devices",  blurb: "Lights, DPI, buttons, keys and macros" },
        { id: "printers",     label: "Printers",         facet: "print",           group: "devices",  blurb: "Your printers and test pages" },
        { id: "phone",        label: "Phone link",       facet: "phone",           group: "devices",  blurb: "Your phones on this PC" },
        { id: "gaming",       label: "Gaming",           facet: "controller",      group: "games",    blurb: "Clips, FPS overlay, controllers and game boost" },
        { id: "apps",         label: "Default apps",     facet: "apps",            group: "games",    blurb: "Which app opens links, music, videos and more" },
        { id: "startup",      label: "Startup apps",     facet: "startup",         group: "games",    blurb: "Apps that open by themselves" },
        { id: "eachgame",     label: "Each game",        facet: "sound",           group: "games",    blurb: "Volume and mouse speed for one game, and save backups" },
        { id: "rules",        label: "Rules",            facet: "startup",         group: "games",    blurb: "When this happens, do that" },
        { id: "notify",       label: "Notifications",    facet: "bell",            group: "games",    blurb: "Turn notifications off for one app" },
        { id: "internet",     label: "Internet",         facet: "internet",        group: "net",      blurb: "Cable, Wi-Fi and connection details" },
        { id: "security",     label: "Security",         facet: "shield-ok",       group: "net",      blurb: "Firewall and protection" },
        { id: "account",      label: "Account",          facet: "user",            group: "net",      blurb: "Your name and password" },
        { id: "backup",       label: "Backup",           facet: "save",            group: "net",      blurb: "Your settings in one file, and back again" },
        { id: "updates",      label: "Updates",          facet: "update",          group: "pc",       blurb: "Alloy OS version and automatic updates" },
        { id: "storage",      label: "Storage",          facet: "drive",           group: "pc",       blurb: "How full your drives are, and cleaning up" },
        { id: "files",        label: "Files & search",   facet: "files",           group: "pc",       blurb: "Fast file search" },
        { id: "time",         label: "Date & time",      facet: "clock",           group: "pc",       blurb: "24-hour clock and time zone" },
        { id: "access",       label: "Accessibility",    facet: "eye",             group: "pc",       blurb: "Bigger text and a bigger pointer" },
        { id: "core",         label: "Alloy Core",      facet: "chip",            group: "pc",       blurb: "The engine behind Alloy, part by part" },
        { id: "about",        label: "About",            facet: "display",         group: "pc",       blurb: "This PC, bug reports and the tour" }
    ]
    // 4.0: words the search at the top of the list finds each page by
    readonly property var words: ({
        display: "resolution refresh rate hertz hz scale size bigger monitor screen night light warm warmth orange sunset",
        equalizer: "eq bass treble voices preset sound headphones headset autoeq balance left right mono stereo width crossfeed loudness tone",
        sound: "volume speakers headset headphones microphone mic mute audio output input app",
        power: "sleep screen off idle wake network lan suspend night drive screensaver",
        bluetooth: "headphones controller pair device battery connect",
        internet: "wifi wi-fi ethernet cable network password ip connect",
        look: "look & feel theme light mode dark mode black accent colour color corner style motion animation",
        appearance: "appearance background wallpaper picture photo animated",
        taskbar: "taskbar bar style floating islands dock glow size icons centre center search clock date weather town desktops auto-hide hide left right middle song music volume corner show desktop",
        snapping: "snap windows side by side half halves quarter corner layout layouts split tile tiling arrange drag edge resize gap",
        weather: "town city temperature celsius fahrenheit forecast storm warning snow alert",
        gaming: "clips record fps overlay controller dlss windows anti-cheat boost steam",
        controllers: "controller gamepad joystick wheel xbox playstation test buttons rumble logitech pedals",
        keyboard: "layout language repeat num lock keys emoji",
        mouse: "pointer speed scroll wheel acceleration swap buttons left-handed cursor",
        tablet: "touch screen touchscreen tablet mode on-screen keyboard osk rotate rotation turn portrait landscape swipe pen stylus surface finger",
        corsair: "corsair harpoon k70 mouse keyboard lights rgb colour color dpi macro remap buttons battery icue sniper",
        startup: "start-up autostart open sign in login steam discord boot chrome faster",
        backup: "undo go back back up save restore export import reinstall settings file usb",
        phone: "android iphone kde connect pair battery text",
        apps: "default browser links music video photos pdf email open with",
        notify: "notifications pop-up mute do not disturb alerts",
        printers: "print printer test page",
        eachgame: "game per-game saves save backup restore volume mouse sound device steam equalizer lights dpi",
        rules: "rule automatic when game starts do not disturb schedule time automation",
        core: "engine background parts restart quiet gaming check helpers",
        storage: "disk drive space full clean free cache",
        files: "search find file names index",
        security: "firewall virus scan secure boot hosting encrypted",
        time: "clock 24-hour time zone date",
        access: "bigger text pointer cursor size reduce motion accessibility",
        account: "name password user remove change sign-in faster start load desktop early",
        updates: "update version download automatic roll back what's new",
        about: "version report problem bug tour"
    })
    property string find: ""
    readonly property var shownPages: {
        var q = find.trim().toLowerCase().split(/\s+/).filter(x => x !== "");
        if (q.length === 0) return pages;
        return pages.filter(function (p) {
            var hay = (p.label + " " + p.blurb + " " + (words[p.id] || "")).toLowerCase();
            return q.every(x => hay.indexOf(x) >= 0);
        });
    }
    readonly property var current: {
        for (var i = 0; i < pages.length; i++)
            if (pages[i].id === Ui.settingsPage) return pages[i];
        return pages[0];
    }
    // what the second column shows: the group's pages, or what the search found
    readonly property bool searching: find.trim() !== ""
    readonly property var listed: searching ? shownPages : pages.filter(p => p.group === current.group)
    function openGroup(key) {
        finder.text = "";
        if (current.group === key) return;
        Ui.settingsPage = pages.filter(p => p.group === key)[0].id;
    }
    // The dark side's list is a fixed width, so the page always gets the rest.
    readonly property bool slim: card.width < 1240
    readonly property int listWidth: slim ? 220 : 320

    onVisibleChanged: {
        if (visible) {
            if (!getProc.running) getProc.running = true;
            Display.refresh();
            Net.refresh();
            Security.refresh();
            Updates.refresh();
            Phone.refresh();
            finder.text = "";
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
            var ok = groupsCol.width <= card.width && list.width <= win.listWidth + 1 && flick.width >= 400 && page.width >= 380;
            var msg = " settings page=" + Ui.settingsPage + " nav=" + Math.round(list.width)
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

    // 2.0.0: Theme & colours > Corner style. Changes the shell now and, through
    // facet-look, keeps it for the next sign-in.
    function setCorners(style) {
        if (Theme.cornerStyle === style || !Theme.validCorner(style)) return;
        Theme.cornerStyle = style;   // 3.8.0: one of Theme.cornerStyles
        Ui.run(["facet-look", "corners", style]);
    }

    // 3.10.0: Taskbar > style. Changes now; facet-look keeps it.
    function setTaskbar(style) {
        if (Theme.taskbarStyle === style || !Theme.validTaskbar(style)) return;
        Theme.taskbarStyle = style;
        Ui.run(["facet-look", "taskbar", style]);
    }

    // 4.3: more taskbar choices
    function setBar(key, value) {
        var o = Object.assign({}, Theme.barOptions);
        o[key] = value;
        Theme.barOptions = o;
        Ui.run(["facet-look", "bar", key, value]);
    }
    function nextBar(key, list) { setBar(key, list[(list.indexOf(Theme.barOption(key)) + 1) % list.length]); }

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
    // 3.4.0: Power & sleep
    function minutesText(m) {
        m = Number(m);
        if (!m) return "Never";
        if (m >= 60) return (m / 60) + (m === 60 ? " hour" : " hours");
        return m + " minutes";
    }
    function nextIdle(key, list) {
        var i = list.indexOf(String(cfg[key]));
        set(key, list[(i + 1) % list.length]);
    }

    function nextClipLength() {
        var list = ["15", "30", "60", "90", "120"];
        var i = list.indexOf(String(cfg.cliplen));
        set("cliplen", list[(i + 1) % list.length]);
    }

    // Invisible catcher (no darkening).
    MouseArea {
        id: catcher
        width: parent.width
        height: parent.height - Theme.barHeight - Theme.gap
        onClicked: Ui.settingsOpen = false
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Ui.settingsOpen = false
    }

    WinFrame {
        id: card
        title: "Settings"
        facet: "settings"
        revealed: win.visible
        onClosed: Ui.settingsOpen = false
        readonly property real room: win.height - Math.max(Ui.oskHeight, Theme.barHeight + Theme.gap)
        width: Math.min(win.width - (win.width < 1000 ? 32 : 100), 1540)
        height: Math.min(room - 40, 880)
        x: Math.round((win.width - width) / 2)
        y: Math.round((room - height) / 2)
        MouseArea { anchors.fill: parent }

        // ── the six groups, as tabs across the top ──
        Rectangle { width: parent.width; height: 58; color: Theme.band }
        Row {
            id: groupsCol
            height: 58
            spacing: -27
            Repeater {
                model: win.groups
                delegate: Item {
                    id: grp
                    required property var modelData
                    required property int index
                    readonly property bool cur: win.current.group === modelData.key && !win.searching
                    width: grpName.implicitWidth + (win.slim ? 54 : 78)
                    height: 58
                    SlantBox { anchors.fill: parent; flatLeft: grp.index === 0; color: grp.cur ? Theme.accent : gm.containsMouse ? Theme.plateHover : Theme.bandTab }
                    Text {
                        id: grpName
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: grp.index === 0 ? -8 : 0
                        text: grp.modelData.title
                        color: grp.cur ? "#ffffff" : Theme.text
                        font.family: Theme.font
                        font.pixelSize: win.slim ? 17 : 20
                        font.weight: Font.DemiBold
                    }
                    MouseArea { id: gm; anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.openGroup(grp.modelData.key) }
                }
            }
        }
        // 4.0: find a setting by what it does ("volume", "corners", "sleep")
        FField {
            id: finder
            anchors.right: parent.right
            anchors.rightMargin: 22
            y: 9
            width: Math.min(250, card.width - groupsCol.width - 50)
            implicitHeight: 40
            placeholder: "Find a setting"
            icon: "search"
            clearOnEsc: true
            onEscaped: Ui.settingsOpen = false          // (only once it's empty)
            onTextChanged: win.find = text
            onAccepted: if (win.shownPages.length > 0) Ui.settingsPage = win.shownPages[0].id
        }

        // ── the dark side: where you are, and the group's pages (or what the search found) ──
        Item {
            id: side
            y: 58
            width: win.listWidth + 96
            height: card.body.height - 58
            readonly property real lean: 84
            SlantBox { width: parent.width; height: parent.height; slant: side.lean; flatLeft: true; color: Theme.glassDeep; color2: Theme.glassDeep2 }
            // your desktop, as it will look
            Item {
                id: mini
                visible: win.current.group === "look" && !win.searching && !win.slim
                x: 30
                y: 30
                width: win.listWidth - 10
                height: visible ? Math.round(width * 0.5) : 0
                clip: true
                Image { anchors.fill: parent; source: visible ? Theme.wallpaperThumb(Theme.metalWall) : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                Rectangle { x: parent.width * 0.2; y: parent.height * 0.26; width: parent.width * 0.52; height: parent.height * 0.42; color: Theme.paper }
                SlantBox { x: parent.width * 0.2; y: parent.height * 0.26 - 11; width: 62; height: 11; flatLeft: true; color: Theme.plateTop }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 18; color: Theme.plateTop }
                Rectangle { y: parent.height - 18; width: parent.width; height: 2; color: Theme.rail }
                SlantBox { anchors.bottom: parent.bottom; width: 40; height: 16; flatLeft: true; round: 0; metal: false; color: Theme.accentOnDark }
                SlantBox { anchors.bottom: parent.bottom; anchors.bottomMargin: 2; x: 44; width: 46; height: 12; color: Theme.plateLight; metal: false }
                BlockMini {
                    readonly property string at: Theme.barOption("clock")
                    anchors.bottom: parent.bottom
                    x: at === "left" ? 34 : at === "right" ? parent.width - width : (parent.width - width) / 2
                    width: 66; height: 26
                }
            }
            Text {
                id: head
                x: 30
                y: mini.y + mini.height + (mini.visible ? 18 : -4)
                width: win.listWidth - 10
                text: win.searching ? (win.shownPages.length === 0 ? "Nothing found" : "Found") : win.groups.filter(g => g.key === win.current.group)[0].title
                color: Theme.plateText
                font.family: Theme.font
                font.pixelSize: win.slim ? 26 : 34
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
            }
            Flickable {
                id: list
                y: head.y + head.height + 16
                width: win.listWidth
                height: side.height - y - 12
                contentHeight: listCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                onContentHeightChanged: returnToBounds()
                Column {
                    id: listCol
                    width: parent.width
                    Text { visible: win.searching && win.shownPages.length === 0; x: 30; text: "Try another word."; color: Theme.plateDim; font.family: Theme.font; font.pixelSize: 18 }
                    Repeater {
                        model: win.listed
                        delegate: Item {
                            id: pg
                            required property var modelData
                            readonly property bool cur: Ui.settingsPage === modelData.id
                            width: listCol.width
                            height: win.listed.length > 8 ? 44 : 50
                            SlantBox { visible: pg.cur || pm.containsMouse; x: 14; width: parent.width - 14; height: parent.height - 4; y: 2; flatLeft: true; loose: true; color: pg.cur ? Theme.accentOnDark : Qt.rgba(1, 1, 1, 0.10) }
                            Icon { id: pgIcon; x: 30; anchors.verticalCenter: parent.verticalCenter; facet: pg.modelData.facet; size: 22; ownInk: pg.cur ? "#ffffff" : Theme.plateText }
                            Text { x: 66; width: parent.width - x - 30; anchors.verticalCenter: parent.verticalCenter; text: pg.modelData.label; color: pg.cur ? "#ffffff" : Theme.plateText; font.family: Theme.font; font.pixelSize: 19; font.weight: pg.cur ? Font.DemiBold : Font.Medium; elide: Text.ElideRight }
                            MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Ui.settingsPage = pg.modelData.id }
                        }
                    }
                }
            }
        }

        // ── the page ──
        Text {
            id: pageName
            x: flick.x + 18
            y: 58 + 24
            width: flick.width
            text: win.current.label
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 32
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            x: flick.x + 18
            y: pageName.y + 40
            width: flick.width
            text: win.current.blurb
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 17
            elide: Text.ElideRight
        }
        Flickable {
            id: flick
            x: side.width + 14
            y: 158
            width: card.width - x - 26
            height: card.body.height - y - 12
            contentHeight: page.implicitHeight + 24
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: page
                width: flick.width - 14
                spacing: 16

                // Alloy: pages come in from the side when you switch.
                ParallelAnimation {
                    id: pageIn
                    NumberAnimation { target: page; property: "opacity"; from: 0; to: 1; duration: Theme.motionFast }
                    NumberAnimation { target: page; property: "x"; from: Theme.reduceMotion ? 0 : 70; to: 0; duration: Theme.reduceMotion ? 0 : 280; easing.type: Easing.OutQuint }
                }

                // Theme & colours (2.0.0 as "Look & feel"; 4.5 split it up)
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "look"
                    spacing: 10
                    SettingRow {
                        title: "Alloy icons"
                        detail: "Alloy's own two-tone shapes for its apps, folders and files. Off: the same shapes on dark plates."
                        switchable: true
                        checked: Theme.iconStyle === "lines"
                        onToggled: on => { Theme.iconStyle = on ? "lines" : "crystal"; Ui.run(["facet-look", "icons", on ? "lines" : "crystal"]); }
                    }
                    // 4.3: themes besides dark
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: thBody.implicitHeight + 32
                        radius: Theme.halo ? 10 : Theme.cornerR(16, 4)
                        color: Theme.halo ? Theme.card : Theme.field
                        border.width: 1
                        border.color: Theme.edge
                        ColumnLayout {
                            id: thBody
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 16
                            anchors.leftMargin: 18
                            spacing: 12
                            Text {
                                text: "Theme"
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 17
                                font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "The colour of the metal. Your accent colour goes on top. Other apps and websites that can be light or dark follow along the next time they open."
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 15
                                wrapMode: Text.WordWrap
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 14
                                Repeater {
                                    model: Theme.themeOrder
                                    delegate: Item {
                                        id: th
                                        required property string modelData
                                        readonly property var t: Theme.themes[modelData]
                                        readonly property bool on: Theme.themeName === modelData
                                        width: 140
                                        height: 132
                                        Rectangle {
                                            id: thCard
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 120
                                            height: 66
                                            radius: Theme.cornerR(8, 2)
                                            border.width: th.on ? 2 : 1
                                            border.color: th.on ? Theme.accentLight : thHover.hovered ? Theme.lit(0.6) : Theme.edge
                                            gradient: Gradient {
                                                GradientStop { position: 0; color: th.t.win }
                                                GradientStop { position: 1; color: th.t.win2 }
                                            }
                                            Rectangle { x: 12; y: 12; width: 46; height: 6; radius: 3; color: th.t.text }
                                            Rectangle { x: 12; y: 24; width: 70; height: 4; radius: 2; color: th.t.dim }
                                            Rectangle { x: 12; y: 33; width: 58; height: 4; radius: 2; color: th.t.faint }
                                            Rectangle { x: 12; y: 45; width: 30; height: 11; radius: Theme.cornerR(4, 1); color: Theme.accent }
                                            Icon {
                                                anchors.right: parent.right
                                                anchors.bottom: parent.bottom
                                                anchors.margins: 9
                                                visible: th.on
                                                facet: "check"
                                                size: 18
                                                tint: th.t.text
                                            }
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.top: thCard.bottom
                                            anchors.topMargin: 7
                                            text: th.t.label
                                            color: th.on ? Theme.text : Theme.dim
                                            font.family: Theme.font
                                            font.pixelSize: 17
                                            font.weight: th.on ? Font.DemiBold : Font.Normal
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.top: thCard.bottom
                                            anchors.topMargin: 29
                                            width: 134
                                            horizontalAlignment: Text.AlignHCenter
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: 2
                                            lineHeight: 0.92
                                            text: th.t.blurb
                                            color: Theme.dim
                                            font.family: Theme.font
                                            font.pixelSize: 14
                                        }
                                        HoverHandler { id: thHover; cursorShape: Qt.PointingHandCursor }
                                        TapHandler { onTapped: { Theme.themeName = th.modelData; Ui.run(["facet-look", "theme", th.modelData]); } }
                                    }
                                }
                            }
                        }
                    }
                    // 3.1.0: accent colour
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: accentCol.implicitHeight + 32
                        radius: Theme.halo ? 10 : Theme.cornerR(16, 4)
                        color: Theme.halo ? Theme.card : Theme.field
                        border.width: 1
                        border.color: Theme.edge
                        ColumnLayout {
                            id: accentCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 16
                            anchors.leftMargin: 18
                            spacing: 12
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 3
                                Text {
                                    Layout.fillWidth: true
                                    text: "Accent colour"
                                    color: Theme.text
                                    font.family: Theme.font
                                    font.pixelSize: 17
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: "The colour of buttons, switches and the app you're using. Changes right away."
                                    color: Theme.dim
                                    font.family: Theme.font
                                    font.pixelSize: 15
                                    wrapMode: Text.WordWrap
                                }
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 12
                                Repeater {
                                    model: Theme.accentOrder
                                    delegate: Item {
                                        id: sw
                                        required property string modelData
                                        readonly property var p: Theme.accents[modelData]
                                        readonly property bool on: Theme.accentName === modelData
                                        width: 84
                                        height: 80
                                        SlantBox {
                                            id: chip
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 74
                                            height: sw.on ? 48 : 40
                                            color: sw.p.a
                                            color2: sw.p.b; metal: false
                                            Icon {
                                                anchors.centerIn: parent
                                                visible: sw.on
                                                facet: "check"
                                                size: 18
                                                tint: "#ffffff"
                                            }
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.top: chip.bottom
                                            anchors.topMargin: 8
                                            text: sw.p.label
                                            color: sw.on ? Theme.text : Theme.dim
                                            font.family: Theme.font
                                            font.pixelSize: 15
                                            font.weight: sw.on ? Font.DemiBold : Font.Normal
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                Theme.accentName = sw.modelData;
                                                Ui.run(["facet-look", "accent", sw.modelData]);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    // 3.8.0: six corner styles, each with a small preview
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: cornerBody.implicitHeight + 32
                        radius: Theme.halo ? 10 : Theme.cornerR(16, 4)
                        color: Theme.halo ? Theme.card : Theme.field
                        border.width: 1
                        border.color: Theme.edge
                        ColumnLayout {
                            id: cornerBody
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 16
                            anchors.leftMargin: 18
                            spacing: 12
                            Text {
                                Layout.fillWidth: true
                                text: "Corner style"
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 17
                                font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "How panels, menus, buttons and tiles are shaped. Changes right away."
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 15
                                wrapMode: Text.WordWrap
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 14
                                Repeater {
                                    model: Theme.cornerStyles
                                    delegate: Item {
                                        id: cs
                                        required property var modelData
                                        readonly property string sid: modelData.id
                                        readonly property bool on: Theme.cornerStyle === sid
                                        readonly property bool rounded: Theme.isRounded(sid)
                                        width: 132
                                        height: 112
                                        Item {
                                            id: sw
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 112
                                            height: 64
                                            readonly property color fillC: cs.on ? Theme.lit(0.22) : Theme.over(0.05)
                                            readonly property color edgeC: cs.on ? Theme.text : (csHover.hovered ? Theme.lit(0.6) : Theme.edge)
                                            Shape {
                                                anchors.fill: parent
                                                visible: !cs.rounded
                                                antialiasing: true
                                                preferredRendererType: Shape.CurveRenderer
                                                ShapePath {
                                                    strokeWidth: cs.on ? 2 : 1.5
                                                    strokeColor: sw.edgeC
                                                    fillColor: sw.fillC
                                                    PathPolyline { path: Theme.cutOutline(cs.sid, Theme.cutFor(cs.sid, false) * 0.75, sw.width, sw.height) }
                                                }
                                            }
                                            Rectangle {
                                                anchors.fill: parent
                                                visible: cs.rounded
                                                color: sw.fillC
                                                border.width: cs.on ? 2 : 1.5
                                                border.color: sw.edgeC
                                                topLeftRadius: Theme.radiusFor(cs.sid, 18, "tl")
                                                topRightRadius: Theme.radiusFor(cs.sid, 18, "tr")
                                                bottomRightRadius: Theme.radiusFor(cs.sid, 18, "br")
                                                bottomLeftRadius: Theme.radiusFor(cs.sid, 18, "bl")
                                            }
                                            Icon {
                                                anchors.centerIn: parent
                                                visible: cs.on
                                                facet: "check"
                                                size: 20
                                            }
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.top: sw.bottom
                                            anchors.topMargin: 8
                                            text: cs.modelData.label
                                            color: cs.on ? Theme.text : Theme.dim
                                            font.family: Theme.font
                                            font.pixelSize: 15
                                            font.weight: cs.on ? Font.DemiBold : Font.Normal
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.top: sw.bottom
                                            anchors.topMargin: 26
                                            width: parent.width
                                            horizontalAlignment: Text.AlignHCenter
                                            text: cs.modelData.blurb
                                            color: Theme.dim
                                            opacity: 0.8
                                            font.family: Theme.font
                                            font.pixelSize: 11
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: 2
                                            elide: Text.ElideRight
                                        }
                                        HoverHandler { id: csHover; cursorShape: Qt.PointingHandCursor }
                                        TapHandler { onTapped: win.setCorners(cs.sid) }
                                    }
                                }
                            }
                        }
                    }
                    SettingRow {
                        title: "Reduce motion"
                        detail: "Fewer animations in menus and windows."
                        switchable: true
                        checked: win.cfg.motion === "reduced"
                        onToggled: on => win.set("motion", on ? "reduced" : "full")
                    }
                    SettingRow {      // 2.3
                        title: "See-through glass"
                        detail: "Start, Quick controls, the taskbar and windows let a little of your background through. Off: solid."
                        switchable: true
                        checked: Theme.glass
                        onToggled: on => win.set("glass", on ? "on" : "off")
                    }
                }

                // 4.5: the taskbar's own page (it was in Look & feel)
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "taskbar"
                    spacing: 10
                    // 3.10.0: taskbar style
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: tbBody.implicitHeight + 32
                        radius: Theme.halo ? 10 : Theme.cornerR(16, 4)
                        color: Theme.halo ? Theme.card : Theme.field
                        border.width: 1
                        border.color: Theme.edge
                        ColumnLayout {
                            id: tbBody
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 16
                            anchors.leftMargin: 18
                            spacing: 12
                            Text {
                                Layout.fillWidth: true
                                text: "Taskbar"
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 17
                                font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "How the taskbar along the bottom looks. It follows your corner style and accent colour. Changes right away."
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 15
                                wrapMode: Text.WordWrap
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 14
                                Repeater {
                                    model: Theme.taskbarStyles
                                    delegate: Item {
                                        id: tb
                                        required property var modelData
                                        readonly property string sid: modelData.id
                                        readonly property bool on: Theme.taskbarStyle === sid
                                        width: 132
                                        height: 112
                                        Rectangle {
                                            id: tbScreen
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 112
                                            height: 64
                                            radius: 6
                                            clip: true
                                            color: Theme.over(0.04)
                                            border.width: tb.on ? 2 : 1.5
                                            border.color: tb.on ? Theme.text : (tbHover.hovered ? Theme.lit(0.6) : Theme.edge)
                                            // edge to edge (Alloy, Clear, Solid)
                                            Rectangle {
                                                visible: ["vertex", "clear", "solid", "tinted", "glow"].indexOf(tb.sid) >= 0
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.bottom: parent.bottom
                                                anchors.margins: 2
                                                height: 13
                                                color: tb.sid === "clear" ? Theme.over(0.06)
                                                     : tb.sid === "tinted" ? Qt.tint(Theme.panelStrong, Theme.acc(0.35)) : tb.sid === "solid" || tb.sid === "glow" ? Theme.solid : Theme.panelStrong
                                                Rectangle {
                                                    anchors.fill: parent
                                                    visible: tb.sid === "glow"
                                                    gradient: Gradient {
                                                        GradientStop { position: 0; color: Theme.acc(0.6) }
                                                        GradientStop { position: 1; color: Theme.acc(0) }
                                                    }
                                                }
                                                Rectangle {
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    height: tb.sid === "solid" || tb.sid === "glow" ? 2 : 1
                                                    gradient: Gradient {
                                                        orientation: Gradient.Horizontal
                                                        GradientStop { position: 0; color: Theme.lit(tb.sid === "solid" ? 1 : 0.7) }
                                                        GradientStop { position: 0.5; color: tb.sid === "solid" ? Theme.lit(0.9) : Theme.over(0.12) }
                                                        GradientStop { position: 1; color: Theme.lit2(tb.sid === "solid" ? 1 : 0.7) }
                                                    }
                                                }
                                            }
                                            // Alloy's own: Bridge
                                            Item {
                                                visible: tb.sid === "halo"
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.bottom: parent.bottom
                                                anchors.margins: 2
                                                height: 13
                                                Rectangle { anchors.fill: parent; color: Theme.plateTop }
                                                Rectangle { width: parent.width; height: 1.5; color: Theme.rail }
                                                SlantBox { width: 18; height: 13; flatLeft: true; round: 0; metal: false; color: Theme.accentOnDark }
                                                BlockMini {
                                                    readonly property string at: Theme.barOption("clock")
                                                    x: at === "left" ? 16 : at === "right" ? parent.width - width : (parent.width - width) / 2
                                                    y: -5; width: 34; height: 18
                                                }
                                            }
                                            // floating
                                            Rectangle {
                                                visible: tb.sid === "floating"
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.bottom: parent.bottom
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                anchors.bottomMargin: 6
                                                height: 11
                                                radius: Theme.roundCorners ? 5 : 2
                                                color: Theme.panelStrong
                                                border.width: 1
                                                border.color: Theme.lit(0.55)
                                            }
                                            // islands
                                            Row {
                                                visible: tb.sid === "islands" || tb.sid === "dock"
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.bottom: parent.bottom
                                                anchors.bottomMargin: 6
                                                spacing: 6
                                                Repeater {
                                                    model: tb.sid === "dock" ? [14, 46, 18] : [20, 34, 30]
                                                    delegate: Rectangle {
                                                        required property int modelData
                                                        width: modelData
                                                        height: 11
                                                        radius: Theme.roundCorners ? 5 : 2
                                                        color: Theme.panelStrong
                                                        border.width: 1
                                                        border.color: Theme.lit(0.55)
                                                    }
                                                }
                                            }
                                            Icon {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                y: 14
                                                visible: tb.on
                                                facet: "check"
                                                size: 20
                                            }
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.top: tbScreen.bottom
                                            anchors.topMargin: 8
                                            text: tb.modelData.label
                                            color: tb.on ? Theme.text : Theme.dim
                                            font.family: Theme.font
                                            font.pixelSize: 15
                                            font.weight: tb.on ? Font.DemiBold : Font.Normal
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.top: tbScreen.bottom
                                            anchors.topMargin: 26
                                            width: parent.width
                                            horizontalAlignment: Text.AlignHCenter
                                            text: tb.modelData.blurb
                                            color: Theme.dim
                                            opacity: 0.8
                                            font.family: Theme.font
                                            font.pixelSize: 11
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: 2
                                            elide: Text.ElideRight
                                        }
                                        HoverHandler { id: tbHover; cursorShape: Qt.PointingHandCursor }
                                        TapHandler { onTapped: win.setTaskbar(tb.sid) }
                                    }
                                }
                            }
                        }
                    }
                    // 4.3: more taskbar choices (facet-look bar KEY VALUE)
                    SettingRow {
                        title: "Taskbar size"
                        detail: "How tall it is, and how big its icons are."
                        choices: [["small", "Small"], ["normal", "Normal"], ["large", "Large"]]
                        current: Theme.barOption("size")
                        onPicked: v => win.setBar("size", v)
                    }
                    // 2.4: Bridge
                    SettingRow {
                        visible: Theme.taskbarStyle === "halo"
                        title: "Clock and weather"
                        detail: "Where their block of metal stands."
                        choices: [["left", "Left"], ["center", "Middle"], ["right", "Right"]]
                        current: Theme.barOption("clock")
                        onPicked: v => win.setBar("clock", v)
                    }
                    SettingRow {
                        title: "Apps on the taskbar"
                        detail: Theme.taskbarStyle === "dock" ? "The Dock style always has them in the middle."
                              : Theme.taskbarStyle === "halo" && Theme.barOption("clock") === "center" ? "Middle puts them right beside the clock." : "Where they line up."
                        choices: Theme.taskbarStyle === "dock" ? [] : Theme.taskbarStyle === "halo" ? [["left", "Left"], ["center", "Middle"], ["right", "Right"]] : [["left", "Left"], ["center", "Middle"]]
                        current: Theme.barOption("apps")
                        onPicked: v => win.setBar("apps", v)
                    }
                    SettingRow {
                        visible: Theme.taskbarStyle === "halo"
                        title: "Clock stands up on an open desktop"
                        detail: "It comes level with the taskbar when a window needs the room. Off: always level."
                        switchable: true
                        checked: Theme.barOption("stand") === "on"
                        onToggled: on => win.setBar("stand", on ? "on" : "off")
                    }
                    SettingRow {
                        visible: Theme.taskbarStyle === "halo"
                        title: "Song that's playing"
                        detail: "Click it to pause. Turn the mouse wheel on it for the next one."
                        switchable: true
                        checked: Theme.barOption("song") === "on"
                        onToggled: on => win.setBar("song", on ? "on" : "off")
                    }
                    SettingRow {
                        visible: Theme.taskbarStyle === "halo"
                        title: "Volume"
                        choices: [["slider", "Slider"], ["number", "Number"]]
                        current: Theme.barOption("volume")
                        onPicked: v => win.setBar("volume", v)
                    }
                    SettingRow {
                        visible: Theme.taskbarStyle === "halo"
                        title: "Show the desktop from the corner"
                        detail: "Click the very end of the taskbar, at the bottom right, and again to bring your windows back."
                        switchable: true
                        checked: Theme.barOption("corner") === "on"
                        onToggled: on => win.setBar("corner", on ? "on" : "off")
                    }
                    SettingRow {
                        visible: Theme.taskbarStyle === "halo"
                        title: "Names of open apps"
                        detail: "Each open app shows its name, while there's room. Off: just icons."
                        switchable: true
                        checked: Theme.barOption("names") === "on"
                        onToggled: on => win.setBar("names", on ? "on" : "off")
                    }
                    SettingRow {
                        title: "Search on the taskbar"
                        detail: Theme.taskbarStyle === "halo" ? "Start searches as you type, so this is extra." : "The Alloy button opens search too, so you can hide this one."
                        action: ({ box: "Search box", icon: "Just the icon", off: "Hidden" })[Theme.taskbarStyle === "halo" && Theme.barOptions.search === undefined ? "off" : Theme.barOption("search")]
                        onActivated: win.nextBar("search", ["box", "icon", "off"])
                    }
                    SettingRow {
                        title: "Date under the clock"
                        switchable: true
                        checked: Theme.barOption("date") === "on"
                        onToggled: on => win.setBar("date", on ? "on" : "off")
                    }
                    SettingRow {
                        title: "Town name by the weather"
                        switchable: true
                        checked: Theme.barOption("weather") === "full"
                        onToggled: on => win.setBar("weather", on ? "full" : "short")
                    }
                    SettingRow {
                        title: "Desktop switcher"
                        detail: "The + and numbers for virtual desktops. Super+Ctrl+Left and Right work either way."
                        switchable: true
                        checked: Theme.barOption("desktops") === "on"
                        onToggled: on => win.setBar("desktops", on ? "on" : "off")
                    }
                    SettingRow {
                        title: "All windows button"
                        detail: "Super+W works either way."
                        switchable: true
                        checked: Theme.barOption("overview") === "on"
                        onToggled: on => win.setBar("overview", on ? "on" : "off")
                    }
                    SettingRow {
                        title: "Auto-hide taskbar"
                        detail: "Slides away so windows and games get the whole screen. Touch the bottom edge to bring it back."
                        switchable: true
                        checked: Ui.taskbarAutoHide
                        onToggled: on => Ui.setTaskbarAutoHide(on)
                    }
                }

                SnapSection { Layout.fillWidth: true; visible: Ui.settingsPage === "snapping" }      // 2.4
                DisplaySection { Layout.fillWidth: true; visible: Ui.settingsPage === "display" }
                // 3.6.0: night light (Alloy on Niri; KDE has its own)
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "display" && Quickshell.env("VERTEX_COMPOSITOR") === "niri"
                    spacing: 10
                    SectionHeading { text: "Night light" }
                    SettingRow {
                        title: "Night light"
                        detail: win.cfg.nightmode === "sunset" ? "Warmer colours from sunset to sunrise in " + (Weather.has && Weather.data.place ? Weather.data.place : "your town") + " (your weather town)."
                            : win.cfg.nightmode === "on" ? "Warmer colours all the time."
                            : "Warmer screen colours that are easier on your eyes at night."
                        action: win.cfg.nightmode === "sunset" ? "Sunset to sunrise" : win.cfg.nightmode === "on" ? "Always on" : "Off"
                        onActivated: win.set("nightmode", ({ off: "sunset", sunset: "on", on: "off" })[win.cfg.nightmode] || "sunset")
                    }
                    SettingRow {
                        visible: win.cfg.nightmode !== "off"
                        title: "Warmth"
                        detail: "How orange the screen gets."
                        action: ({ "4500": "A little", "3500": "Medium", "2700": "A lot" })[win.cfg.nightwarm] || "Medium"
                        onActivated: win.set("nightwarm", ({ "4500": "3500", "3500": "2700", "2700": "4500" })[win.cfg.nightwarm] || "2700")
                    }
                }

                // Sound (4.0: SoundSection.qml: output, input and per-app volume)
                SoundSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "sound" }

                // Equalizer (6.1; its own page in 2.1)
                EqualizerSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "equalizer" }

                // Power & sleep (3.4.0)
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "power"
                    spacing: 10
                    SettingRow {
                        title: "Turn the screen off after"
                        detail: "When you haven't touched the mouse or keyboard. Games and videos keep it on."
                        action: win.minutesText(win.cfg.screenoff)
                        onActivated: win.nextIdle("screenoff", ["5", "10", "15", "30", "60", "0"])
                    }
                    SettingRow {
                        title: "Night Drive after"
                        detail: Number(win.cfg.drive) > 0 && Number(win.cfg.screenoff) > 0 && Number(win.cfg.drive) >= Number(win.cfg.screenoff)
                            ? "The screen goes off before it can start: pick a shorter time here, or a longer one above."
                            : "A quiet road at night with your weather and your town, when you leave the PC alone. Any key brings you back. Games and videos keep it away."
                        action: win.minutesText(win.cfg.drive)
                        onActivated: win.nextIdle("drive", ["3", "5", "10", "20", "0"])
                    }
                    SettingRow {
                        title: "Put the PC to sleep after"
                        detail: "Downloads and games pause while it sleeps. Press a key or the power button to wake it."
                        action: win.minutesText(win.cfg.sleep)
                        onActivated: win.nextIdle("sleep", ["15", "30", "60", "120", "0"])
                    }
                    SettingRow {
                        visible: win.cfg.wol !== "none"
                        title: "Wake from the network"
                        detail: "Lets another device (like your phone) wake this PC over the cable (Wake-on-LAN). Takes effect after you reconnect or restart."
                        switchable: true
                        checked: win.cfg.wol === "on"
                        onToggled: on => win.set("wol", on ? "on" : "off")
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: Quickshell.env("VERTEX_COMPOSITOR") !== "niri"
                        text: "These work on Alloy's new desktop. On KDE, use KDE's power settings."
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 14
                        wrapMode: Text.WordWrap
                    }
                }

                NetworkSection { Layout.fillWidth: true; visible: Ui.settingsPage === "internet" }

                // 3.5.0 pages (each loads its state when it's opened)
                BluetoothSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "bluetooth" }
                KeyboardSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "keyboard" }
                // 4.2: Mouse, Startup apps, Backup
                MouseSection {
                    Layout.fillWidth: true
                    visible: shown
                    shown: win.visible && Ui.settingsPage === "mouse"
                    accel: win.cfg.mouse === "adaptive"
                    onAccelAsked: on => win.set("mouse", on ? "adaptive" : "flat")
                }
                // 6.2: the Corsair mouse and keyboard
                TabletSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "tablet" }
                GearSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "corsair" }
                StartupSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "startup" }
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "startup"
                    spacing: 10
                    SectionHeading { text: "Chrome" }
                    SettingRow {
                        title: "Faster first start"
                        detail: "After you sign in, Alloy quietly reads Chrome's files into memory so the first time you open it is quicker."
                        switchable: true
                        checked: win.cfg.warm !== "off"
                        onToggled: on => win.set("warm", on ? "on" : "off")
                    }
                }
                // 6.0: Alloy Core's pages, and going back to before a change
                CoreSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "core" }
                EachGameSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "eachgame" }
                RulesSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "rules" }
                UndoSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "backup"; onRestored: now => backup.restored(now) }
                BackupSection {
                    id: backup
                    Layout.fillWidth: true
                    visible: shown
                    shown: win.visible && Ui.settingsPage === "backup"
                    // most of the shell follows the files by itself; these are only read at sign-in
                    onRestored: now => {
                        if (now.corners && Theme.validCorner(now.corners)) Theme.cornerStyle = now.corners;
                        Theme.reduceMotion = now.motion === "reduced";
                        Ui.taskbarAutoHide = now.autohide === true;
                        getProc.running = true;
                        Weather.refresh(true);
                    }
                }
                AppsSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "apps" }
                NotifySection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "notify" }
                ControllersSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "controllers" }
                PrintersSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "printers" }
                TimeSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "time" }
                StorageSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "storage" }
                AccessSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "access" }

                // Background
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "appearance"
                    spacing: 10
                    // 3.7.0: pick your background. "Animated" is the northern
                    // lights, moving; the rest are still pictures (Theme.wallpapers).
                    // Christmas snow and New Year fireworks show over any of them.
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: bgCol.implicitHeight + 32
                        radius: Theme.cornerR(12, 0)
                        color: Theme.field
                        border.width: 1
                        border.color: Theme.edge
                        ColumnLayout {
                            id: bgCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 16
                            anchors.leftMargin: 18
                            spacing: 12
                            Text {
                                text: "Background"
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 17
                                font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "Animated is the northern lights, moving slowly; it stops during games. The others are still pictures. For one of your own, open it in Photos and click the background button."
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 15
                                wrapMode: Text.WordWrap
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 14
                                Repeater {
                                    model: [{ id: "on", label: "Animated" }].concat(Theme.ownPicture !== "" ? [{ id: "own", label: "Your picture" }] : []).concat(Theme.wallpapers)
                                    delegate: Item {
                                        id: wp
                                        required property var modelData
                                        readonly property bool on: (win.cfg.background || ("alloy")) === modelData.id
                                        width: 172
                                        height: 112
                                        Rectangle {
                                            id: thumb
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 172
                                            height: 72
                                            radius: Theme.cornerR(10, 0)
                                            color: Theme.ink
                                            clip: true
                                            border.width: wp.on ? 2 : 1
                                            border.color: wp.on ? Theme.text : Theme.edge
                                            Image {
                                                anchors.fill: parent
                                                anchors.margins: wp.on ? 2 : 1
                                                autoTransform: true
                                                sourceSize.width: 344
                                                source: wp.modelData.id === "own" ? Theme.ownPicture : Theme.wallpaperThumb(wp.modelData.id === "on" ? "aurora" : wp.modelData.id)
                                                fillMode: Image.PreserveAspectCrop
                                                asynchronous: true
                                                smooth: true
                                            }
                                            Icon {
                                                anchors.centerIn: parent
                                                visible: wp.modelData.id === "on" && !wp.on
                                                facet: "play"
                                                size: 20
                                            }
                                            Icon {
                                                anchors.centerIn: parent
                                                visible: wp.on
                                                facet: "check"
                                                size: 20
                                            }
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.top: thumb.bottom
                                            anchors.topMargin: 8
                                            text: wp.modelData.label
                                            color: wp.on ? Theme.text : Theme.dim
                                            font.family: Theme.font
                                            font.pixelSize: 15
                                            font.weight: wp.on ? Font.DemiBold : Font.Normal
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                var s = Object.assign({}, win.cfg);
                                                s.background = wp.modelData.id;
                                                s.wallpaper = wp.modelData.id === "on" ? "on" : "off";
                                                win.cfg = s;
                                                Ui.run(["facet-wallpaper", wp.modelData.id]);
                                                // 4.3: your pick beats this year's Christmas background
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Weather (1.6.0)
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "weather"
                    spacing: 10
                    SettingRow {
                        title: "Show weather on the taskbar"
                        detail: "The temperature by the clock. Click it for the next 12 hours and 5 days. In Canada it also shows Environment Canada's storm warnings, with a pop-up when a new one comes in."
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
                        font.pixelSize: 15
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
                        font.pixelSize: 14
                        wrapMode: Text.WordWrap
                    }
                }

                // Gaming
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "gaming"
                    spacing: 10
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
                        title: Quickshell.env("VERTEX_COMPOSITOR") === "niri" ? "Game boost (DLSS, full performance)" : "Game boost (HDR, DLSS, full performance)"
                        detail: "In Steam: game > Properties > Launch Options:  facet-game %command%"
                    }
                    SettingRow {
                        title: "Controllers"
                        detail: "Check that a controller or wheel works."
                        action: "Open"
                        onActivated: Ui.settingsPage = "controllers"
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
                            action: Phone.isShown(modelData.id) ? "Close" : "Open"
                            onActivated: Phone.toggle(modelData.id)
                        }
                    }
                    PhonePairing { Layout.fillWidth: true; shown: win.visible && Ui.settingsPage === "phone" }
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
                    AccountSection { Layout.fillWidth: true; shown: win.visible && Ui.settingsPage === "account" }
                    SettingRow {
                        visible: win.accounts.length < 2
                        title: "Load my desktop while the PC starts"
                        detail: "It loads locked, behind the sign-in screen, so it's there the moment you type your password. Apps that start by themselves still wait for you. Changes from the next start."
                        switchable: true
                        checked: win.cfg.early !== "off"
                        onToggled: on => win.set("early", on ? "on" : "off")
                    }

                    // 1.3.3: other accounts on this PC; an empty extra one can be removed.
                    Repeater {
                        model: win.accounts.filter(acct => !acct.you)
                        SettingRow {
                            required property var modelData
                            title: modelData.full !== modelData.name ? modelData.full + " (" + modelData.name + ")" : modelData.name
                            detail: win.confirmRemove === modelData.name
                                ? "Remove " + modelData.name + "? Alloy only does it if the account holds nothing of its own, and keeps a backup."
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
                        font.pixelSize: 15
                    }
                }

                // Updates
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "updates"
                    spacing: 10
                    SettingRow {
                        title: "Alloy OS " + Ui.version
                        detail: Updates.ready ? "Alloy OS " + Updates.stagedVersion + " is ready. Restart your PC to install it." : "Check for updates, see what's new, or go back a version."
                        action: "Open Alloy Updates"
                        onActivated: Ui.openUpdates()
                    }
                    SettingRow {
                        title: "Install updates automatically"
                        detail: "Alloy looks every few minutes and downloads quietly. A pop-up tells you when it's ready."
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
                        Image { source: "mark.png"; Layout.preferredWidth: 104; Layout.preferredHeight: 72; sourceSize.width: 208; smooth: true; mipmap: true }
                        ColumnLayout {
                            spacing: 2
                            Text { text: "Alloy OS " + Ui.version; color: Theme.text; font.family: Theme.font; font.pixelSize: 20; font.weight: Font.DemiBold }
                            Text { text: "Built on Bazzite · " + (Quickshell.env("VERTEX_COMPOSITOR") === "niri" ? "Niri" : "KDE Plasma") + " · Linux"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 16 }
                        }
                    }
                    AboutSection { Layout.fillWidth: true; shown: win.visible && Ui.settingsPage === "about" }
                    SettingRow {
                        title: "Report a problem"
                        detail: "Say what went wrong in a line. Also under a right-click on the Alloy button."
                        action: "Report"
                        onActivated: Ui.reportProblem()
                    }
                    SettingRow {
                        title: "Your reports"
                        detail: "What you've sent, and what's been fixed."
                        action: "Show"
                        onActivated: Ui.openReports()
                    }
                    SettingRow {
                        title: "Welcome tour"
                        action: "Show"
                        onActivated: { Ui.settingsOpen = false; Ui.welcomeOpen = true; }
                    }
                    SettingRow {
                        visible: Quickshell.env("VERTEX_COMPOSITOR") !== "niri"
                        title: "Classic Plasma desktop"
                        detail: "Turns Alloy off for this account (run facet-session --facet to come back)."
                        action: "Switch"
                        onActivated: { Ui.settingsOpen = false; Ui.run(["facet-session", "--classic"]); }
                    }
                }
            }
        }
    }
}
