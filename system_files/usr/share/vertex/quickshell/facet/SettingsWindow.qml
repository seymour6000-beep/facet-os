import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Sunholm's Settings (Far Sun, Jan 1): the taskbar's line of light goes up and around it. One
// list down the side: six groups, and the open one shows its pages. The page itself is plain
// lines. (Until 6.0.1 a row here opened KDE's System Settings; every page people need is our
// own now.)
PanelWindow {
    id: win

    // (made hidden and shown a moment later: everything that happens when it opens, happens the first time too)
    property bool made: false
    Component.onCompleted: Qt.callLater(() => win.made = true)
    visible: made && Ui.settingsOpen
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
        { id: "look",         label: "Theme & colours",  facet: "palette",         group: "look",     blurb: "Theme, accent colour, corners, glass and motion" },
        { id: "appearance",   label: "Background",       facet: "background",      group: "look",     blurb: "Background pictures, and your own photo" },
        { id: "taskbar",      label: "Taskbar",          facet: "taskbar",         group: "look",     blurb: "Style, size, what's on it, and where" },
        { id: "live",         label: "Live desktop",     facet: "desktops",        group: "look",     blurb: "Weather, games, music and more on the desktop" },
        { id: "scenes",       label: "Scenes",           facet: "shifter",         group: "look",     blurb: "One shift sets the whole PC up" },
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
        { id: "account",      label: "Account",          facet: "user",            group: "net",      blurb: "Your picture, name and password" },
        { id: "backup",       label: "Backup",           facet: "save",            group: "net",      blurb: "Your settings in one file, and back again" },
        { id: "updates",      label: "Updates",          facet: "update",          group: "pc",       blurb: "Sunholm version and automatic updates" },
        { id: "storage",      label: "Storage",          facet: "drive",           group: "pc",       blurb: "How full your drives are, and cleaning up" },
        { id: "files",        label: "Files & search",   facet: "files",           group: "pc",       blurb: "Fast file search" },
        { id: "time",         label: "Date & time",      facet: "clock",           group: "pc",       blurb: "24-hour clock and time zone" },
        { id: "access",       label: "Accessibility",    facet: "eye",             group: "pc",       blurb: "Bigger text and a bigger pointer" },
        { id: "core",         label: "Core",      facet: "chip",            group: "pc",       blurb: "The engine behind Sunholm, part by part" },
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
        look: "look & feel theme light mode dark mode black accent colour color animate lighting corners cut round glass motion animation",
        appearance: "appearance background wallpaper picture photo animated",
        taskbar: "taskbar bar style floating islands dock vertex clear solid tinted glow size icons centre center search clock date weather town desktops auto-hide hide left right middle song music volume corner show desktop",
        live: "widgets widget plates desktop weather game music temperature heat phone rail side",
        scenes: "scene shifter gear mode trucking gaming music movie quiet neutral routine profile",
        snapping: "snap windows side by side half halves quarter corner layout layouts split tile tiling arrange drag edge resize gap",
        weather: "town city temperature celsius fahrenheit forecast storm warning snow alert",
        gaming: "clips record fps overlay controller dlss windows anti-cheat boost steam",
        controllers: "controller gamepad joystick wheel xbox playstation test buttons rumble logitech pedals",
        keyboard: "layout language repeat num lock keys emoji",
        mouse: "pointer speed scroll wheel acceleration swap buttons left-handed cursor",
        tablet: "touch screen touchscreen tablet mode on-screen keyboard osk rotate rotation turn portrait landscape swipe pen stylus surface finger",
        corsair: "corsair harpoon k70 truck turn signals blinker hazard mouse keyboard lights rgb colour color dpi macro remap buttons battery icue sniper",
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
        account: "picture photo face profile avatar name password user remove change sign-in faster start load desktop early",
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
    // The list is a fixed width, so the page always gets the rest.
    readonly property bool slim: card.width < 1240
    readonly property int listWidth: slim ? 270 : 360

    onVisibleChanged: {
        if (visible) {
            panel.enter();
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
            var ok = list.width <= win.listWidth + 1 && flick.width >= 400 && page.width >= 380;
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

    readonly property real ground: win.height - Math.max(Ui.oskHeight, Theme.barHeight + Theme.gap)          // the line
    LinePanel { id: panel; y: win.ground; width: win.width; x0: card.x; x1: card.x + card.width; tall: card.height; corner: 34; fill: Theme.glassPage; fill2: Theme.light ? Theme.glassPage : Theme.glassDeep2 }
    Item {
        id: card
        readonly property alias glassArea: area
        GlassShape { id: area; on: win.visible && panel.up === 1; left: card.x + 8; top: win.ground - card.height + 8; w: card.width - 16; h: card.height - 8; slant: 0; cut: Theme.cutCorners ? 32 : 0 }
        width: Math.min(win.width - (win.width < 1000 ? 48 : 160), 1620)
        height: Math.min(win.ground - 36, 1080)
        x: Math.round((win.width - width) / 2)
        y: win.ground - height + (1 - panel.up) * 90
        opacity: Math.max(0, panel.up * 1.6 - 0.6)

        // ── the list: the groups, and the open one's pages (or what the search found) ──
        // 4.0: find a setting by what it does ("volume", "corners", "sleep")
        FField {
            id: finder
            x: 32
            y: 32
            width: win.listWidth - 16
            implicitHeight: 46
            placeholder: "Find a setting"
            icon: "search"
            clearOnEsc: true
            onEscaped: Ui.settingsOpen = false          // (only once it's empty)
            onTextChanged: win.find = text
            onAccepted: if (win.shownPages.length > 0) Ui.settingsPage = win.shownPages[0].id
        }
        component NavRow: Item {
            id: nav
            property string text: ""
            property string facet: ""
            property bool on: false               // the page you're on
            property bool head: false             // a group
            property bool open: false             // the group it's in
            signal hit()
            width: parent ? parent.width : 0
            height: head ? 54 : 44
            SlantBox { visible: nav.on || navHit.containsMouse; anchors.fill: parent; anchors.topMargin: 2; anchors.bottomMargin: 2; round: 11; metal: false; color: nav.on ? Theme.acc(Theme.light ? 0.16 : 0.34) : Theme.over(0.06) }
            Rectangle { visible: nav.on; x: 0; anchors.verticalCenter: parent.verticalCenter; width: 3; height: parent.height - 20; radius: 1.5; color: Theme.light ? Theme.accent : Theme.accentLight }
            Icon { visible: nav.facet !== ""; x: 16; anchors.verticalCenter: parent.verticalCenter; facet: nav.facet; size: 23 }
            Text { x: 56; width: parent.width - x - 14; anchors.verticalCenter: parent.verticalCenter; text: nav.text; color: nav.on || nav.head || navHit.containsMouse ? Theme.text : Theme.dim; font.family: Theme.font; font.pixelSize: nav.head ? 20 : 18; font.weight: nav.on || nav.open ? Font.DemiBold : Font.Medium; elide: Text.ElideRight }
            MouseArea { id: navHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: nav.hit() }
        }
        Flickable {
            id: list
            x: 32
            y: 94
            width: win.listWidth - 16
            height: card.height - y - 92
            contentHeight: listCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            onContentHeightChanged: returnToBounds()
            Column {
                id: listCol
                width: parent.width
                Text { visible: win.searching && win.shownPages.length === 0; x: 16; topPadding: 12; text: "Nothing found. Try another word."; color: Theme.dim; font.family: Theme.font; font.pixelSize: 17 }
                Repeater {
                    model: win.searching ? win.shownPages : []
                    NavRow { required property var modelData; facet: modelData.facet; text: modelData.label; on: Ui.settingsPage === modelData.id; onHit: Ui.settingsPage = modelData.id }
                }
                Repeater {
                    model: win.searching ? [] : win.groups
                    Column {
                        id: grp
                        required property var modelData
                        readonly property bool cur: win.current.group === modelData.key
                        width: listCol.width
                        NavRow { head: true; open: grp.cur; facet: grp.modelData.facet; text: grp.modelData.title; onHit: win.openGroup(grp.modelData.key) }
                        Repeater {
                            model: grp.cur ? win.listed : []
                            NavRow { required property var modelData; text: modelData.label; on: Ui.settingsPage === modelData.id; onHit: Ui.settingsPage = modelData.id }
                        }
                        Item { visible: grp.cur; width: 1; height: 8 }
                    }
                }
            }
        }
        // what this PC runs
        Item {
            x: 32
            width: win.listWidth - 16
            height: 62
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 20
            Rectangle { anchors.fill: parent; radius: Theme.soft(11); visible: verHit.containsMouse; color: Theme.over(0.06) }
            FacetLogo { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; colored: !Theme.light; ink: Theme.accent }
            Column {
                x: 62
                anchors.verticalCenter: parent.verticalCenter
                Text { text: Ui.osLabel(); color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                Text { text: Updates.ready ? Updates.stagedVersion + " is ready" : "Updates"; color: Updates.ready ? Theme.good : Theme.dim; font.family: Theme.font; font.pixelSize: 15 }
            }
            MouseArea { id: verHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { finder.text = ""; Ui.settingsPage = "updates"; } }
        }

        // ── the page ──
        Text {
            id: pageName
            x: flick.x + 18
            y: 28
            width: flick.width - 80
            text: win.current.label
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 38
            font.weight: Font.Medium
            elide: Text.ElideRight
        }
        Text {
            x: flick.x + 18
            y: pageName.y + 48
            width: flick.width - 80
            text: win.current.blurb
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 18
            elide: Text.ElideRight
        }
        IconButton { anchors.right: parent.right; anchors.rightMargin: 26; y: 26; implicitWidth: 46; implicitHeight: 46; facet: "close"; iconSize: 17; tint: Theme.text; onClicked: Ui.settingsOpen = false }
        Flickable {
            id: flick
            x: win.listWidth + 52
            y: 116
            width: card.width - x - 34
            height: card.height - y - 20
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
                        title: "Two-tone icons"
                        detail: "Our own two-tone shapes for apps, folders and files. Off: the same shapes on dark plates."
                        switchable: true
                        checked: Theme.iconStyle === "lines"
                        onToggled: on => { Theme.iconStyle = on ? "lines" : "crystal"; Ui.run(["facet-look", "icons", on ? "lines" : "crystal"]); }
                    }
                    // 4.3: themes besides dark
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: thBody.implicitHeight + 32
                        radius: Theme.soft(10)
                        color: Theme.card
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
                                text: "The colours of windows, panels and the taskbar. Your accent colour goes on top. Other apps and websites that can be light or dark follow along the next time they open."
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
                                            radius: Theme.cornerR(8)
                                            border.width: th.on ? 2 : 1
                                            border.color: th.on ? Theme.accentLight : thHover.hovered ? Theme.lit(0.6) : Theme.edge
                                            gradient: Gradient {
                                                GradientStop { position: 0; color: th.t.win }
                                                GradientStop { position: 1; color: th.t.win2 }
                                            }
                                            Rectangle { x: 12; y: 12; width: 46; height: 6; radius: 3; color: th.t.text }
                                            Rectangle { x: 12; y: 24; width: 70; height: 4; radius: 2; color: th.t.dim }
                                            Rectangle { x: 12; y: 33; width: 58; height: 4; radius: 2; color: th.t.faint }
                                            Rectangle { x: 12; y: 45; width: 30; height: 11; radius: Theme.cornerR(4); color: Theme.accent }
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
                        radius: Theme.soft(10)
                        color: Theme.card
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
                    SettingRow {      // from Vertex 3.9
                        title: "Animate accent colour"
                        detail: "Your colour slowly drifts between two tones on the line of light, glows and buttons. Holds still while a window fills the screen, like a game, and with Reduce motion on."
                        switchable: true
                        checked: Theme.accentAnimate
                        onToggled: on => { Theme.accentAnimate = on; Ui.run(["facet-look", "accent-animate", on ? "on" : "off"]); }
                    }
                    SettingRow {
                        title: "Corners"
                        detail: "Round, or cut at an angle like Vertex: on the line of light around panels, on buttons and on windows."
                        choices: [["round", "Round"], ["cut", "Cut"]]
                        current: Theme.cutCorners ? "cut" : "round"
                        onPicked: value => { Theme.cutCorners = value === "cut"; Ui.run(["facet-look", "corners", value]); }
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
                    // 4.3: more taskbar choices (facet-look bar KEY VALUE)
                    BarStyles {
                        Layout.fillWidth: true
                        Layout.leftMargin: 16
                        Layout.rightMargin: 16
                        Layout.topMargin: 6
                        Layout.bottomMargin: 8
                        onPicked: v => win.setBar("style", v)
                    }
                    SettingRow {
                        title: "Taskbar size"
                        detail: "How tall it is, and how big its icons are."
                        choices: [["small", "Small"], ["normal", "Normal"], ["large", "Large"]]
                        current: Theme.barOption("size")
                        onPicked: v => win.setBar("size", v)
                    }
                    // 2.4: Bridge
                    SettingRow {
                        visible: Theme.barStyle !== "dock"
                        title: "Clock and weather"
                        detail: Theme.barStyle === "line" ? "Where the line curves up over them." : "Where they are."
                        choices: [["left", "Left"], ["center", "Middle"], ["right", "Right"]]
                        current: Theme.barOption("clock")
                        onPicked: v => win.setBar("clock", v)
                    }
                    SettingRow {
                        visible: Theme.barStyle !== "dock"
                        title: "Apps on the taskbar"
                        detail: Theme.barOption("clock") === "center" ? "Middle puts them right beside the clock." : "Where they line up."
                        choices: [["left", "Left"], ["center", "Middle"], ["right", "Right"]]
                        current: Theme.barOption("apps")
                        onPicked: v => win.setBar("apps", v)
                    }
                    SettingRow {
                        visible: Theme.barStyle === "line"
                        title: "Clock stands up on an open desktop"
                        detail: "It comes level with the taskbar when a window needs the room. Off: always level."
                        switchable: true
                        checked: Theme.barOption("stand") === "on"
                        onToggled: on => win.setBar("stand", on ? "on" : "off")
                    }
                    SettingRow {
                        title: "Song that's playing"
                        detail: "Click it to pause. Turn the mouse wheel on it for the next one."
                        switchable: true
                        checked: Theme.barOption("song") === "on"
                        onToggled: on => win.setBar("song", on ? "on" : "off")
                    }
                    SettingRow {
                        title: "Volume"
                        choices: [["slider", "Slider"], ["number", "Number"]]
                        current: Theme.barOption("volume")
                        onPicked: v => win.setBar("volume", v)
                    }
                    SettingRow {
                        title: "Show the desktop from the corner"
                        detail: "Click the very end of the taskbar, at the bottom right, and again to bring your windows back."
                        switchable: true
                        checked: Theme.barOption("corner") === "on"
                        onToggled: on => win.setBar("corner", on ? "on" : "off")
                    }
                    SettingRow {
                        title: "Names of open apps"
                        detail: "Each open app shows its name, while there's room. Off: just icons."
                        switchable: true
                        checked: Theme.barOption("names") === "on"
                        onToggled: on => win.setBar("names", on ? "on" : "off")
                    }
                    SettingRow {
                        title: "Search on the taskbar"
                        detail: "Start searches as you type, so this is extra."
                        action: ({ box: "Search box", icon: "Just the icon", off: "Hidden" })[Theme.barOptions.search === undefined ? "off" : Theme.barOption("search")]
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
                        text: "These work on Sunholm's new desktop. On KDE, use KDE's power settings."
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
                        detail: "After you sign in, Sunholm quietly reads Chrome's files into memory so the first time you open it is quicker."
                        switchable: true
                        checked: win.cfg.warm !== "off"
                        onToggled: on => win.set("warm", on ? "on" : "off")
                    }
                }
                // 6.0: Alloy Core's pages, and going back to before a change
                CoreSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "core" }
                EachGameSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "eachgame" }
                RulesSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "rules" }
                ScenesSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "scenes" }
                LiveSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "live" }
                UndoSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "backup"; onRestored: now => backup.restored(now) }
                BackupSection {
                    id: backup
                    Layout.fillWidth: true
                    visible: shown
                    shown: win.visible && Ui.settingsPage === "backup"
                    // most of the shell follows the files by itself; these are only read at sign-in
                    onRestored: now => {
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
                        radius: Theme.cornerR(12)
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
                                            radius: Theme.cornerR(10)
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
                                ? "Remove " + modelData.name + "? Sunholm only does it if the account holds nothing of its own, and keeps a backup."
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
                        title: Ui.osLabel()
                        detail: Updates.ready ? Ui.osLabel(Updates.stagedVersion) + " is ready. Restart your PC to install it." : Updates.canDownload ? Ui.osLabel(Updates.availableVersion) + " is out. It's optional." : "Check for updates, see what's new, or go back a version."
                        action: "Open Updates"
                        onActivated: Ui.openUpdates()
                    }
                    SettingRow {
                        title: "Download new versions by themselves"
                        detail: Updates.autoOn ? "On: a pop-up tells you when one is ready to install." : "Off: Sunholm tells you about a new version and waits for you to choose it."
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
                        Image { source: "mark.png"; Layout.preferredWidth: 104; Layout.preferredHeight: 78; sourceSize.width: 208; smooth: true; mipmap: true }
                        ColumnLayout {
                            spacing: 2
                            Text { text: Ui.osLabel(); color: Theme.text; font.family: Theme.font; font.pixelSize: 20; font.weight: Font.DemiBold }
                            Text { text: "Built on Fedora · " + (Quickshell.env("VERTEX_COMPOSITOR") === "niri" ? "Niri" : "KDE Plasma") + " · Linux"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 16 }
                        }
                    }
                    AboutSection { Layout.fillWidth: true; shown: win.visible && Ui.settingsPage === "about" }
                    SettingRow {
                        title: "Report a problem"
                        detail: "Say what went wrong in a line. Also under a right-click on the Sunholm button."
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
                        detail: "Turns Sunholm off for this account (run facet-session --facet to come back)."
                        action: "Switch"
                        onActivated: { Ui.settingsOpen = false; Ui.run(["facet-session", "--classic"]); }
                    }
                }
            }
        }
    }
}
