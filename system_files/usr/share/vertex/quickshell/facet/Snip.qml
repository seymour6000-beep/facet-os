import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// 4.0: the Vertex screenshot tool. Print Screen or Super+Shift+S runs
// facet-snip, which freezes the screen you're on (grim) and opens this:
//   1. the snip bar at the top: Region (drag a box), Window (click one) or
//      Full screen. Esc closes.
//   2. a small editor: crop, pen, highlighter, arrow and box in your accent or
//      red, yellow or white; undo; Copy (Ctrl+C) or Save (Ctrl+S) to
//      Pictures > Screenshots. Nothing is saved until you choose to.
// Alt+Print still saves the window you're in straight away (Niri).
PanelWindow {
    id: win

    property bool open: false
    property string frozen: ""          // the picture of the screen, in the private snip folder
    property string phase: "pick"       // "pick" or "edit"
    property string mode: "region"      // region / window / full
    property string shotsDir: (Quickshell.env("HOME") || "") + "/Pictures/Screenshots"
    // selection in screen (logical) pixels
    property rect sel: Qt.rect(0, 0, 0, 0)
    property bool dragging: false
    property point dragFrom: Qt.point(0, 0)
    // frozen picture pixels per logical pixel (1 at scale 100%)
    readonly property real ratio: shot.sourceSize.width > 0 && width > 0 ? shot.sourceSize.width / width : 1

    visible: open
    screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "vertex-snip"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function start(file, output) {
        for (var i = 0; i < Quickshell.screens.length; i++)
            if (Quickshell.screens[i].name === output) win.screen = Quickshell.screens[i];
        frozen = file;
        phase = "pick";
        mode = "region";
        sel = Qt.rect(0, 0, 0, 0);
        hoverWin = Qt.rect(0, 0, 0, 0);
        dragging = false;
        editor.reset();
        dirProc.running = true;
        open = true;
        keys.forceActiveFocus();
    }
    function close() { open = false; frozen = ""; }
    function edit(r) {
        if (r.width < 4 || r.height < 4) return;
        sel = r;
        editor.reset();
        phase = "edit";
        keys.forceActiveFocus();
    }
    function pickFull() { edit(Qt.rect(0, 0, win.width, win.height)); }
    // windows on this desktop that Niri gave a place for (top-most last)
    readonly property var winRects: {
        var out = [];
        var l = Windows.list;
        for (var i = 0; i < l.length; i++)
            if (l[i].g && !l[i].min && l[i].here !== false) out.push({ r: Qt.rect(l[i].g[0], l[i].g[1], l[i].g[2], l[i].g[3]), active: l[i].active });
        // the window in front wins where they overlap
        out.sort(function (a, b) { return (a.active ? 1 : 0) - (b.active ? 1 : 0); });
        return out;
    }
    property rect hoverWin: Qt.rect(0, 0, 0, 0)
    function windowAt(x, y) {
        for (var i = winRects.length - 1; i >= 0; i--) {
            var r = winRects[i].r;
            if (x >= r.x && y >= r.y && x < r.x + r.width && y < r.y + r.height) return r;
        }
        return Qt.rect(0, 0, 0, 0);
    }

    Process {
        id: dirProc
        command: ["facet-snip", "dir"]
        stdout: StdioCollector { onStreamFinished: { var d = text.trim(); if (d !== "") win.shotsDir = d; } }
    }

    IpcHandler {
        target: "snip"
        function open(file: string, output: string): void { win.start(file, output); }
        function close(): void { win.close(); }
        function isOpen(): bool { return win.open; }
    }

    // ── the frozen screen ──
    Image {
        id: shot
        anchors.fill: parent
        source: win.frozen !== "" ? "file://" + win.frozen : ""
        cache: false
        smooth: true
        fillMode: Image.Stretch
    }

    // ── pick: dim everything except the selection ──
    Item {
        anchors.fill: parent
        visible: win.phase === "pick"
        readonly property rect r: win.mode === "window" ? win.hoverWin : win.sel
        readonly property color dim: Qt.rgba(0.02, 0.03, 0.08, 0.55)
        Rectangle { x: 0; y: 0; width: parent.width; height: parent.r.y; color: parent.dim }
        Rectangle { x: 0; y: parent.r.y + parent.r.height; width: parent.width; height: parent.height - y; color: parent.dim }
        Rectangle { x: 0; y: parent.r.y; width: parent.r.x; height: parent.r.height; color: parent.dim }
        Rectangle { x: parent.r.x + parent.r.width; y: parent.r.y; width: parent.width - x; height: parent.r.height; color: parent.dim }
        // the lit Vertex edge around the selection
        Rectangle {
            visible: parent.r.width > 0
            x: parent.r.x - 1; y: parent.r.y - 1
            width: parent.r.width + 2; height: parent.r.height + 2
            color: "transparent"
            border.width: 2
            border.color: Theme.accentLight
        }
        // size readout
        Rectangle {
            visible: parent.r.width > 0 && win.mode === "region"
            x: Math.min(parent.width - width - 8, parent.r.x)
            y: parent.r.y + parent.r.height + 8 > parent.height - 40 ? parent.r.y - 34 : parent.r.y + parent.r.height + 8
            width: sizeText.implicitWidth + 16
            height: 26
            radius: Theme.cornerR(8, 2)
            color: Theme.panelStrong
            border.width: 1
            border.color: Theme.edge
            Text {
                id: sizeText
                anchors.centerIn: parent
                text: Math.round(parent.parent.r.width * win.ratio) + " × " + Math.round(parent.parent.r.height * win.ratio)
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 12
                font.features: { "tnum": 1 }
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: win.mode === "region" ? Qt.CrossCursor : Qt.PointingHandCursor
            onPressed: mouse => {
                if (win.mode !== "region") return;
                win.dragging = true;
                win.dragFrom = Qt.point(mouse.x, mouse.y);
                win.sel = Qt.rect(mouse.x, mouse.y, 0, 0);
            }
            onPositionChanged: mouse => {
                if (win.mode === "window") { win.hoverWin = win.windowAt(mouse.x, mouse.y); return; }
                if (!win.dragging) return;
                // (never past the edge of the screen)
                var mx = Math.max(0, Math.min(win.width, mouse.x)), my = Math.max(0, Math.min(win.height, mouse.y));
                win.sel = Qt.rect(Math.min(win.dragFrom.x, mx), Math.min(win.dragFrom.y, my), Math.abs(mx - win.dragFrom.x), Math.abs(my - win.dragFrom.y));
            }
            onReleased: mouse => {
                if (win.mode === "region" && win.dragging) { win.dragging = false; win.edit(win.sel); }
            }
            onClicked: mouse => {
                if (win.mode === "window") {
                    var r = win.windowAt(mouse.x, mouse.y);
                    win.edit(r.width > 0 ? r : Qt.rect(0, 0, win.width, win.height));
                }
            }
        }

        // the snip bar
        VCard {
            id: snipBar
            anchors.horizontalCenter: parent.horizontalCenter
            y: 28
            width: snipRow.implicitWidth + 16
            height: 52
            strong: true
            facets: true
            cut: Theme.cutFor(Theme.cornerStyle, false) > 0 ? 12 : 0
            radius: 14
            Row {
                id: snipRow
                anchors.centerIn: parent
                spacing: 4
                Repeater {
                    model: [
                        { id: "region", label: "Region", icon: "region" },
                        { id: "window", label: "Window", icon: "window-shot" },
                        { id: "full", label: "Full screen", icon: "fullscreen" }
                    ]
                    delegate: Rectangle {
                        id: modeBtn
                        required property var modelData
                        readonly property bool on: win.mode === modelData.id
                        width: modeRow.implicitWidth + 24
                        height: 38
                        radius: Theme.cornerR(10, 2)
                        color: on ? Theme.acc(0.22) : (mm.containsMouse ? Theme.hover : "transparent")
                        border.width: on ? 1 : 0
                        border.color: Theme.lit(0.5)
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                        Row {
                            id: modeRow
                            anchors.centerIn: parent
                            spacing: 8
                            Icon { anchors.verticalCenter: parent.verticalCenter; facet: modeBtn.modelData.icon; size: 17; tint: Theme.text }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modeBtn.modelData.label
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 13
                                font.weight: modeBtn.on ? Font.DemiBold : Font.Normal
                            }
                        }
                        MouseArea {
                            id: mm
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                win.mode = modeBtn.modelData.id;
                                win.sel = Qt.rect(0, 0, 0, 0);
                                if (win.mode === "full") win.pickFull();
                            }
                        }
                    }
                }
                Rectangle { width: 1; height: 26; anchors.verticalCenter: parent.verticalCenter; color: Theme.edge }
                IconButton {
                    implicitWidth: 38
                    implicitHeight: 38
                    facet: "close"
                    iconSize: 15
                    tint: Theme.text
                    onClicked: win.close()
                }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: snipBar.bottom
            anchors.topMargin: 10
            text: win.mode === "region" ? "Drag a box around what you want · Esc to close"
                : win.mode === "window" ? "Click a window · Esc to close" : ""
            color: Theme.text
            style: Text.Outline
            styleColor: Qt.rgba(0, 0, 0, 0.5)
            font.family: Theme.font
            font.pixelSize: 13
        }
    }

    // ── edit ──
    Rectangle {
        anchors.fill: parent
        visible: win.phase === "edit"
        color: Qt.rgba(0.02, 0.03, 0.08, 0.72)
        MouseArea { anchors.fill: parent }    // clicks around the editor do nothing
    }
    SnipEditor {
        id: editor
        visible: win.phase === "edit"
        anchors.centerIn: parent
        source: win.frozen !== "" ? "file://" + win.frozen : ""
        // the selection in the frozen picture's pixels
        area: Qt.rect(Math.round(win.sel.x * win.ratio), Math.round(win.sel.y * win.ratio),
                      Math.round(win.sel.width * win.ratio), Math.round(win.sel.height * win.ratio))
        maxW: win.width * 0.82
        maxH: win.height * 0.74
        shotsDir: win.shotsDir
        runDir: win.frozen !== "" ? win.frozen.substring(0, win.frozen.lastIndexOf("/")) : ""
        onDone: win.close()
        onBack: { win.phase = "pick"; if (win.mode === "full") win.mode = "region"; win.sel = Qt.rect(0, 0, 0, 0); win.hoverWin = Qt.rect(0, 0, 0, 0); }
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                if (win.phase === "edit" && editor.cropping) editor.tool = "pen";
                else win.close();
                event.accepted = true;
            } else if (win.phase === "edit" && (event.modifiers & Qt.ControlModifier)) {
                if (event.key === Qt.Key_Z) { editor.undo(); event.accepted = true; }
                else if (event.key === Qt.Key_C) { editor.copy(); event.accepted = true; }
                else if (event.key === Qt.Key_S) { editor.save(); event.accepted = true; }
            } else if (win.phase === "pick" && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                win.pickFull();
                event.accepted = true;
            }
        }
    }
}
