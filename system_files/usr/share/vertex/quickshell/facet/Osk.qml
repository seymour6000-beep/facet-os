import QtQuick

// 6.3: the on-screen keyboard's keys, drawn the Vertex way. It only says what was pressed:
// OskWindow.qml types it into apps; the lock and sign-in screens put it in the password box.
// Several fingers at once work (one key is typed when the next goes down). Hold a letter
// for its accents, and the top row for digits.
Item {
    id: osk
    objectName: "touchKeys"                  // the touch add-on leaves holding alone here
    signal typed(string text)
    signal pressed(int mods, int code)       // Linux's number for the key
    signal closed()
    property string page: "abc"              // "abc", "123", "sym", "more"
    property bool upper: false
    property bool caps: false
    property int mods: 0                     // Ctrl 4, Alt 8, Super 64: for the next key only
    property bool closable: true
    property bool full: true                 // false: no Ctrl, arrows… (the password box)
    readonly property real gap: Math.max(4, width / 260)
    readonly property real keyH: (height - gap * 5) / 4

    readonly property var accents: ({ e: "éèêë", a: "àâäáæ", c: "ç", i: "îïí", o: "ôöóœø", u: "ùûüú", n: "ñ", y: "ÿ", s: "ß",
        "'": "’\"«»", ".": "…,?!", "$": "€£¥¢", "-": "–—_", "?": "¿", "!": "¡", "q": "", "w": "" })
    readonly property var digits: ({ q: "1", w: "2", e: "3", r: "4", t: "5", y: "6", u: "7", i: "8", o: "9", p: "0" })
    function chars(s) { return s.split("").map(c => ({ t: c })); }
    readonly property var back: ({ n: "⌫", k: 14, w: 1.5, dark: true, again: true })
    readonly property var enter: ({ n: "Enter", k: 28, w: 1.8, dark: true, main: true })
    readonly property var foot: [{ n: page === "abc" ? "?123" : "abc", go: page === "abc" ? "123" : "abc", w: 1.5, dark: true }]
        .concat(full ? [{ n: "Ctrl…", go: "more", w: 1.3, dark: true }] : []).concat([{ t: "," }, { n: " ", t: " ", w: 4.6 }, { t: "." }])
        .concat(full ? [{ n: "◀", k: 105, dark: true, again: true }, { n: "▶", k: 106, dark: true, again: true }] : [])
        .concat([enter]).concat(closable ? [{ n: "▼", close: true, w: 1.1, dark: true }] : [])
    readonly property var pages: ({
        abc: [chars("qwertyuiop").concat([back]), [{ gapped: 0.5 }].concat(chars("asdfghjkl")).concat([{ t: "'" }, { gapped: 0.5 }]),
              [{ n: "⇧", shift: true, w: 1.5, dark: true }].concat(chars("zxcvbnm")).concat([{ t: "-" }, { t: "?" }, { n: "⇧", shift: true, w: 1.5, dark: true }]), foot],
        "123": [chars("1234567890").concat([back]), chars("@#$%&*()\"'").concat([{ t: "=" }]),
              [{ n: "#+=", go: "sym", w: 1.5, dark: true }].concat(chars("-/:;!?_+,")), foot],
        sym: [chars("[]{}<>^~|\\").concat([back]), chars("€£¥¢§°•±×÷").concat([{ t: "`" }]),
              [{ n: "?123", go: "123", w: 1.5, dark: true }].concat(chars("«»“”‘’–—…")), foot],
        more: [[["Esc", 1], ["F1", 59], ["F2", 60], ["F3", 61], ["F4", 62], ["F5", 63], ["F6", 64], ["F11", 87], ["F12", 88]].map(k => ({ n: k[0], k: k[1], dark: true })).concat([back]),
               [["Tab", 15], ["Home", 102], ["End", 107], ["Page up", 104], ["Page down", 109], ["Delete", 111]].map(k => ({ n: k[0], k: k[1], dark: true })).concat([{ n: "▲", k: 103, dark: true, again: true }]),
               [{ n: "Ctrl", mod: 4, dark: true }, { n: "Alt", mod: 8, dark: true }, { n: "Super", mod: 64, dark: true }].concat(["c", "v", "x", "z", "a", "s"].map(c => ({ n: "Ctrl " + c.toUpperCase(), k: ({ c: 46, v: 47, x: 45, z: 44, a: 30, s: 31 })[c], with: 4 }))).concat([{ n: "▼", k: 108, dark: true, again: true }]), foot]
    })
    readonly property var rows: pages[page]
    // every key with its place, worked out once per page
    readonly property var keys: {
        var out = [];
        for (var r = 0; r < rows.length; r++) {
            var total = rows[r].reduce((s, k) => s + (k.gapped || k.w || 1), 0);
            var unit = (width - gap * 2) / total, x = gap;
            for (var i = 0; i < rows[r].length; i++) {
                var k = rows[r][i], w = (k.gapped || k.w || 1) * unit;
                if (!k.gapped) out.push({ key: k, x: x + gap / 2, y: gap + r * (keyH + gap), w: w - gap, h: keyH });
                x += w;
            }
        }
        return out;
    }
    function label(k) { return k.n !== undefined ? k.n : upper || caps ? k.t.toUpperCase() : k.t; }
    function more(k) {
        if (k.t === undefined) return [];
        var l = (digits[k.t] && page === "abc" ? [digits[k.t]] : []).concat((accents[k.t] || "").split("").filter(c => c !== ""));
        return upper || caps ? l.map(c => c.toUpperCase()) : l;
    }
    // the key under a finger; between keys it's the nearest one
    function at(x, y) {
        var best = -1, d = 1e9;
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i], dx = Math.max(k.x - x, 0, x - k.x - k.w), dy = Math.max(k.y - y, 0, y - k.y - k.h), e = dx * dx + dy * dy;
            if (e < d) { d = e; best = i; }
        }
        return d < 900 ? best : -1;
    }

    // what's down: finger id -> key number
    property var down: ({})
    property var order: []
    property var strip: null                 // { finger, from, list, pick }: accents of a held letter
    property double shiftAt: 0

    function put(f, i) { var d = Object.assign({}, down); if (i < 0) delete d[f]; else d[f] = i; down = d; }
    function start(f, x, y) {
        var i = at(x, y);
        if (i < 0) return;
        for (var o of order.slice()) finish(o);         // the finger before is done, though still down
        order = order.concat([f]);
        put(f, i);
        var k = keys[i].key;
        if (k.again) { act(k); again.interval = 420; again.restart(); }
        else hold.restart();
    }
    function moved(f, x) {
        if (!strip || strip.finger !== f) return;
        var n = Math.floor((x - strip.x) / strip.w);
        n = Math.max(0, Math.min(strip.list.length - 1, n));
        if (n !== strip.pick) strip = Object.assign({}, strip, { pick: n });
    }
    function finish(f) {
        if (order.indexOf(f) < 0) return;
        order = order.filter(o => o !== f);
        var i = down[f];
        put(f, -1);
        hold.stop();
        again.stop();
        if (strip && strip.finger === f) { var c = strip.list[strip.pick]; strip = null; say(c); return; }
        if (i !== undefined && keys[i] && !keys[i].key.again) act(keys[i].key);
    }
    function drop() { down = ({}); order = []; strip = null; hold.stop(); again.stop(); }
    onPageChanged: drop()
    onVisibleChanged: { drop(); mods = 0; upper = false; caps = false; }
    function say(c) { typed(c); if (upper) upper = false; }
    readonly property var usCodes: ({ a: 30, b: 48, c: 46, d: 32, e: 18, f: 33, g: 34, h: 35, i: 23, j: 36, k: 37, l: 38, m: 50, n: 49, o: 24, p: 25, q: 16, r: 19, s: 31, t: 20, u: 22, v: 47, w: 17, x: 45, y: 21, z: 44, " ": 57,
        "1": 2, "2": 3, "3": 4, "4": 5, "5": 6, "6": 7, "7": 8, "8": 9, "9": 10, "0": 11, "-": 12, "=": 13 })
    function act(k) {
        if (k.close) { closed(); return; }
        if (k.go) { page = k.go; return; }
        if (k.mod) { mods = mods ^ k.mod; return; }
        if (k.shift) {
            var now = Date.now();
            if (caps) { caps = false; upper = false; }
            else if (upper && now - shiftAt < 400) { caps = true; upper = false; }
            else upper = !upper;
            shiftAt = now;
            return;
        }
        if (k.k !== undefined) { pressed((k.with || 0) | mods | (upper && k.again !== true ? 1 : 0), k.k); mods = 0; return; }
        if (mods !== 0 && usCodes[k.t] !== undefined) { pressed(mods | (upper ? 1 : 0), usCodes[k.t]); mods = 0; upper = false; return; }
        say(label(k) === k.n ? k.t : label(k));
    }
    Timer {
        id: hold
        interval: 380
        onTriggered: {
            var f = osk.order[osk.order.length - 1], i = osk.down[f];
            if (i === undefined || !osk.keys[i]) return;
            var k = osk.keys[i], l = osk.more(k.key);
            if (l.length === 0) return;
            var w = Math.max(44, k.w), x = Math.max(0, Math.min(osk.width - w * l.length, k.x));
            osk.strip = { finger: f, list: l, pick: Math.max(0, Math.min(l.length - 1, Math.floor((k.x + k.w / 2 - x) / w))), x: x, w: w, y: k.y - osk.keyH - 4, h: osk.keyH };
        }
    }
    Timer {
        id: again
        repeat: true
        onTriggered: { interval = 55; var i = osk.down[osk.order[osk.order.length - 1]]; if (i !== undefined && osk.keys[i]) osk.act(osk.keys[i].key); else stop(); }
    }

    Repeater {
        model: osk.keys
        delegate: Rectangle {
            id: cap
            required property var modelData
            required property int index
            readonly property var k: modelData.key
            readonly property bool held: Object.values(osk.down).indexOf(index) >= 0
            readonly property bool lit: (k.shift && (osk.upper || osk.caps)) || (k.mod !== undefined && (osk.mods & k.mod) !== 0)
            x: modelData.x
            y: modelData.y
            width: modelData.w
            height: modelData.h
            radius: Theme.cornerR(10, 2)
            color: held ? Theme.acc(0.5) : lit ? Theme.acc(0.32) : k.main ? Theme.acc(0.22) : k.dark ? Theme.over(0.05) : Theme.over(0.11)
            border.width: 1
            border.color: lit || k.main ? Theme.lit(0.4) : Theme.edge
            Text {
                anchors.centerIn: parent
                width: parent.width - 4
                horizontalAlignment: Text.AlignHCenter
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 9
                text: osk.label(cap.k)
                textFormat: Text.PlainText
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: cap.k.n === undefined ? Math.min(26, osk.keyH * 0.42) : Math.min(17, osk.keyH * 0.3)
                font.underline: cap.k.shift === true && osk.caps
            }
            Text {
                visible: osk.page === "abc" && osk.digits[cap.k.t] !== undefined
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 5
                text: osk.digits[cap.k.t] || ""
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 11
            }
        }
    }
    Rectangle {
        visible: osk.strip !== null
        x: osk.strip ? osk.strip.x : 0
        y: osk.strip ? osk.strip.y : 0
        width: osk.strip ? osk.strip.w * osk.strip.list.length : 0
        height: osk.strip ? osk.strip.h : 0
        radius: Theme.cornerR(10, 2)
        color: Theme.solid
        border.width: 1
        border.color: Theme.lit(0.6)
        Row {
            anchors.fill: parent
            Repeater {
                model: osk.strip ? osk.strip.list : []
                delegate: Rectangle {
                    required property string modelData
                    required property int index
                    width: osk.strip ? osk.strip.w : 0
                    height: parent ? parent.height : 0
                    radius: Theme.cornerR(10, 2)
                    color: osk.strip && osk.strip.pick === index ? Theme.acc(0.5) : "transparent"
                    Text { anchors.centerIn: parent; text: parent.modelData; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 24 }
                }
            }
        }
    }
    MultiPointTouchArea {
        anchors.fill: parent
        onPressed: points => points.forEach(p => osk.start(p.pointId, p.x, p.y))
        onUpdated: points => points.forEach(p => osk.moved(p.pointId, p.x))
        onReleased: points => points.forEach(p => osk.finish(p.pointId))
        onCanceled: osk.drop()
    }
}
