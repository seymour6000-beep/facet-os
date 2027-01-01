import QtQuick

// 3.4: your car, in its window (CarWindow.qml): the tank, the car from above with its
// tires, and the rest in a list. It only shows: locking and starting stay in FordPass.
Item {
    id: cs
    property var car: null
    property var lean: null                  // the metal sheet it lies on
    readonly property var c: car || { tires: [], fuel: null, charge: null, range: null }
    readonly property var full: Car.levelOf(c)
    readonly property real base: (lean ? lean.west(y0 + height) : 0) + 66
    readonly property int y0: 200
    function open_(v) { return v === true ? "Open" : "Closed"; }
    function tire(at) { for (var i = 0; i < c.tires.length; i++) if (c.tires[i].at === at) return c.tires[i]; return null; }
    readonly property var facts: {
        var l = [];
        if (c.locked !== null) l.push({ n: "Locks", v: c.locked ? "Locked" : "Unlocked", bad: !c.locked && c.running !== true });
        if (c.doorsOpen !== null) l.push({ n: c.opened ? c.opened : "Doors", v: open_(c.doorsOpen), bad: c.doorsOpen && c.running !== true });
        if (c.windowsOpen !== null) l.push({ n: "Windows", v: open_(c.windowsOpen), bad: c.windowsOpen && c.running !== true });
        if (c.odometer !== null) l.push({ n: "Driven", v: Car.many(c.odometer) + " " + c.odometerUnit, bad: false });
        if (c.oil !== null) l.push({ n: "Oil life", v: Math.round(c.oil) + "%", bad: c.oil <= 10 });
        if (c.battery !== null) l.push({ n: "12 V battery", v: Math.round(c.battery) + "%", bad: c.battery < 40 });
        if (c.outside !== null) l.push({ n: "Outside it", v: Math.round(c.outside) + "°", bad: false });
        return l;
    }

    component Words: Text { textFormat: Text.PlainText; color: "#ffffff"; font.family: Theme.font; font.pixelSize: 38; font.weight: Font.Bold; elide: Text.ElideRight }

    GlassPlate {
        id: tank
        x: cs.base; width: 880; height: cs.height
        shadow: false
        kind: cs.full !== null && cs.full <= 15 ? "copper" : "dark"
        Words { x: tank.west(110) + 50; y: 34; text: cs.full !== null ? Math.round(cs.full) + "%" : "Fuel"; font.pixelSize: 156 }
        Words { x: tank.west(262) + 50; y: 232; width: 470; text: cs.c.fuel !== null || cs.full === null ? "Gas in the tank" : "Charge in the battery"; color: "#dfe7ea"; font.weight: Font.Medium }
        Words { x: tank.west(380) + 50; y: 340; width: 470; text: Car.rangeOf(cs.c); font.pixelSize: 78 }
        Words { visible: cs.c.range !== null; x: tank.west(450) + 50; y: 432; width: 470; text: "until it's empty"; color: "#dfe7ea"; font.weight: Font.Medium }
        SlantBox { x: tank.west(540) + 40; y: 522; width: 470; height: 30; slant: 16; round: 5; metal: false; color: Qt.rgba(1, 1, 1, 0.2) }
        SlantBox { visible: cs.full > 0; x: tank.west(540) + 40; y: 522; width: Math.max(26, 470 * Math.min(100, cs.full || 0) / 100); height: 30; slant: 16; round: 5; metal: false; color: "#ffffff" }
    }

    // ── from above, nose to the right ──
    Item {
        id: above
        x: cs.base + 950; width: 900; height: cs.height
        Canvas {
            id: pic
            anchors.centerIn: parent
            width: 760; height: 330
            readonly property color ink: Theme.text
            readonly property color glass: Theme.accentLight
            readonly property string lows: cs.c.tires.filter(t => t.low).map(t => t.at).join()
            onInkChanged: requestPaint()
            onGlassChanged: requestPaint()
            onLowsChanged: requestPaint()
            onPaint: {
                var g = getContext("2d");
                g.reset();
                function box(x, y, w, h, r) { g.beginPath(); g.moveTo(x + r, y); g.arcTo(x + w, y, x + w, y + h, r); g.arcTo(x + w, y + h, x, y + h, r); g.arcTo(x, y + h, x, y, r); g.arcTo(x, y, x + w, y, r); g.closePath(); }
                function path(p) { g.beginPath(); p.forEach((q, i) => { if (i) g.lineTo(q[0], q[1]); else g.moveTo(q[0], q[1]); }); g.closePath(); }
                // wheels, half under it
                [["rearLeft", 118, 12], ["frontLeft", 548, 12], ["rearRight", 118, 284], ["frontRight", 548, 284]].forEach(t => {
                    box(t[1], t[2], 104, 34, 10);
                    g.fillStyle = pic.lows.split(",").indexOf(t[0]) >= 0 ? "#d9632f" : "#1a2126";
                    g.fill();
                });
                var paint = g.createLinearGradient(0, 28, 0, 302);
                paint.addColorStop(0, "#7d8b93"); paint.addColorStop(0.18, "#c4d0d6"); paint.addColorStop(0.5, "#dfe7eb"); paint.addColorStop(0.82, "#b4c1c8"); paint.addColorStop(1, "#6d7a82");
                g.beginPath();
                g.moveTo(40, 34); g.lineTo(640, 30); g.quadraticCurveTo(724, 36, 734, 90); g.lineTo(738, 240); g.quadraticCurveTo(724, 294, 640, 300); g.lineTo(40, 296); g.quadraticCurveTo(20, 294, 20, 272); g.lineTo(20, 58); g.quadraticCurveTo(20, 36, 40, 34); g.closePath();
                g.fillStyle = paint; g.fill();
                g.lineWidth = 3; g.strokeStyle = "#5b676e"; g.stroke();
                // the bed
                box(40, 58, 226, 214, 12); g.fillStyle = "#2a343a"; g.fill();
                g.strokeStyle = "#48555c"; g.lineWidth = 4;
                for (var i = 0; i < 6; i++) { g.beginPath(); g.moveTo(56, 86 + i * 32); g.lineTo(250, 86 + i * 32); g.stroke(); }
                // glass around the roof
                path([[282, 62], [512, 54], [562, 82], [562, 248], [512, 276], [282, 268]]); g.fillStyle = "#1b2a33"; g.fill();
                g.fillStyle = "rgba(160,215,235,0.35)"; path([[508, 64], [552, 88], [552, 242], [508, 266]]); g.fill();
                box(304, 78, 188, 174, 22); g.fillStyle = paint; g.fill(); g.strokeStyle = "#7b8890"; g.lineWidth = 2; g.stroke();
                // hood, lamps, mirrors
                g.strokeStyle = "#8f9ca3"; g.lineWidth = 3;
                g.beginPath(); g.moveTo(580, 92); g.lineTo(714, 108); g.moveTo(580, 238); g.lineTo(714, 222); g.stroke();
                g.fillStyle = "#fff4d6"; box(708, 54, 22, 40, 8); g.fill(); box(708, 236, 22, 40, 8); g.fill();
                g.fillStyle = "#c23b2e"; box(20, 50, 12, 38, 4); g.fill(); box(20, 242, 12, 38, 4); g.fill();
                g.fillStyle = "#4b585f"; box(500, 8, 34, 24, 8); g.fill(); box(500, 298, 34, 24, 8); g.fill();
            }
        }
        Repeater {
            model: [{ at: "rearLeft", x: 60, y: 14 }, { at: "frontLeft", x: 490, y: 14 }, { at: "rearRight", x: 60, y: 486 }, { at: "frontRight", x: 490, y: 486 }]
            Column {
                required property var modelData
                readonly property var t: cs.tire(modelData.at)
                visible: t !== null
                x: modelData.x; y: modelData.y; width: 360
                Words { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: parent.t ? parent.t.pressure || (parent.t.low ? "Low" : "Fine") : ""; color: parent.t && parent.t.low ? Theme.bad : Theme.text; font.pixelSize: 46 }
                Words { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: parent.t ? parent.t.name + (parent.t.low ? ", low" : "") : ""; color: parent.t && parent.t.low ? Theme.bad : Theme.dim; font.pixelSize: 28; font.weight: Font.Medium }
            }
        }
    }

    GlassPlate {
        id: rest
        x: cs.base + 1810; width: 900; height: cs.height
        shadow: false
        kind: "dark"
        Repeater {
            model: cs.facts
            Item {
                id: line
                required property var modelData
                required property int index
                readonly property real step: Math.min(92, (cs.height - 50) / Math.max(1, cs.facts.length))
                y: 25 + index * step; height: step - 8
                x: rest.west(y + height) + 24; width: 546
                SlantBox { anchors.fill: parent; slant: Math.round(height * Theme.leanBy); round: 8; metal: false; color: line.modelData.bad ? "#a4552e" : Qt.rgba(1, 1, 1, 0.09) }
                Words { x: 62; anchors.verticalCenter: parent.verticalCenter; text: line.modelData.n; font.pixelSize: 30; font.weight: Font.Medium; color: line.modelData.bad ? "#ffe9dc" : "#dfe7ea" }
                Words { anchors.right: parent.right; anchors.rightMargin: 58; anchors.verticalCenter: parent.verticalCenter; text: line.modelData.v; font.pixelSize: 34 }
            }
        }
    }
}
