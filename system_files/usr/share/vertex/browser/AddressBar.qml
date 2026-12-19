import QtQuick
import QtQuick.Shapes
import "store.js" as Store

// The address bar: shows where you are, and takes an address or a search.
// While typing, matching bookmarks, history and search suggestions drop down.
Item {
    id: bar
    property var win
    property var tab: win.tab
    property alias input: field
    property var rows: []
    property int sel: 0
    property string typed: ""
    property var logins: []
    property bool bookmarked: false
    readonly property bool editing: field.activeFocus
    readonly property bool internal: tab && /^vertex:/.test(tab.url)
    readonly property string engineName: Store.engine().name

    height: 38

    function refresh() {
        if (!tab) return;
        if (!editing) field.text = displayText();
        bookmarked = !!Store.bookmarkFor(tab.url);
        logins = tab.page === "" ? Store.loginsFor(tab.url) : [];
    }
    function displayText() {
        if (!tab || tab.page === "newtab" && tab.lazyUrl === "") return "";
        return tab.url;
    }
    function focusAndSelect() {
        field.forceActiveFocus();
        field.selectAll();
    }
    function go(text, newTab) {
        var u = Store.resolve(text);
        if (!u) return;
        rows = [];
        win.contentFocus();
        if (newTab) win.newTab(u, { focus: true, typed: true });
        else tab.load(u, true);
        field.text = u;
    }
    function update(text) {
        typed = text;
        sel = 0;
        if (text.trim() === "") { rows = []; return; }
        var list = [];
        var asUrl = Store.looksLikeUrl(text.trim());
        list.push(asUrl ? { kind: "go", text: text.trim(), url: Store.resolve(text) }
                        : { kind: "search", text: text.trim(), url: Store.resolve(text) });
        if (!asUrl && /^[^\s]+$/.test(text.trim()) === false) { }
        list = list.concat(Store.suggest(text.trim(), 5));
        rows = list;
        if (!win.isPrivate && /google\./.test(Store.engine().url) && !asUrl) fetchSuggestions(text.trim());
    }
    function fetchSuggestions(t) {
        var xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200 || bar.typed.trim() !== t) return;
            try {
                var j = JSON.parse(xhr.responseText);
                var add = [];
                for (var i = 0; i < j[1].length && add.length < 4; i++)
                    if (j[1][i] !== t) add.push({ kind: "search", text: j[1][i], url: Store.resolve(j[1][i]) });
                bar.rows = bar.rows.concat(add);
            } catch (e) { }
        };
        xhr.open("GET", "https://suggestqueries.google.com/complete/search?client=firefox&q=" + encodeURIComponent(t));
        xhr.send();
    }

    Connections {
        target: bar.tab
        ignoreUnknownSignals: true
        function onUrlChanged() { bar.refresh(); }
        function onPageChanged() { bar.refresh(); }
    }
    onTabChanged: refresh()
    Component.onCompleted: refresh()

    CutRect {
        anchors.fill: parent
        cut: 10
        fill: field.activeFocus ? Qt.rgba(0.02, 0.03, 0.08, 0.9) : (hov.containsMouse ? Qt.rgba(1, 1, 1, 0.085) : Theme.field)
        stroke: field.activeFocus ? Qt.rgba(0.45, 0.55, 1, 0.65) : Theme.edge
        lit: field.activeFocus
        litAlpha: 0.9
    }
    MouseArea { id: hov; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }

    // what kind of page this is: secure, not secure, a Vertex page or a private window
    IconBtn {
        id: siteBtn
        x: 4
        anchors.verticalCenter: parent.verticalCenter
        width: siteLabel.visible ? siteLabel.implicitWidth + 40 : 32
        height: 30
        icon: bar.editing ? "search" : bar.internal || !bar.tab || bar.tab.page === "newtab" ? "" : bar.tab.secure ? "lock" : "shield-warn"
        iconSize: 15
        tip: !bar.tab ? "" : bar.internal ? "A Vertex Browser page" : bar.tab.secure ? "Connection is secure" : "Not secure: things you type here could be seen by others"
        onClicked: bar.win.siteMenu(siteBtn)
        Image {
            visible: !bar.editing && (bar.internal || (bar.tab && bar.tab.page === "newtab"))
            source: Qt.resolvedUrl("logo.svg")
            width: 16; height: 16
            sourceSize: Qt.size(32, 32)
            anchors.centerIn: parent
        }
        Text {
            id: siteLabel
            visible: !bar.editing && !!bar.tab && !bar.tab.secure && !bar.internal && bar.tab.page === "" && /^http:/.test(bar.tab.url)
            text: "Not secure"
            color: Theme.warn
            font.family: Theme.font
            font.pixelSize: 12
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    TextInput {
        id: field
        anchors.left: siteBtn.right
        anchors.leftMargin: 6
        anchors.right: tools.left
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.text
        selectionColor: Qt.rgba(0.36, 0.55, 1, 0.55)
        selectedTextColor: "white"
        font.family: Theme.font
        font.pixelSize: 14
        clip: true
        selectByMouse: true
        persistentSelection: false
        visible: true
        opacity: bar.editing || text !== "" ? 1 : 0
        onTextEdited: bar.update(text)
        onActiveFocusChanged: {
            if (activeFocus) {
                text = bar.displayText();
                Qt.callLater(selectAll);
            } else {
                bar.rows = [];
                text = bar.displayText();
            }
        }
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape) {
                if (bar.rows.length) bar.rows = []; else { text = bar.displayText(); bar.win.contentFocus(); }
                e.accepted = true;
            } else if (e.key === Qt.Key_Down && bar.rows.length) {
                bar.sel = (bar.sel + 1) % bar.rows.length; e.accepted = true;
            } else if (e.key === Qt.Key_Up && bar.rows.length) {
                bar.sel = (bar.sel - 1 + bar.rows.length) % bar.rows.length; e.accepted = true;
            } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                var alt = e.modifiers & Qt.AltModifier;
                if (bar.rows.length && bar.sel > 0) bar.go(bar.rows[bar.sel].url, alt);
                else if (e.modifiers & Qt.ControlModifier && /^[\w-]+$/.test(text.trim())) bar.go("www." + text.trim() + ".com", alt);
                else bar.go(text, alt);
                e.accepted = true;
            }
        }
        // the address shows its site name brighter than the rest
        Text {
            anchors.fill: parent
            visible: !bar.editing && parent.text !== ""
            textFormat: Text.StyledText
            elide: Text.ElideRight
            font: parent.font
            color: Theme.dim
            text: {
                var u = parent.text;
                var m = /^(https?:\/\/)([^\/?#]+)(.*)$/.exec(u);
                if (!m) return u.replace(/&/g, "&amp;").replace(/</g, "&lt;");
                var esc = function (s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;"); };
                return (m[1] === "https://" ? "" : esc(m[1])) + "<font color='" + Theme.text + "'>" + esc(m[2]) + "</font>" + esc(m[3]);
            }
        }
        Component.onCompleted: { }
    }
    // the parent TextInput's own text is hidden under the styled copy while not editing
    Binding { target: field; property: "color"; value: bar.editing ? Theme.text : "transparent" }

    Text {
        anchors.left: field.left
        anchors.verticalCenter: parent.verticalCenter
        visible: field.text === ""
        text: "Search " + bar.engineName + " or type an address"
        color: Theme.faint
        font.family: Theme.font
        font.pixelSize: 14
    }

    Row {
        id: tools
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0
        IconBtn {
            visible: !!bar.tab && bar.tab.zoom !== 1 && !bar.editing
            width: zt.implicitWidth + 16; height: 30
            tip: "Zoom (Ctrl+0 to reset)"
            onClicked: bar.tab.setZoom(1)
            Text { id: zt; anchors.centerIn: parent; text: Math.round((bar.tab ? bar.tab.zoom : 1) * 100) + "%"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 11 }
        }
        IconBtn {
            id: keyBtn
            visible: bar.logins.length > 0 && !bar.editing
            width: 32; height: 30
            icon: "key"
            iconSize: 16
            tip: "Saved passwords for this site"
            onClicked: bar.win.offerSignIn(bar.tab, true)
        }
        IconBtn {
            id: starBtn
            visible: !bar.editing && !!bar.tab && bar.tab.page === ""
            width: 32; height: 30
            icon: bar.bookmarked ? "star-filled" : "star"
            iconSize: 16
            tip: bar.bookmarked ? "Edit bookmark (Ctrl+D)" : "Bookmark this page (Ctrl+D)"
            onClicked: bar.win.bookmarkCurrent(starBtn)
        }
    }

    // ---- suggestions
    Item {
        id: drop
        visible: bar.editing && bar.rows.length > 0
        x: -6
        y: bar.height + 6
        width: bar.width + 12
        height: list.height + 16
        z: 50
        Prism { anchors.fill: parent; strong: true; cut: 16 }
        Column {
            id: list
            y: 8
            width: parent.width
            Repeater {
                model: bar.rows
                delegate: Item {
                    id: r
                    required property var modelData
                    required property int index
                    width: list.width
                    height: 38
                    CutRect {
                        visible: bar.sel === r.index || rma.containsMouse
                        anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                        cut: 8
                        fill: bar.sel === r.index ? Qt.rgba(0.36, 0.55, 1, 0.16) : Theme.hover
                    }
                    Rectangle {
                        visible: bar.sel === r.index
                        x: 6; width: 3; height: parent.height - 12
                        anchors.verticalCenter: parent.verticalCenter
                        gradient: Gradient { GradientStop { position: 0; color: Theme.accent } GradientStop { position: 1; color: Theme.accent2 } }
                    }
                    Item {
                        x: 22; width: 18; height: 18
                        anchors.verticalCenter: parent.verticalCenter
                        VIcon {
                            anchors.centerIn: parent
                            visible: r.modelData.kind === "search" || r.modelData.kind === "go" || r.modelData.kind === "bookmark"
                            name: r.modelData.kind === "search" ? "search" : r.modelData.kind === "bookmark" ? "star" : "internet"
                            size: 16
                            opacity: 0.75
                        }
                        Favicon {
                            anchors.centerIn: parent
                            visible: r.modelData.kind === "history"
                            url: r.modelData.url
                            title: r.modelData.title || ""
                            size: 16
                        }
                    }
                    Text {
                        x: 54
                        width: parent.width - x - 20
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.StyledText
                        elide: Text.ElideRight
                        font.family: Theme.font
                        font.pixelSize: 14
                        color: Theme.text
                        text: {
                            var esc = function (s) { return String(s || "").replace(/&/g, "&amp;").replace(/</g, "&lt;"); };
                            var d = r.modelData;
                            if (d.kind === "search") return esc(d.text) + "<font color='" + Theme.faint + "'>  —  " + esc(bar.engineName) + " search</font>";
                            if (d.kind === "go") return esc(d.text);
                            return esc(d.title || Store.prettyUrl(d.url)) + "<font color='" + Theme.accent + "'>  —  " + esc(Store.prettyUrl(d.url)) + "</font>";
                        }
                    }
                    MouseArea {
                        id: rma
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.go(r.modelData.url, false)
                    }
                }
            }
        }
    }
}
