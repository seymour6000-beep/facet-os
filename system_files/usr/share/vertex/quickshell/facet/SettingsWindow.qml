import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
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

    property var cfg: ({ wallpaper: "on", background: "on", mouse: "flat", search: "on", motion: "full", warm: "on",
                         clips: "off", cliplen: "30", overlay: "off", needswindows: "on",
                         screenoff: "15", sleep: "0", wol: "none", nightmode: "off", nightwarm: "3500" })

    // 2.0.0: every page opens with a picture header ("hero"): `headline` is its big line.
    readonly property var pages: [
        { id: "display",    label: "Display",        facet: "display",    headline: "Your screen",          blurb: "Screen, resolution and night light" },
        { id: "sound",      label: "Sound",          facet: "sound",      headline: "Sound",                blurb: "Speakers, microphone and each app's volume" },
        { id: "power",      label: "Power & sleep",  facet: "power",      headline: "Power & sleep",        blurb: "Screen off, sleep and waking from the network" },
        { id: "bluetooth",  label: "Bluetooth",      facet: "bluetooth",  headline: "Bluetooth",            blurb: "Headphones, controllers and other devices" },
        { id: "internet",   label: "Internet",       facet: "internet",   headline: "Get online",           blurb: "Cable, Wi-Fi and connection details" },
        { id: "look",       label: "Theme & colours", facet: "palette",   headline: "Make Vertex yours",    blurb: "Theme, accent colour, corner style, motion and holidays" },
        { id: "appearance", label: "Background",     facet: "background", headline: "Your background",      blurb: "Background pictures, and your own photo" },
        { id: "taskbar",    label: "Taskbar",        facet: "taskbar",    headline: "Your taskbar",         blurb: "Style, size, and what's on it" },
        { id: "weather",    label: "Weather",        facet: "weather-partly", headline: "Weather",          blurb: "Your town, °C or °F, on or off" },
        { id: "gaming",     label: "Gaming",         facet: "controller", headline: "Ready to play",        blurb: "Clips, FPS overlay, controllers and game boost" },
        { id: "controllers", label: "Controllers",   facet: "controller", headline: "Your controllers",     blurb: "Controllers and wheels, and whether they work" },
        { id: "keyboard",   label: "Keyboard",       facet: "keyboard",        headline: "Keyboard",             blurb: "Layout, key repeat and Num Lock" },
        { id: "mouse",      label: "Mouse",          facet: "mouse",      headline: "Mouse",                blurb: "Pointer and scroll speed, acceleration and buttons" },
        { id: "phone",      label: "Phone link",     facet: "phone",      headline: "Your phone and PC",    blurb: "Your phones on this PC" },
        { id: "apps",       label: "Default apps",   facet: "apps",       headline: "Default apps",         blurb: "Which app opens links, music, videos and more" },
        { id: "startup",    label: "Startup apps",   facet: "startup",    headline: "When you sign in",     blurb: "Apps that open by themselves" },
        { id: "notify",     label: "Notifications",  facet: "bell",       headline: "Notifications",        blurb: "Turn notifications off for one app" },
        { id: "printers",   label: "Printers",       facet: "print",      headline: "Printers",             blurb: "Your printers and test pages" },
        { id: "storage",    label: "Storage",        facet: "drive",       headline: "Storage",              blurb: "How full your drives are, and cleaning up" },
        { id: "files",      label: "Files & search", facet: "files",      headline: "Find anything",        blurb: "Fast file search" },
        { id: "security",   label: "Security",       facet: "shield-ok",  headline: "Stay protected",       blurb: "Firewall and protection" },
        { id: "time",       label: "Date & time",    facet: "clock",      headline: "Date & time",          blurb: "24-hour clock and time zone" },
        { id: "access",     label: "Accessibility",  facet: "eye",        headline: "Easier to use",        blurb: "Bigger text and a bigger pointer" },
        { id: "account",    label: "Account",        facet: "user",       headline: "Your account",         blurb: "Your name and password" },
        { id: "backup",     label: "Backup",         facet: "save",       headline: "Keep your settings",   blurb: "Your settings in one file, and back again" },
        { id: "updates",    label: "Updates",        facet: "update",     headline: "Stay up to date",      blurb: "Vertex OS version and automatic updates" },
        { id: "about",      label: "About",          facet: "display",   headline: "This PC",              blurb: "This PC, bug reports and the tour" }
    ]
    // 4.0: words the search at the top of the list finds each page by
    readonly property var words: ({
        display: "resolution refresh rate hertz hz scale size bigger monitor screen night light warm warmth orange sunset",
        sound: "volume speakers headset headphones microphone mic mute audio output input app",
        power: "sleep screen off idle wake network lan suspend",
        bluetooth: "headphones controller pair device battery connect",
        internet: "wifi wi-fi ethernet cable network password ip connect",
        look: "look & feel theme light mode dark mode black accent colour color corner style motion animation holiday christmas snow new year",
        appearance: "appearance christmas background wallpaper picture photo animated",
        taskbar: "taskbar bar style floating islands dock glow size icons centre center search clock date weather town desktops auto-hide hide",
        weather: "town city temperature celsius fahrenheit forecast storm warning snow alert",
        gaming: "clips record fps overlay controller dlss windows anti-cheat boost steam",
        controllers: "controller gamepad joystick wheel xbox playstation test buttons rumble logitech pedals",
        keyboard: "layout language repeat num lock keys emoji",
        mouse: "pointer speed scroll wheel acceleration swap buttons left-handed cursor",
        startup: "start-up autostart open sign in login steam discord boot chrome faster",
        backup: "back up save restore export import reinstall settings file usb",
        phone: "android iphone kde connect pair battery text",
        apps: "default browser links music video photos pdf email open with",
        notify: "notifications pop-up mute do not disturb alerts",
        printers: "print printer test page",
        storage: "disk drive space full clean free cache",
        files: "search find file names index",
        security: "firewall virus scan secure boot hosting encrypted",
        time: "clock 24-hour time zone date",
        access: "bigger text pointer cursor size reduce motion accessibility",
        account: "name password user remove change sign-in",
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

        // Soft glow behind the page, in your accent (4.0: it really fades out now;
        // it used to be a flat ellipse with a visible edge across the page).
        Item {
            id: glow
            anchors.fill: parent
            anchors.margins: 2
            clip: true
            Shape {
                width: glow.width
                height: glow.height
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: 0
                    strokeColor: "transparent"
                    fillGradient: RadialGradient {
                        centerX: glow.width * 0.62; centerY: -glow.height * 0.05
                        focalX: centerX; focalY: centerY
                        centerRadius: glow.width * 0.52
                        GradientStop { position: 0.0; color: Theme.acc(0.22) }
                        GradientStop { position: 0.5; color: Theme.acc2(0.09) }
                        GradientStop { position: 1.0; color: Theme.acc2(0.0) }
                    }
                    PathPolyline { path: Theme.cutOutline(Theme.cornerStyle, Theme.cut, glow.width, glow.height) }
                }
            }
        }

        // Page list: its own darker glass strip down the left.
        Rectangle {
            id: navStrip
            x: 10; y: 10
            width: win.navWidth + 16
            height: card.height - 20
            radius: Theme.cornerR(22, 6)
            color: Theme.shade(0.22)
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

            // 4.0: find a setting by what it does ("volume", "corners", "sleep")
            FField {
                id: finder
                Layout.fillWidth: true
                Layout.bottomMargin: 6
                placeholder: "Find a setting"
                icon: "search"
                clearOnEsc: true
                onTextChanged: win.find = text
                onAccepted: if (win.shownPages.length > 0) Ui.settingsPage = win.shownPages[0].id
            }
            Text {
                visible: win.shownPages.length === 0
                Layout.fillWidth: true
                Layout.leftMargin: 10
                text: "Nothing found. Try another word."
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 13
                wrapMode: Text.WordWrap
            }

            // 3.5.0: 21 pages: the list scrolls when it doesn't fit
            Flickable {
                id: navFlick
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: navCol.implicitHeight
                // 4.0: a page opened from somewhere else is scrolled to in the list
                function reveal(item) {
                    var top = item.y - 8, bottom = item.y + item.height + 8;
                    if (top < contentY) contentY = Math.max(0, top);
                    else if (bottom > contentY + height) contentY = Math.min(Math.max(0, contentHeight - height), bottom - height);
                }
                Behavior on contentY { enabled: !navFlick.moving; NumberAnimation { duration: Theme.motionNormal; easing.type: Easing.OutCubic } }
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ColumnLayout {
                    id: navCol
                    width: parent.width
                    spacing: 3
                    Repeater {
                        model: win.shownPages
                        delegate: Item {
                            id: pg
                            required property var modelData
                            readonly property bool cur: Ui.settingsPage === modelData.id
                            onCurChanged: if (cur) Qt.callLater(() => navFlick.reveal(pg))
                            Layout.fillWidth: true
                            implicitHeight: 38

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.cornerR(13, 4)
                                color: pg.cur ? Theme.acc(0.16) : (pm.containsMouse ? Theme.hover : "transparent")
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
                                    radius: Theme.cornerR(9, 3)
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
                }
            }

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

                // Hero (2.0.0): a short picture band at the top of every page — the
                // page's icon, name and summary over a soft blue-violet faceted
                // gradient. Drawn here, so no image files are needed.
                Item {
                    id: hero
                    Layout.fillWidth: true
                    Layout.bottomMargin: 4
                    implicitHeight: 150
                    readonly property real w: width
                    readonly property real h: height
                    readonly property real c: Theme.roundCorners ? 0 : Theme.cut

                    Shape {
                        anchors.fill: parent
                        antialiasing: true
                        preferredRendererType: Shape.CurveRenderer
                        // the band: deep navy into violet, cut at top-left and bottom-right
                        ShapePath {
                            strokeWidth: 1
                            strokeColor: Theme.edge
                            fillGradient: LinearGradient {
                                x1: 0; y1: 0; x2: hero.w; y2: hero.h
                                // 4.0: deep night, warmed by your accent (was always blue to violet)
                                GradientStop { position: 0.0; color: Qt.tint(Theme.light ? Theme.win : "#0f1530", Theme.acc(0.08)) }
                                GradientStop { position: 0.55; color: Qt.tint(Theme.light ? Theme.win2 : "#121536", Theme.acc(0.14)) }
                                GradientStop { position: 1.0; color: Qt.tint(Theme.light ? Theme.win2 : "#17143c", Theme.acc2(0.24)) }
                            }
                            PathPolyline { path: Theme.cutOutline(Theme.cornerStyle, hero.c, hero.w, hero.h) }
                        }
                        // far ridges (violet)
                        ShapePath {
                            strokeWidth: 0
                            strokeColor: "transparent"
                            fillColor: Theme.acc2(0.16)
                            PathPolyline { path: [Qt.point(hero.w * 0.34, hero.h), Qt.point(hero.w * 0.50, hero.h * 0.22), Qt.point(hero.w * 0.58, hero.h * 0.40), Qt.point(hero.w * 0.72, hero.h * 0.08), Qt.point(hero.w * 0.86, hero.h * 0.34), Qt.point(hero.w, hero.h * 0.26), Qt.point(hero.w, hero.h - hero.c), Qt.point(hero.w - hero.c, hero.h), Qt.point(hero.w * 0.34, hero.h)] }
                        }
                        // near ridges (blue)
                        ShapePath {
                            strokeWidth: 0
                            strokeColor: "transparent"
                            fillColor: Theme.acc(0.13)
                            PathPolyline { path: [Qt.point(hero.w * 0.46, hero.h), Qt.point(hero.w * 0.60, hero.h * 0.54), Qt.point(hero.w * 0.67, hero.h * 0.68), Qt.point(hero.w * 0.80, hero.h * 0.42), Qt.point(hero.w * 0.92, hero.h * 0.64), Qt.point(hero.w, hero.h * 0.58), Qt.point(hero.w, hero.h - hero.c), Qt.point(hero.w - hero.c, hero.h), Qt.point(hero.w * 0.46, hero.h)] }
                        }
                        // facet lines down from the peaks
                        ShapePath {
                            strokeWidth: 1
                            strokeColor: Qt.rgba(0.70, 0.76, 1, 0.12)
                            fillColor: "transparent"
                            startX: hero.w * 0.72; startY: hero.h * 0.08
                            PathLine { x: hero.w * 0.67; y: hero.h * 0.68 }
                            PathMove { x: hero.w * 0.50; y: hero.h * 0.22 }
                            PathLine { x: hero.w * 0.54; y: hero.h }
                            PathMove { x: hero.w * 0.80; y: hero.h * 0.42 }
                            PathLine { x: hero.w * 0.84; y: hero.h }
                        }
                        // darker on the left so the words read clearly
                        ShapePath {
                            strokeWidth: 0
                            strokeColor: "transparent"
                            fillGradient: LinearGradient {
                                x1: 0; y1: 0; x2: hero.w * 0.65; y2: 0
                                GradientStop { position: 0.0; color: Theme.light ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0.03, 0.04, 0.10, 0.55) }
                                GradientStop { position: 1.0; color: Theme.light ? Qt.rgba(1, 1, 1, 0) : Qt.rgba(0.03, 0.04, 0.10, 0) }
                            }
                            PathPolyline { path: [Qt.point(hero.c, 0), Qt.point(hero.w * 0.65, 0), Qt.point(hero.w * 0.65, hero.h), Qt.point(0, hero.h), Qt.point(0, hero.c), Qt.point(hero.c, 0)] }
                        }
                        // lit edge at the top-left cut
                        ShapePath {
                            strokeWidth: 1.5
                            strokeColor: Theme.edgeLit
                            fillColor: "transparent"
                            PathPolyline { path: [Qt.point(0, hero.c + hero.h * 0.3), Qt.point(0, hero.c), Qt.point(hero.c, 0), Qt.point(hero.c + hero.w * 0.15, 0)] }
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 28
                        anchors.rightMargin: 64
                        spacing: 18
                        Rectangle {
                            implicitWidth: 58
                            implicitHeight: 58
                            radius: Theme.cornerR(16, 6)
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: Theme.accent }
                                GradientStop { position: 1.0; color: Theme.accent2 }
                            }
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 1
                                radius: Math.max(0, parent.radius - 1)
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.28) }
                                    GradientStop { position: 0.5; color: Theme.over(0.0) }
                                }
                            }
                            Icon { anchors.centerIn: parent; facet: win.current.facet; size: 28; tint: "#ffffff" }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            Text {
                                Layout.fillWidth: true
                                text: win.current.label.toUpperCase()
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                font.letterSpacing: 1.6
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: win.current.headline
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 30
                                font.weight: Font.Bold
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
                    }
                    IconButton {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 12
                        anchors.rightMargin: 12
                        implicitWidth: 38
                        implicitHeight: 38
                        facet: "close"
                        iconSize: 18
                        tint: Theme.text
                        onClicked: Ui.settingsOpen = false
                    }
                }

                // Theme & colours (2.0.0 as "Look & feel"; 4.5 split it up)
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "look"
                    spacing: 10
                    // 5.0: the whole look at once
                    SettingRow {
                        title: Theme.lifts ? "Halo, the Vertex 5 look" : "The Vertex 5 look"
                        detail: Theme.lifts ? "One line of light along the taskbar that lifts up to make Start and the other panels. You can go back to exactly how Vertex looked before 5.0; your accent colour stays either way."
                                            : "Halo: one line of light along the taskbar that lifts up to make Start and the other panels. Changes the theme, corners, taskbar, icons and background."
                        action: Theme.lifts ? "Back to the Vertex 4 look" : "Switch to Halo"
                        onActivated: Ui.run(["facet-look", "whole", Theme.lifts ? "classic" : "halo"])
                    }
                    SettingRow {
                        title: "Line icons"
                        detail: "Vertex's own apps, folders and files as simple lines. Off: the crystal icons from Vertex 4."
                        switchable: true
                        checked: Theme.iconStyle === "lines"
                        onToggled: on => { Theme.iconStyle = on ? "lines" : "crystal"; Ui.run(["facet-look", "icons", on ? "lines" : "crystal"]); }
                    }
                    // 4.3: themes besides dark
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: thBody.implicitHeight + 32
                        radius: Theme.cornerR(16, 4)
                        color: Theme.field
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
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "The colour of the glass itself. Your accent colour goes on top. Other apps and websites that can be light or dark follow along the next time they open."
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 13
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
                                        width: 132
                                        height: 112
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
                                            font.pixelSize: 13
                                            font.weight: th.on ? Font.DemiBold : Font.Normal
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.top: thCard.bottom
                                            anchors.topMargin: 25
                                            text: th.t.blurb
                                            color: Theme.faint
                                            font.family: Theme.font
                                            font.pixelSize: 10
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
                        radius: Theme.cornerR(16, 4)
                        color: Theme.field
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
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: "The colour of edges, glows, switches, buttons and the Vertex mark. Changes right away."
                                    color: Theme.dim
                                    font.family: Theme.font
                                    font.pixelSize: 13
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
                                        Rectangle {
                                            id: chip
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 56
                                            height: 42
                                            radius: Theme.cornerR(10, 0)
                                            clip: !Theme.roundCorners
                                            gradient: Gradient {
                                                orientation: Gradient.Horizontal
                                                GradientStop { position: 0; color: sw.p.a }
                                                GradientStop { position: 1; color: sw.p.b }
                                            }
                                            border.width: sw.on ? 2 : 0
                                            border.color: Theme.text
                                            // the Vertex cut on the top-left corner
                                            Rectangle {
                                                visible: !Theme.roundCorners
                                                width: 14
                                                height: 14
                                                rotation: 45
                                                x: -7
                                                y: -7
                                                color: Theme.light ? Theme.win2 : "#141a2b"
                                            }
                                            Icon {
                                                anchors.centerIn: parent
                                                visible: sw.on
                                                facet: "check"
                                                size: 18
                                            }
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.top: chip.bottom
                                            anchors.topMargin: 8
                                            text: sw.p.label
                                            color: sw.on ? Theme.text : Theme.dim
                                            font.family: Theme.font
                                            font.pixelSize: 13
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
                    // 3.9.0: animated versions of every accent colour
                    SettingRow {
                        title: "Animate accent colour"
                        detail: "Your colour slowly shimmers between its two tones on every edge, glow and button. Holds still during games and with Reduce motion on."
                        switchable: true
                        checked: Theme.accentAnimate
                        onToggled: on => {
                            Theme.accentAnimate = on;
                            Ui.run(["facet-look", "accent-animate", on ? "on" : "off"]);
                        }
                    }
                    // 3.8.0: six corner styles, each with a small preview
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: cornerBody.implicitHeight + 32
                        radius: Theme.cornerR(16, 4)
                        color: Theme.field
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
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "How panels, menus, buttons and tiles are shaped. Changes right away."
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 13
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
                                            font.pixelSize: 13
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
                                            font.pixelSize: 10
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
                    SectionHeading { text: "Holidays" }
                    // 3.2.0: holiday themes
                    SettingRow {
                        title: "Holiday themes"
                        detail: Theme.season !== "" && Theme.seasonPreview === ""
                            ? (Theme.season === "christmas" ? "Christmas is on now (Dec 24–26): red and green, with snow on the desktop." : "New Year is on now (Dec 30 – Jan 2): gold and violet, with fireworks on the desktop.")
                            : "Christmas from Dec 24 to 26 (red and green, snow) and New Year from Dec 30 to Jan 2 (gold and violet, fireworks). Your own colour comes back after."
                        switchable: true
                        checked: Theme.holidaysOn
                        onToggled: on => Ui.run(["facet-look", "holidays", on ? "on" : "off"])
                    }
                    SettingRow {        // 4.3
                        title: "Snow piles up"
                        detail: "At Christmas, snow settles on the taskbar and on top of windows that aren't maximized. It falls off when you move them."
                        switchable: true
                        checked: Theme.snowPile
                        onToggled: on => Ui.run(["facet-look", "snow", on ? "on" : "off"])
                    }
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 40
                        Row {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Try it now:"
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 13
                            }
                            FButton {
                                text: Theme.seasonPreview === "christmas" ? "Christmas ✓" : "Christmas"
                                onClicked: Ui.run(["facet-look", "preview", "christmas"])
                            }
                            FButton {
                                text: Theme.seasonPreview === "newyear" ? "New Year ✓" : "New Year"
                                onClicked: Ui.run(["facet-look", "preview", "newyear"])
                            }
                            FButton {
                                visible: Theme.seasonPreview !== ""
                                text: "Stop"
                                primary: true
                                onClicked: Ui.run(["facet-look", "preview", "off"])
                            }
                        }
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
                        radius: Theme.cornerR(16, 4)
                        color: Theme.field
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
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "How the taskbar along the bottom looks. It follows your corner style and accent colour. Changes right away."
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 13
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
                                            // edge to edge (Vertex, Clear, Solid)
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
                                            font.pixelSize: 13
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
                                            font.pixelSize: 10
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
                        action: ({ small: "Small", normal: "Normal", large: "Large" })[Theme.barOption("size")]
                        onActivated: win.nextBar("size", ["small", "normal", "large"])
                    }
                    SettingRow {
                        title: "Apps on the taskbar"
                        detail: Theme.taskbarStyle === "dock" ? "The Dock style always has them in the middle." : "Next to the search box, or in the middle of the screen."
                        action: Theme.taskbarStyle === "dock" ? "" : Theme.barOption("apps") === "center" ? "Middle" : "Left"
                        onActivated: win.nextBar("apps", ["left", "center"])
                    }
                    SettingRow {
                        title: "Search on the taskbar"
                        detail: "The Vertex button opens search too, so you can hide this one."
                        action: ({ box: "Search box", icon: "Just the icon", off: "Hidden" })[Theme.barOption("search")]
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

                DisplaySection { Layout.fillWidth: true; visible: Ui.settingsPage === "display" }
                // 3.6.0: night light (Vertex on Niri; KDE has its own)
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
                        text: "These work on Vertex's new desktop. On KDE, use KDE's power settings."
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 12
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
                StartupSection { Layout.fillWidth: true; visible: shown; shown: win.visible && Ui.settingsPage === "startup" }
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.settingsPage === "startup"
                    spacing: 10
                    SectionHeading { text: "Chrome" }
                    SettingRow {
                        title: "Faster first start"
                        detail: "After you sign in, Vertex quietly reads Chrome's files into memory so the first time you open it is quicker."
                        switchable: true
                        checked: win.cfg.warm !== "off"
                        onToggled: on => win.set("warm", on ? "on" : "off")
                    }
                }
                BackupSection {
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
                    // 3.7.0: pick your background. "Animated" drifts slowly over
                    // Vertex Glow; the rest are still pictures (Theme.wallpapers).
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
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "Animated slowly drifts and stops during games. The others are still pictures. For one of your own, open it in Photos and click the background button."
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 13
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
                                        readonly property bool on: Theme.shownWall(win.cfg.background || (win.cfg.wallpaper === "off" ? "prism" : "on")) === modelData.id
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
                                                source: wp.modelData.id === "own" ? Theme.ownPicture : Theme.wallpaperThumb(wp.modelData.id === "on" ? "glow" : wp.modelData.id)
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
                                            font.pixelSize: 13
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
                                                if (Theme.holidayWall !== "") Ui.run(["facet-look", "holiday-background", "skip"]);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    SettingRow {
                        title: "Christmas background"
                        detail: "A Christmas picture from Dec 24 to 26, a different one each day. Yours comes back after. Never over a photo of your own."
                        switchable: true
                        checked: Theme.holidayBackground !== "off" && Theme.holidayBackground !== String(Theme.seasonClock.date.getFullYear())
                        onToggled: on => Ui.run(["facet-look", "holiday-background", on ? "on" : "off"])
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
                        detail: "Vertex looks every few minutes and downloads quietly. A pop-up tells you when it's ready."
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
                            Text { text: "Built on Bazzite · " + (Quickshell.env("VERTEX_COMPOSITOR") === "niri" ? "Niri" : "KDE Plasma") + " · Linux"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
                        }
                    }
                    AboutSection { Layout.fillWidth: true; shown: win.visible && Ui.settingsPage === "about" }
                    SettingRow {
                        title: "Report a problem"
                        detail: "Say what went wrong in a line. Also under a right-click on the Vertex button."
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
                        detail: "Turns Vertex off for this account (run facet-session --facet to come back)."
                        action: "Switch"
                        onActivated: { Ui.settingsOpen = false; Ui.run(["facet-session", "--classic"]); }
                    }
                }
            }
        }
    }
}
