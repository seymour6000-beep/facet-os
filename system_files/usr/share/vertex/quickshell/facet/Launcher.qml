import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "lib/logic.js" as Logic

// Start menu. Alloy: a drawer as wide as the screen that slides up out of the taskbar
// (Greg's pick): search and your recent files on the left, your apps in the middle, your
// last Steam games, then you and power on the right. On a narrower or upright screen it
// is the compact panel: the same pieces, stacked. Typing
// turns the apps into results (the games make room; matching files show on the right).
// Enter opens the selected app, or searches the web in Chrome when nothing
// matches. "All apps" shows everything. Esc or a click outside closes.
PanelWindow {
    id: win

    visible: Ui.launcherOpen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-launcher"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property string query: ""
    // 3.6.0: files matching the search, under the apps
    property var found: []
    onQueryChanged: {
        found = [];
        if (query.trim().length >= 2) findDelay.restart();
    }
    SystemClock {
        id: todayClock
        precision: SystemClock.Minutes
    }
    Timer {
        id: findDelay
        interval: 250
        onTriggered: {
            if (findProc.running) findProc.running = false;
            findProc.command = ["facet-find-files", win.query.trim(), "--limit", "5"];
            findProc.running = true;
        }
    }
    Process {
        id: findProc
        stdout: StdioCollector {
            onStreamFinished: {
                var l = win.parseFiles(this.text);
                if (win.query.trim().length >= 2) win.found = l;
            }
        }
    }
    property int selected: 0
    // "All apps" pressed: the full list instead of pins (search always shows results).
    property bool showAll: false
    readonly property bool home: query === "" && !showAll
    readonly property bool resting: query === "" && (home || wide)       // nothing typed: games and recent files show
    readonly property var results: Apps.search(query)
    readonly property var pins: Apps.pins
    readonly property var shown: home ? pins : results
    // Roughly 100 px per app tile, 3 to 8 columns depending on the space.
    // (4.0: exactly what the grid shows, so Down goes to the app right below; on an
    // ultrawide it showed 20 across while the keys counted 14)
    readonly property int columns: Math.max(3, Math.floor(grid.width / tileW))
    readonly property int tileW: home && pins.length <= 12 ? 138 : 112      // 4.0: roomier tiles while they fit in two rows

    // From the helpers (facet-steam-recent, facet-recent-files); empty hides the section.
    property var games: []
    property var files: []
    readonly property bool showGames: games.length > 0 && resting && !typing
    readonly property bool wide: Theme.lifts && width >= 1880 && !Theme.tablet      // Alloy: the full-width drawer
    readonly property bool typing: Ui.oskHeight > 0      // 6.3: the on-screen keyboard is up: only the search and what it finds

    readonly property int tileRadius: Theme.cornerR(12, 4)
    readonly property string userName: Ui.accountName

    // 3.6.0: "ipc call launcher search TEXT"
    Connections {
        target: Ui
        function onLauncherSearchChanged() {
            if (Ui.launcherSearch === "") return;
            input.text = Ui.launcherSearch;
            win.query = Ui.launcherSearch;
            Ui.launcherSearch = "";
        }
    }
    onVisibleChanged: {
        if (visible) {
            query = "";
            input.text = "";
            showAll = wide;              // the drawer has room for every app
            selected = 0;
            input.forceActiveFocus();
            refresh();
        }
    }
    onWideChanged: if (visible && query === "") showAll = wide      // a window only gets its width just after it opens
    Component.onCompleted: refresh()

    function refresh() {
        if (!gamesProc.running) gamesProc.running = true;
        if (!filesProc.running) filesProc.running = true;
        watchdog.restart();
    }
    // Helper output is checked field by field: bad JSON or odd entries are dropped.
    function parseList(txt) {
        try {
            var v = JSON.parse(txt);
            return Array.isArray(v) ? v : [];
        } catch (e) {
            return [];
        }
    }
    function parseGames(txt) {
        return parseList(txt).filter(g => g && typeof g.name === "string" && g.name !== ""
                                       && /^[0-9]+$/.test(String(g.appid))).slice(0, 6);
    }
    function parseFiles(txt) {
        return parseList(txt).filter(f => f && typeof f.path === "string" && f.path.charAt(0) === "/"
                                       && typeof f.name === "string").slice(0, 5);
    }
    function fileUrl(path) {
        if (!path || path.charAt(0) !== "/") return "";
        return "file://" + path.split("/").map(p => encodeURIComponent(p)).join("/");
    }
    function hueOf(appid) {
        var n = parseInt(appid, 10) || 0;
        return (n * 0.618034) % 1;
    }
    function play(game) {
        if (!game || !/^[0-9]+$/.test(String(game.appid))) return;
        Ui.run(["facet-open", "steam", "steam://rungameid/" + game.appid]);
        Ui.launcherOpen = false;
    }
    function openFile(f) {
        if (!f || typeof f.path !== "string" || f.path.charAt(0) !== "/") return;
        Ui.run(["xdg-open", f.path]);
        Ui.launcherOpen = false;
    }
    function kindIcon(kind) {
        if (kind === "image") return "photo";
        if (kind === "video") return "video";
        if (kind === "audio") return "music";
        if (kind === "document") return "doc-new";
        if (kind === "folder") return "folder";
        return "files";
    }

    function launchIndex(i) {
        if (home) {
            if (i >= 0 && i < pins.length) {
                Apps.open(pins[i].id);
                Ui.launcherOpen = false;
            }
        } else if (i >= 0 && i < results.length) {
            Apps.launch(results[i]);
            Ui.launcherOpen = false;
        } else if (query.trim() !== "") {
            webSearch();
        }
    }
    // lock and sleep happen at once; the rest go through the power menu and its countdown
    function power(id) {
        if (id === "lock" || id === "sleep") { Ui.launcherOpen = false; Ui.run(["facet-power", id]); }
        else Ui.powerAction(id);
    }
    function webSearch() {
        Ui.run(["facet-chrome", Logic.webSearchUrl(query)]);
        Ui.launcherOpen = false;
    }
    function move(delta) {
        if (shown.length === 0) return;
        selected = Math.max(0, Math.min(shown.length - 1, selected + delta));
        grid.positionViewAtIndex(selected, GridView.Contain);
    }
    function setShowAll(on) {
        showAll = on;
        selected = 0;
        input.forceActiveFocus();
    }
    // Right-click: pin or unpin. Pins you added yourself ("app:<id>") can be unpinned here.
    function togglePinAt(item) {
        if (!item) return;
        if (home) {
            if (typeof item.id === "string" && item.id.indexOf("app:") === 0)
                Apps.togglePin({ id: item.id.substring(4) });
        } else {
            Apps.togglePin(item);
        }
    }

    Process {
        id: gamesProc
        command: ["facet-steam-recent", "--limit", "6"]
        stdout: StdioCollector {
            onStreamFinished: win.games = win.parseGames(this.text)
        }
    }
    Process {
        id: filesProc
        command: ["facet-recent-files", "--limit", "5"]
        stdout: StdioCollector {
            onStreamFinished: win.files = win.parseFiles(this.text)
        }
    }
    // The helpers only read a few files; never let one hang around.
    Timer {
        id: watchdog
        interval: 8000
        onTriggered: {
            if (gamesProc.running) gamesProc.running = false;
            if (filesProc.running) filesProc.running = false;
        }
    }

    // Invisible catcher (no darkening, 1.1.0): clicking outside closes the launcher.
    MouseArea {
        id: backdrop
        anchors.fill: parent
        onClicked: Ui.launcherOpen = false
    }

    // 5.0 Halo: Start is lifted out of the taskbar's line of light (LiftCard.qml):
    // search on top, your apps with your recent files beside them, your last Steam
    // games in a row, you and power along the bottom.
    LiftCard {
        id: card
        revealed: win.visible
        x: win.wide ? 0 : Theme.lifts ? 34 : 16
        width: win.wide ? parent.width : Math.min(parent.width - x * 2, 1240)
        readonly property int foot: Math.max(Ui.oskHeight, Theme.barHeight + Theme.gap)
        height: Math.min(parent.height - foot - gap - 30, body.wants + 52)
        y: parent.height - foot - gap - height

        // Swallow clicks so they don't reach the backdrop.
        MouseArea { anchors.fill: parent }

        GridLayout {
            id: body
            anchors.fill: parent
            anchors.margins: 26
            anchors.topMargin: win.wide ? 34 : 28
            anchors.leftMargin: win.wide ? 52 : 26
            anchors.rightMargin: win.wide ? 52 : 26
            columnSpacing: win.wide ? 64 : 26
            rowSpacing: 18
            columns: win.wide ? 4 : 2
            readonly property real gamesW: win.wide ? Math.min(620, win.width * 0.19) : width
            readonly property int gamesAcross: win.wide ? 2 : 4
            readonly property real cardW: Math.floor((gamesW - 16 * (gamesAcross - 1)) / gamesAcross)
            // (fixed, so the panel doesn't jump about while you type)
            readonly property int gridH: win.typing ? Math.max(130, win.height - Ui.oskHeight - 200) : 2 * 122 + 24
            readonly property real wants: win.wide ? Math.max(392, win.games.length > 0 ? 26 + (win.games.length > 2 ? 2 : 1) * (cardW * 0.467 + 46) + 16 : 0) : 50 + 18 + gridH + 18 + (win.games.length > 0 && !win.typing ? 26 + (width - 48) / 4 * 0.467 + 46 + 18 : 0) + 42

            // ------------------------------------------------ search
            Rectangle {
                Layout.row: 0
                Layout.column: 0
                Layout.columnSpan: win.wide ? 1 : 2
                Layout.fillWidth: !win.wide
                Layout.preferredWidth: win.wide ? 420 : -1
                Layout.alignment: Qt.AlignTop
                implicitHeight: 50
                radius: win.tileRadius
                color: Theme.field
                border.width: 1
                border.color: input.activeFocus ? Theme.acc(0.6) : Theme.edge
                // 4.0: a lit accent line under the field while you type in it
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    width: input.activeFocus ? parent.width - 2 : 0
                    height: 2
                    Behavior on width { NumberAnimation { duration: Theme.motionSlow; easing.type: Easing.OutCubic } }
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Theme.accent }
                        GradientStop { position: 1.0; color: Theme.accent2 }
                    }
                }

                Icon {
                    id: searchIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    names: ["search-symbolic", "edit-find-symbolic", "edit-find"]
                    facet: "search"
                    size: 18
                    tint: Theme.dim
                }

                TextInput {
                    id: input
                    readonly property string said: text
                    onSaidChanged: Ui.launcherTyped = said
                    anchors.left: searchIcon.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    selectionColor: Theme.accent
                    font.family: Theme.font
                    font.pixelSize: 18
                    clip: true
                    focus: true
                    onTextChanged: {
                        win.query = text;
                        win.selected = 0;
                    }
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) {
                            Ui.launcherOpen = false;
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            win.launchIndex(win.selected);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Down) {
                            win.move(win.columns);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Up) {
                            win.move(-win.columns);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Right && text === "") {
                            win.move(1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Left && text === "") {
                            win.move(-1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Tab) {
                            win.move(event.modifiers & Qt.ShiftModifier ? -1 : 1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Backspace && text === "" && win.showAll) {
                            win.setShowAll(false);
                            event.accepted = true;
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: input.text === ""
                        text: "Type to search"
                        color: Theme.faint
                        font: input.font
                    }
                }
            }
            // ------------------------------------------------ apps, and files beside them
                ColumnLayout {
                    Layout.row: win.wide ? 0 : 1
                    Layout.column: win.wide ? 1 : 0
                    Layout.rowSpan: win.wide ? 2 : 1
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: win.wide ? -1 : body.gridH
                    spacing: 10
                    Rectangle {
                        Layout.fillWidth: true
                        visible: win.query.trim() !== ""
                        implicitHeight: 42
                        radius: win.tileRadius
                        color: webMouse.containsMouse ? Theme.hover : Theme.field
                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 14
                            anchors.right: parent.right
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10
                            Icon {
                                id: webIcon
                                anchors.verticalCenter: parent.verticalCenter
                                names: ["com.google.Chrome", "google-chrome", "web-browser"]
                                size: 20
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - webIcon.width - 10
                                textFormat: Text.PlainText
                                text: "Search the web for “" + win.query.trim() + "”"
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }
                        }
                        MouseArea {
                            id: webMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.webSearch()
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 18
                        Text {
                            Layout.fillWidth: true
                            text: win.query !== "" ? (win.results.length + (win.results.length === 1 ? " result" : " results"))
                                  : (win.showAll ? "All apps" : "Your apps")
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                        }
                        Text {
                            visible: win.query === ""
                            text: win.showAll ? (win.wide ? "Pinned only" : "‹ Back") : "All apps ›"
                            color: allMouse.containsMouse ? Theme.text : Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 12
                            MouseArea {
                                id: allMouse
                                anchors.fill: parent
                                anchors.margins: -6
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.setShowAll(!win.showAll)
                            }
                        }
                    }
                    GridView {
                        id: grid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        model: win.shown
                        cellWidth: Math.floor(width / win.columns)
                        cellHeight: Math.max(96, Math.min(126, cellWidth * 0.94))
                        boundsBehavior: Flickable.StopAtBounds
                        currentIndex: win.selected

                        delegate: Item {
                            id: cell
                            required property var modelData
                            required property int index
                            width: grid.cellWidth
                            height: grid.cellHeight
                            readonly property bool isPin: win.home
                            readonly property bool pinnedApp: !cell.isPin && Apps.isPinned(cell.modelData)

                            // Facet cascade (1.2.0): tiles light up along a diagonal, like
                            // light catching the facets of a crystal. Only when the menu
                            // opens, not while you type.
                            readonly property int diag: Math.floor(index / win.columns) + index % win.columns
                            function cascade() {
                                if (win.query !== "" || Theme.reduceMotion || diag > 14) { opacity = 1; scale = 1; return; }
                                appear.restart();
                            }
                            Component.onCompleted: cascade()
                            Connections {
                                target: win
                                function onVisibleChanged() { if (win.visible) cell.cascade(); }
                            }
                            SequentialAnimation {
                                id: appear
                                PropertyAction { target: cell; property: "opacity"; value: 0 }
                                PropertyAction { target: cell; property: "scale"; value: 0.9 }
                                PauseAnimation { duration: cell.diag * 22 }
                                ParallelAnimation {
                                    NumberAnimation { target: cell; property: "opacity"; to: 1; duration: Theme.motionNormal; easing.type: Easing.OutCubic }
                                    NumberAnimation { target: cell; property: "scale"; to: 1; duration: Theme.motionNormal; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
                                }
                            }

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 4
                                radius: win.tileRadius
                                color: cellMouse.pressed ? Theme.pressed : cellMouse.containsMouse ? Theme.hover : "transparent"
                                border.width: cell.index === win.selected ? 1 : 0
                                border.color: Theme.lit(0.45)
                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                                // the picked one: your accent rising from a lit edge at the bottom
                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    radius: parent.radius
                                    visible: cell.index === win.selected
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: Theme.acc(0.14) }
                                        GradientStop { position: 1.0; color: Theme.acc(0.14) }
                                    }
                                }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 8
                                    width: parent.width - 12
                                    // the icon, big, on its own (4.0: it has its own crystal edge now,
                                    // so no second box around it); it lifts a little under the pointer
                                    Item {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: win.tileW > 110 ? 60 : 52
                                        height: width
                                        scale: cellMouse.pressed ? 0.95 : cellMouse.containsMouse ? 1.07 : 1
                                        Behavior on scale { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutBack } }
                                        Icon {
                                            anchors.centerIn: parent
                                            name: cell.modelData.icon || ""
                                            names: cell.modelData.icons || ["application-x-executable"]
                                            size: win.tileW > 110 ? 56 : 46
                                            letter: (cell.modelData.name || "?").charAt(0)

                                            // "Needs Windows" badge (1.4.0)
                                            Rectangle {
                                                visible: !cell.isPin && Apps.needsWindows(cell.modelData)
                                                anchors.right: parent.right
                                                anchors.bottom: parent.bottom
                                                anchors.margins: -8
                                                width: 20
                                                height: 20
                                                radius: 10
                                                color: Theme.panelStrong
                                                border.width: 1
                                                border.color: Theme.warn
                                                Icon { anchors.centerIn: parent; facet: "windows"; size: 13 }
                                            }
                                        }
                                    }
                                    Text {
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        textFormat: Text.PlainText
                                        text: cell.modelData.name || ""
                                        color: Theme.text
                                        font.family: Theme.font
                                        font.pixelSize: 13
                                        font.weight: cell.index === win.selected ? Font.DemiBold : Font.Normal
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }
                                }

                                MouseArea {
                                    id: cellMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    // 1.7.0: right-click pins the app to the taskbar (or unpins it)
                                    onClicked: mouse => {
                                        if (mouse.button === Qt.RightButton) win.togglePinAt(cell.modelData);
                                        else win.launchIndex(cell.index);
                                    }
                                }
                                // pinned mark + hint (app list and search only)
                                Rectangle {
                                    visible: !cell.isPin && (cell.pinnedApp || (cellMouse.containsMouse && !Theme.touch))
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 4
                                    height: 18
                                    width: pinHint.implicitWidth + 12
                                    radius: 9
                                    color: cell.pinnedApp ? Theme.acc(0.30) : Theme.over(0.06)
                                    Text {
                                        id: pinHint
                                        anchors.centerIn: parent
                                        text: cell.pinnedApp ? "Pinned" : Theme.touch ? "Hold to pin" : "Right-click to pin"
                                        color: cell.pinnedApp ? Theme.text : Theme.faint
                                        font.family: Theme.font
                                        font.pixelSize: 10
                                    }
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: !win.home && win.results.length === 0
                            text: win.found.length > 0 ? "No apps match." : "No apps match. Press Enter to search the web."
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 14
                        }
                    }
                }
                ColumnLayout {
                    visible: win.wide || (win.resting ? win.files.length > 0 : win.found.length > 0)
                    Layout.row: 1
                    Layout.column: win.wide ? 0 : 1
                    Layout.preferredWidth: win.wide ? 420 : 300
                    Layout.maximumWidth: win.wide ? 420 : 300
                    Layout.fillHeight: true
                    spacing: 4
                    Text {
                        visible: win.resting ? win.files.length > 0 : win.found.length > 0
                        Layout.bottomMargin: 6
                        text: win.resting ? "Recent files" : "Files"
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }
                    Repeater {
                        model: win.resting ? win.files : win.found
                        delegate: Rectangle {
                            id: fileRow
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 46
                            radius: win.tileRadius
                            color: fileMouse.containsMouse ? Theme.hover : "transparent"
                            Icon {
                                id: fileIcon
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                facet: win.kindIcon(fileRow.modelData.kind || "")
                                names: ["text-x-generic"]
                                size: 22
                                tint: fileMouse.containsMouse ? Theme.accentLight : Theme.dim
                            }
                            Column {
                                anchors.left: fileIcon.right
                                anchors.leftMargin: 12
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1
                                Text {
                                    width: parent.width
                                    text: fileRow.modelData.name || ""
                                    textFormat: Text.PlainText
                                    color: Theme.text
                                    font.family: Theme.font
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideMiddle
                                }
                                Text {
                                    width: parent.width
                                    text: [fileRow.modelData.folder || "", fileRow.modelData.when || ""].filter(x => x !== "").join(" · ")
                                    color: Theme.faint
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }
                            MouseArea {
                                id: fileMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.openFile(fileRow.modelData)
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }

            // ------------------------------------------------ games, as wide pictures
            ColumnLayout {
                visible: win.showGames
                Layout.row: win.wide ? 0 : 2
                Layout.column: win.wide ? 2 : 0
                Layout.rowSpan: win.wide ? 2 : 1
                Layout.columnSpan: win.wide ? 1 : 2
                Layout.fillWidth: !win.wide
                Layout.preferredWidth: win.wide ? body.gamesW : -1
                Layout.alignment: Qt.AlignTop
                spacing: 12
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 18
                    Text {
                        Layout.fillWidth: true
                        text: "Games"
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }
                    Text {      // 4.1
                        text: "Big screen ›"
                        color: bigMouse.containsMouse ? Theme.text : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 12
                        MouseArea {
                            id: bigMouse
                            anchors.fill: parent
                            anchors.margins: -8
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Ui.openBig()
                        }
                    }
                }
                Grid {
                    id: gameRow
                    Layout.fillWidth: true
                    readonly property real cardH: cardW * 0.467 + 46
                    Layout.preferredHeight: win.wide ? implicitHeight : cardH
                    columns: body.gamesAcross
                    // 5.0: Steam's wide pictures, four across, the name underneath
                    readonly property real cardW: win.wide ? body.cardW : Math.floor((width - spacing * 3) / 4)
                    spacing: 16
                    clip: true
                    Repeater {
                        model: win.showGames ? win.games : []
                        delegate: Item {
                            id: gameCard
                            required property var modelData
                            required property int index
                            readonly property real hue: win.hueOf(gameCard.modelData.appid)
                            readonly property bool windowsOnly: Apps.windowsOnly[String(gameCard.modelData.appid)] === true
                            readonly property bool hot: gameMouse.containsMouse || playMouse.containsMouse
                            width: gameRow.cardW
                            height: gameRow.cardH
                            visible: index < 4

                            Rectangle {
                                id: gamePic
                                width: parent.width
                                height: Math.round(gameRow.cardW * 0.467)
                                radius: win.tileRadius
                                clip: true
                                // fallback colour when Steam has no picture cached
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: Qt.hsla(gameCard.hue, 0.45, 0.20, 1) }
                                    GradientStop { position: 1.0; color: Qt.hsla(gameCard.hue, 0.60, 0.42, 1) }
                                }
                                Image {
                                    anchors.fill: parent
                                    source: win.fileUrl(gameCard.modelData.art || gameCard.modelData.hero || gameCard.modelData.poster || "")
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: false
                                    sourceSize.width: 640
                                    visible: status === Image.Ready
                                    scale: gameCard.hot ? 1.05 : 1
                                    Behavior on scale { NumberAnimation { duration: Theme.motionNormal; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    color: "#59050814"
                                    opacity: gameCard.hot ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    color: "transparent"
                                    radius: parent.radius
                                    border.width: 1
                                    border.color: gameCard.hot ? Theme.lit(0.8) : Theme.edge
                                }
                            }
                            HaloLine {
                                y: gamePic.height - 1
                                width: gameCard.hot ? gamePic.width : 0
                                Behavior on width { NumberAnimation { duration: Theme.motionNormal; easing.type: Easing.OutCubic } }
                            }

                            MouseArea {
                                id: gameMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.play(gameCard.modelData)
                            }

                            Column {
                                anchors.top: gamePic.bottom
                                anchors.topMargin: 9
                                width: parent.width
                                spacing: 1
                                Text {
                                    width: parent.width
                                    textFormat: Text.PlainText
                                    text: gameCard.modelData.name || ""
                                    color: Theme.text
                                    font.family: Theme.font
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    width: parent.width
                                    text: [gameCard.modelData.when || "", gameCard.windowsOnly ? "Needs Windows" : ""].filter(x => x !== "").join(" · ")
                                    color: gameCard.windowsOnly ? Theme.warn : Theme.dim
                                    font.family: Theme.font
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }

                            // Play
                            Rectangle {
                                id: playBtn
                                visible: gameCard.hot
                                anchors.centerIn: gamePic
                                width: playRow.implicitWidth + 24
                                height: 32
                                radius: win.tileRadius
                                color: playMouse.containsMouse ? Qt.lighter(Theme.accent, 1.15) : Theme.accent
                                Row {
                                    id: playRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Icon { anchors.verticalCenter: parent.verticalCenter; facet: "play"; size: 14; tint: "#ffffff" }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Play"
                                        color: "#ffffff"
                                        font.family: Theme.font
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }
                                }
                                MouseArea {
                                    id: playMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.play(gameCard.modelData)
                                }
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------ you, and power
            RowLayout {
                visible: !win.typing && !win.wide
                Layout.row: 3
                Layout.column: 0
                Layout.columnSpan: 2
                Layout.fillWidth: true
                Layout.preferredHeight: 42
                Row {
                    spacing: 10
                    Rectangle {
                        visible: win.userName !== ""
                        width: 30
                        height: 30
                        radius: win.tileRadius
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Theme.accent }
                            GradientStop { position: 1.0; color: Theme.accent2 }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: win.userName.charAt(0)
                            color: "#ffffff"
                            font.family: Theme.font
                            font.pixelSize: 14
                            font.weight: Font.Bold
                        }
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        Text {
                            visible: win.userName !== ""
                            text: win.userName
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        Text {
                            visible: Ui.version !== ""
                            text: "Alloy OS " + Ui.version
                            color: Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 11
                            font.letterSpacing: 0.4
                        }
                    }
                }
                Item { Layout.fillWidth: true }
                Text {
                    Layout.rightMargin: 12
                    text: Qt.formatDateTime(todayClock.date, "dddd, MMMM d")
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 13
                }
                // 4.0: labelled power buttons, easy to hit.
                // Restart and Shut down go through the power menu's 5-second countdown.
                Row {
                    spacing: 8
                    PowerPill { label: "Lock"; onClicked: { Ui.launcherOpen = false; Ui.run(["facet-power", "lock"]); } facet: "lock" }
                    PowerPill { label: "Sleep"; onClicked: { Ui.launcherOpen = false; Ui.run(["facet-power", "sleep"]); } facet: "sleep" }
                    PowerPill { label: "Restart"; onClicked: Ui.powerAction("restart"); facet: "restart" }
                    PowerPill { label: "Shut down"; danger: true; onClicked: Ui.powerAction("shutdown"); facet: "power" }
                }
            }
            // Alloy: the drawer's right end
            RowLayout {
                visible: win.wide
                Layout.row: 0
                Layout.column: 3
                Layout.rowSpan: 2
                Layout.fillHeight: true
                Layout.preferredWidth: 270
                Layout.maximumWidth: 270
                spacing: 34
                Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: Theme.edge }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 2
                    Text {
                        text: win.userName !== "" ? win.userName : "Alloy"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                    }
                    Text {
                        Layout.bottomMargin: 14
                        text: Qt.formatDateTime(todayClock.date, "dddd, MMMM d")
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 13
                    }
                    Repeater {
                        model: [["Lock", "lock"], ["Sleep", "sleep"], ["Sign out", "logout"], ["Restart", "restart"], ["Restart into Windows", "windows"], ["Shut down", "shutdown"]]
                        delegate: Rectangle {
                            id: pw
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.leftMargin: -12
                            implicitHeight: 44
                            radius: win.tileRadius
                            color: pwMouse.pressed ? Theme.pressed : pwMouse.containsMouse ? Theme.hover : "transparent"
                            Icon {
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                facet: ({ shutdown: "power", logout: "logout" })[pw.modelData[1]] || pw.modelData[1]
                                size: 19
                            }
                            Text {
                                x: 46
                                anchors.verticalCenter: parent.verticalCenter
                                text: pw.modelData[0]
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 15
                            }
                            MouseArea {
                                id: pwMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.power(pw.modelData[1])
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                    Text {
                        visible: Ui.version !== ""
                        text: "Alloy OS " + Ui.version
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 12
                    }
                }
            }
        }
    }
}
