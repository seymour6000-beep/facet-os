import QtQuick
import QtQuick.Layouts
import Quickshell

// 4.0: the screenshot tool's small editor (Snip.qml). The picture is kept at
// its full size ("paper") and shown scaled to fit; drawings are kept as strokes
// in the picture's own pixels, so Copy and Save are as sharp as the screen.
//   Crop: drag a box, it's cut to that.  Pen / Highlighter / Arrow / Box: draw.
//   Undo (Ctrl+Z) steps back through drawings and crops.
VCard {
    id: ed

    property string source: ""
    property rect area: Qt.rect(0, 0, 0, 0)   // the snip, in the picture's pixels
    property real maxW: 1600
    property real maxH: 900
    property string shotsDir: ""
    property string runDir: ""
    signal done()
    signal back()

    // crop inside the snip (in its pixels), strokes, history
    property rect crop: Qt.rect(0, 0, area.width, area.height)
    property var strokes: []
    property var history: []          // what undo takes back: "stroke" or { crop: rect }
    property string tool: "pen"
    property color ink: Theme.accent
    readonly property bool cropping: tool === "crop"
    property var live: null           // the stroke being drawn
    property bool busy: false
    property string problem: ""

    readonly property real k: crop.width > 0 && crop.height > 0 ? Math.min(1, maxW / crop.width, maxH / crop.height) : 1

    function reset() {
        crop = Qt.rect(0, 0, area.width, area.height);
        strokes = [];
        history = [];
        live = null;
        tool = "pen";
        busy = false;
        problem = "";
        canvas.requestPaint();
    }
    function undo() {
        if (history.length === 0) return;
        var h = history.slice();
        var last = h.pop();
        if (last === "stroke") { var s = strokes.slice(); s.pop(); strokes = s; }
        else if (last && last.crop) crop = last.crop;
        history = h;
        canvas.requestPaint();
    }
    function stamp() {
        var d = new Date();
        function p(n) { return ("0" + n).slice(-2); }
        return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate()) + " " + p(d.getHours()) + "-" + p(d.getMinutes()) + "-" + p(d.getSeconds());
    }
    function grab(cb) {
        if (busy) return;
        busy = true;
        paper.grabToImage(function (result) { cb(result); ed.busy = false; }, Qt.size(ed.crop.width, ed.crop.height));
    }
    function save() {
        var path = ed.shotsDir + "/Screenshot " + ed.stamp() + ".png";
        ed.grab(function (r) {
            if (r.saveToFile(path)) {
                Quickshell.execDetached(["facet-snip", "saved", path]);
                ed.done();
            } else ed.problem = "Couldn't save it. Is the drive full?";
        });
    }
    function copy() {
        if (runDir === "") return;
        var path = runDir + "/copy.png";
        ed.grab(function (r) {
            if (r.saveToFile(path)) {
                Quickshell.execDetached(["facet-snip", "copy", path]);
                ed.done();
            } else ed.problem = "Couldn't copy it. Try Save.";
        });
    }

    width: Math.max(toolbar.implicitWidth + 32, view.width + 32)
    height: toolbar.height + view.height + 56
    strong: true
    facets: true
    cut: Theme.cutFor(Theme.cornerStyle, false) > 0 ? 16 : 0
    radius: 18

    // a toolbar button
    component ToolBtn: Rectangle {
        id: tbtn
        property string toolId: ""
        property string icon: ""
        property string tip: ""
        property bool on: false
        signal hit()
        implicitWidth: 38
        implicitHeight: 38
        radius: Theme.cornerR(10, 2)
        color: on ? Theme.acc(0.24) : (tm.containsMouse ? Theme.hover : "transparent")
        border.width: on ? 1 : 0
        border.color: Theme.lit(0.5)
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Icon { anchors.centerIn: parent; facet: tbtn.icon; size: 18; tint: Theme.text }
        MouseArea {
            id: tm
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tbtn.hit()
        }
    }

    // ── toolbar ──
    RowLayout {
        id: toolbar
        x: 16
        y: 14
        width: parent.width - 32
        height: 40
        spacing: 4

        ToolBtn { icon: "crop"; on: ed.tool === "crop"; onHit: ed.tool = "crop" }
        ToolBtn { icon: "pen"; on: ed.tool === "pen"; onHit: ed.tool = "pen" }
        ToolBtn { icon: "highlight"; on: ed.tool === "mark"; onHit: ed.tool = "mark" }
        ToolBtn { icon: "arrow-draw"; on: ed.tool === "arrow"; onHit: ed.tool = "arrow" }
        ToolBtn { icon: "rect-draw"; on: ed.tool === "box"; onHit: ed.tool = "box" }
        Rectangle { implicitWidth: 1; implicitHeight: 24; color: Theme.edge; Layout.leftMargin: 4; Layout.rightMargin: 4 }
        Repeater {
            model: [Theme.accent, "#ef4444", "#facc15", "#ffffff"]
            delegate: Rectangle {
                required property var modelData
                readonly property bool on: Qt.colorEqual(ed.ink, modelData)
                implicitWidth: 22
                implicitHeight: 22
                radius: 11
                color: modelData
                border.width: on ? 2 : 1
                border.color: on ? Theme.text : Qt.rgba(1, 1, 1, 0.3)
                scale: on ? 1.12 : 1
                Behavior on scale { NumberAnimation { duration: Theme.motionFast } }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ed.ink = parent.modelData }
            }
        }
        Rectangle { implicitWidth: 1; implicitHeight: 24; color: Theme.edge; Layout.leftMargin: 4; Layout.rightMargin: 4 }
        ToolBtn { icon: "undo"; opacity: ed.history.length > 0 ? 1 : 0.4; onHit: ed.undo() }
        Item { Layout.fillWidth: true }
        FButton { text: "New snip"; onClicked: ed.back() }
        FButton { text: "Copy"; onClicked: ed.copy() }
        FButton { text: "Save"; primary: true; onClicked: ed.save() }
        ToolBtn { icon: "close"; onHit: ed.done() }
    }

    // ── the picture, scaled to fit ──
    Item {
        id: view
        x: (parent.width - width) / 2
        y: toolbar.y + toolbar.height + 14
        width: Math.max(80, ed.crop.width * ed.k)
        height: Math.max(60, ed.crop.height * ed.k)
        clip: true

        Item {
            id: paper
            width: ed.crop.width
            height: ed.crop.height
            scale: ed.k
            transformOrigin: Item.TopLeft
            Image {
                anchors.fill: parent
                source: ed.source
                cache: false
                smooth: true
                sourceClipRect: Qt.rect(ed.area.x + ed.crop.x, ed.area.y + ed.crop.y, ed.crop.width, ed.crop.height)
            }
            Canvas {
                id: canvas
                anchors.fill: parent
                onPaint: {
                    var ctx = getContext("2d");
                    ctx.reset();
                    ctx.translate(-ed.crop.x, -ed.crop.y);
                    var all = ed.live ? ed.strokes.concat([ed.live]) : ed.strokes;
                    for (var i = 0; i < all.length; i++) drawStroke(ctx, all[i]);
                }
                function drawStroke(ctx, s) {
                    var p = s.pts;
                    if (!p || p.length < 1) return;
                    ctx.save();
                    ctx.lineCap = s.tool === "mark" ? "butt" : "round";
                    ctx.lineJoin = "round";
                    ctx.strokeStyle = s.color;
                    ctx.globalAlpha = s.tool === "mark" ? 0.38 : 1;
                    ctx.lineWidth = s.width;
                    ctx.beginPath();
                    if (s.tool === "box" && p.length > 1) {
                        var a = p[0];
                        var b = p[p.length - 1];
                        ctx.rect(Math.min(a.x, b.x), Math.min(a.y, b.y), Math.abs(b.x - a.x), Math.abs(b.y - a.y));
                    } else if (s.tool === "arrow" && p.length > 1) {
                        var f = p[0];
                        var t = p[p.length - 1];
                        var ang = Math.atan2(t.y - f.y, t.x - f.x);
                        var head = Math.max(14, s.width * 4);
                        ctx.moveTo(f.x, f.y);
                        ctx.lineTo(t.x, t.y);
                        ctx.moveTo(t.x, t.y);
                        ctx.lineTo(t.x - head * Math.cos(ang - 0.45), t.y - head * Math.sin(ang - 0.45));
                        ctx.moveTo(t.x, t.y);
                        ctx.lineTo(t.x - head * Math.cos(ang + 0.45), t.y - head * Math.sin(ang + 0.45));
                    } else {
                        ctx.moveTo(p[0].x, p[0].y);
                        for (var j = 1; j < p.length; j++) ctx.lineTo(p[j].x, p[j].y);
                    }
                    ctx.stroke();
                    ctx.restore();
                }
            }
        }

        // crop box while dragging
        Rectangle {
            id: cropBox
            visible: false
            color: Theme.acc(0.12)
            border.width: 2
            border.color: Theme.accentLight
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.CrossCursor
            property point from: Qt.point(0, 0)
            // view (scaled) → snip pixels
            function px(m) { return Qt.point(ed.crop.x + m.x / ed.k, ed.crop.y + m.y / ed.k); }
            onPressed: mouse => {
                from = Qt.point(mouse.x, mouse.y);
                if (ed.cropping) {
                    cropBox.x = mouse.x; cropBox.y = mouse.y; cropBox.width = 0; cropBox.height = 0;
                    cropBox.visible = true;
                    return;
                }
                var w = ed.tool === "mark" ? 22 : ed.tool === "pen" ? 4 : 5;
                // the same thickness on screen whatever the zoom
                ed.live = { tool: ed.tool, color: ed.ink.toString(), width: w / ed.k, pts: [px(mouse)] };
                canvas.requestPaint();
            }
            onPositionChanged: mouse => {
                if (ed.cropping && cropBox.visible) {
                    // (kept inside the picture, however far the mouse goes)
                    var mx = Math.max(0, Math.min(ed.crop.width * ed.k, mouse.x)), my = Math.max(0, Math.min(ed.crop.height * ed.k, mouse.y));
                    cropBox.x = Math.min(from.x, mx); cropBox.y = Math.min(from.y, my);
                    cropBox.width = Math.abs(mx - from.x); cropBox.height = Math.abs(my - from.y);
                    return;
                }
                if (!ed.live) return;
                var pts = ed.live.pts;
                var q = px(mouse);
                if (ed.live.tool === "arrow" || ed.live.tool === "box") pts = [pts[0], q];
                else pts = pts.concat([q]);
                ed.live = { tool: ed.live.tool, color: ed.live.color, width: ed.live.width, pts: pts };
                canvas.requestPaint();
            }
            onReleased: mouse => {
                if (ed.cropping && cropBox.visible) {
                    cropBox.visible = false;
                    if (cropBox.width > 6 && cropBox.height > 6) {
                        var nc = Qt.rect(Math.round(ed.crop.x + cropBox.x / ed.k), Math.round(ed.crop.y + cropBox.y / ed.k),
                                         Math.round(cropBox.width / ed.k), Math.round(cropBox.height / ed.k));
                        ed.history = ed.history.concat([{ crop: ed.crop }]);
                        ed.crop = nc;
                        ed.tool = "pen";
                        canvas.requestPaint();
                    }
                    return;
                }
                if (!ed.live) return;
                if (ed.live.pts.length > 1 || ed.live.tool === "pen") {
                    ed.strokes = ed.strokes.concat([ed.live]);
                    ed.history = ed.history.concat(["stroke"]);
                }
                ed.live = null;
                canvas.requestPaint();
            }
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 10
        text: ed.problem !== "" ? ed.problem : (ed.cropping ? "Drag a box to crop · " : "") + Math.round(ed.crop.width) + " × " + Math.round(ed.crop.height)
              + " · Ctrl+C copies, Ctrl+S saves to Pictures › Screenshots"
        color: ed.problem !== "" ? Theme.bad : Theme.dim
        font.family: Theme.font
        font.pixelSize: 12
    }
}
