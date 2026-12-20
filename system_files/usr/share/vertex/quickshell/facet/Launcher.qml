import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "lib/logic.js" as Logic

// Start menu (Vertex 2, 2.0.0): a big search box, your pinned apps, recent
// files and "Jump back in" with your last Steam games. Type to search installed
// apps; Enter opens the selected one, or searches the web in Chrome when nothing
// matches. "All apps" shows everything. Esc closes.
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
    readonly property var results: Apps.search(query)
    readonly property var pins: Apps.pins
    readonly property var shown: home ? pins : results
    // Roughly 100 px per app tile, 3 to 8 columns depending on the space.
    readonly property int columns: Math.max(3, Math.min(8, Math.floor(grid.width / 100)))

    // From the helpers (facet-steam-recent, facet-recent-files); empty hides the section.
    property var games: []
    property var files: []
    readonly property bool showGames: games.length > 0 && card.width >= 860

    readonly property int tileRadius: Theme.roundCorners ? 12 : 4
    readonly property string userName: {
        var n = Quickshell.env("USER") || "";
        return n === "" ? "" : n.charAt(0).toUpperCase() + n.slice(1);
    }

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
            showAll = false;
            selected = 0;
            input.forceActiveFocus();
            refresh();
        }
    }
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
                                       && /^[0-9]+$/.test(String(g.appid))).slice(0, 4);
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
        command: ["facet-steam-recent", "--limit", "4"]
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

    Glass {
        id: card
        strong: true
        revealed: win.visible
        // Vertex 2: rises from the bottom-left, above the taskbar's Vertex button.
        revealOrigin: Item.BottomLeft
        width: Math.max(320, Math.min(parent.width - 48, win.games.length > 0 ? 1120 : 800))
        height: Math.max(300, Math.min(parent.height - anchors.bottomMargin - 24, 700))
        anchors.left: parent.left
        anchors.leftMargin: 24
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.barHeight + Theme.gap * 2

        // Swallow clicks so they don't reach the backdrop.
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 24
                Layout.bottomMargin: 12
                spacing: 24

                // ---------------------------------------------------- left: search, apps, files
                ColumnLayout {
                    id: leftCol
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12

                    // Search field
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 52
                        radius: win.tileRadius
                        color: Theme.field
                        border.width: 1
                        border.color: input.activeFocus ? Qt.rgba(0.36, 0.55, 1, 0.6) : Theme.edge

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
                                text: "Type to search apps and games, or the web"
                                color: Theme.faint
                                font: input.font
                            }
                        }
                    }

                    // Section header: "Pinned · All apps ›" / "All apps · ‹ Back" / "N results"
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        Text {
                            Layout.fillWidth: true
                            text: win.query !== "" ? (win.results.length + (win.results.length === 1 ? " RESULT" : " RESULTS"))
                                  : (win.showAll ? "ALL APPS" : "PINNED")
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.2
                        }
                        Text {
                            visible: win.query === ""
                            text: win.showAll ? "‹ Back" : "All apps ›"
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
                        // At home the pins take what they need (up to 3 rows) and recent files go below.
                        Layout.fillHeight: !win.home
                        Layout.preferredHeight: win.home
                            ? Math.max(1, Math.min(3, Math.ceil(win.shown.length / win.columns))) * cellHeight
                            : -1
                        clip: true
                        model: win.shown
                        cellWidth: Math.floor(width / win.columns)
                        cellHeight: Math.max(88, Math.min(104, cellWidth * 0.85))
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
                                color: cell.index === win.selected ? Qt.rgba(0.36, 0.55, 1, 0.22)
                                     : (cellMouse.containsMouse ? Theme.hover : "transparent")
                                border.width: cell.index === win.selected ? 1 : 0
                                border.color: Qt.rgba(0.36, 0.55, 1, 0.45)

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 8
                                    width: parent.width - 12
                                    // icon on a small tile, like the mock-up
                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 52
                                        height: 52
                                        radius: win.tileRadius
                                        color: Theme.field
                                        border.width: 1
                                        border.color: Theme.edge
                                        Icon {
                                            anchors.centerIn: parent
                                            name: cell.modelData.icon || ""
                                            names: cell.modelData.icons || ["application-x-executable"]
                                            size: 36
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
                                        text: cell.modelData.name || ""
                                        color: Theme.text
                                        font.family: Theme.font
                                        font.pixelSize: 12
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
                                    visible: !cell.isPin && (cell.pinnedApp || cellMouse.containsMouse)
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 4
                                    height: 18
                                    width: pinHint.implicitWidth + 12
                                    radius: 9
                                    color: cell.pinnedApp ? Qt.rgba(0.36, 0.55, 1, 0.30) : Qt.rgba(1, 1, 1, 0.06)
                                    Text {
                                        id: pinHint
                                        anchors.centerIn: parent
                                        text: cell.pinnedApp ? "Pinned" : "Right-click to pin"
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

                    // Recent files (home only; hidden when there are none)
                    Text {
                        visible: win.home ? win.files.length > 0 : win.found.length > 0
                        Layout.topMargin: 10
                        text: win.home ? "RECENT FILES" : "FILES"
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.2
                    }
                    Repeater {
                        model: win.home ? win.files : win.found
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
                                tint: Theme.dim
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
                    Item {
                        visible: win.home
                        Layout.fillHeight: true
                        Layout.fillWidth: true
                    }

                    // Web search row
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
                }

                // divider
                Rectangle {
                    visible: win.showGames
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    color: Theme.edge
                }

                // ---------------------------------------------------- right: Jump back in
                ColumnLayout {
                    id: rightCol
                    visible: win.showGames
                    Layout.preferredWidth: 320
                    Layout.maximumWidth: 320
                    Layout.fillHeight: true
                    spacing: 10

                    Text {
                        Layout.topMargin: 4
                        text: "JUMP BACK IN"
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.2
                    }

                    Repeater {
                        model: win.showGames ? win.games : []
                        delegate: Rectangle {
                            id: gameCard
                            required property var modelData
                            required property int index
                            readonly property real hue: win.hueOf(gameCard.modelData.appid)
                            readonly property bool windowsOnly: Apps.windowsOnly[String(gameCard.modelData.appid)] === true
                            Layout.fillWidth: true
                            Layout.preferredHeight: gameCard.index === 0 ? 180 : 96
                            radius: win.tileRadius
                            clip: true
                            border.width: gameMouse.containsMouse ? 1 : 0
                            border.color: Theme.edgeLit
                            // fallback colour when Steam has no picture cached
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: Qt.hsla(gameCard.hue, 0.45, 0.20, 1) }
                                GradientStop { position: 1.0; color: Qt.hsla(gameCard.hue, 0.60, 0.42, 1) }
                            }

                            Image {
                                anchors.fill: parent
                                source: win.fileUrl(gameCard.modelData.art || "")
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: false
                                sourceSize.width: 640
                                visible: status === Image.Ready
                            }
                            // shade so the name stays readable over the picture
                            Rectangle {
                                anchors.fill: parent
                                gradient: Gradient {
                                    GradientStop { position: 0.25; color: "transparent" }
                                    GradientStop { position: 1.0; color: Qt.rgba(0.02, 0.03, 0.08, 0.88) }
                                }
                            }

                            MouseArea {
                                id: gameMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.play(gameCard.modelData)
                            }

                            Column {
                                anchors.left: parent.left
                                anchors.leftMargin: 14
                                anchors.right: playBtn.left
                                anchors.rightMargin: 10
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 12
                                spacing: 2
                                Text {
                                    width: parent.width
                                    text: gameCard.modelData.name || ""
                                    color: "#ffffff"
                                    font.family: Theme.font
                                    font.pixelSize: gameCard.index === 0 ? 19 : 14
                                    font.weight: Font.Bold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    width: parent.width
                                    text: ["Steam", gameCard.modelData.when || "", gameCard.windowsOnly ? "Needs Windows" : ""].filter(x => x !== "").join(" · ")
                                    color: gameCard.windowsOnly ? Theme.warn : Qt.rgba(1, 1, 1, 0.7)
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }

                            // Play
                            Rectangle {
                                id: playBtn
                                visible: gameCard.index === 0 || gameMouse.containsMouse || playMouse.containsMouse
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 12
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
                    Item { Layout.fillHeight: true }
                }
            }

            // ---------------------------------------------------- footer: you, version, power
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 24
                Layout.rightMargin: 24
                Layout.preferredHeight: 1
                color: Theme.edge
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 64
                Layout.leftMargin: 24
                Layout.rightMargin: 30
                spacing: 10

                Rectangle {
                    visible: win.userName !== ""
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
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
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        visible: win.userName !== ""
                        text: win.userName
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                    // Vertex OS version, small and quiet (1.1.1)
                    Text {
                        visible: Ui.version !== ""
                        text: "Vertex OS " + Ui.version
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 11
                        font.letterSpacing: 0.4
                    }
                }
                IconButton {
                    facet: "lock"
                    icons: ["system-lock-screen-symbolic"]
                    iconSize: 18
                    tint: Theme.dim
                    onClicked: { Ui.launcherOpen = false; Ui.run(["facet-power", "lock"]); }
                }
                IconButton {
                    facet: "sleep"
                    icons: ["system-suspend-symbolic"]
                    iconSize: 18
                    tint: Theme.dim
                    onClicked: { Ui.launcherOpen = false; Ui.run(["facet-power", "sleep"]); }
                }
                // Restart and Shut down go through the power menu's 5-second countdown.
                IconButton {
                    facet: "restart"
                    icons: ["system-reboot-symbolic"]
                    iconSize: 18
                    tint: Theme.dim
                    onClicked: Ui.powerAction("restart")
                }
                IconButton {
                    facet: "power"
                    icons: ["system-shutdown-symbolic"]
                    iconSize: 18
                    tint: Theme.dim
                    onClicked: Ui.powerAction("shutdown")
                }
            }
        }
    }
}
