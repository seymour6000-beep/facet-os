import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

// Alloy Write (1.6.0): a simple word processor in Alloy's glass look, like
// WordPad. A white page on the dark glass; the toolbar above it. Opens and
// saves .docx, .odt, .rtf and .txt through /usr/libexec/facet/write.py.
FloatingWindow {
    id: win

    property string startPath: ""
    property string path: ""            // the file on disk ("" = new document)
    property bool modified: false
    property real zoom: 1.0
    property string status: ""
    property string panel: ""           // "", "open", "find", "print", "spacing", "color", "highlight", "recover", "unsaved"
    property var recent: []
    property var printers: []
    property string printer: ""
    property int copies: 1
    property var recovery: null
    property bool loading: false
    property bool quitting: false
    property bool probing: false        // looking through a selection's styles
    property int rev: 0                 // bumps on every change
    property var pending: null          // what to do once unsaved changes are saved or thrown away
    property int words: 0
    property int chars: 0
    // what the cursor is sitting on, for the toolbar's lit buttons
    property bool isBold: false
    property bool isItalic: false
    property bool isUnderline: false
    property bool isStrike: false
    property string curFamily: "Noto Sans"
    property real curSize: 11
    property int curAlign: Text.AlignLeft

    readonly property string fileName: path === "" ? "Untitled" : path.substring(path.lastIndexOf("/") + 1)
    readonly property string home: Quickshell.env("HOME") || "/"
    readonly property var fonts: {
        var all = Qt.fontFamilies();
        var nice = ["Noto Sans", "Noto Serif", "Inter", "Carlito", "Caladea", "Liberation Sans", "Liberation Serif",
                    "Liberation Mono", "DejaVu Sans", "DejaVu Serif", "JetBrains Mono", "Cantarell", "Source Sans 3"];
        var out = nice.filter(f => all.indexOf(f) >= 0);
        for (var i = 0; i < all.length && out.length < 40; i++)
            if (out.indexOf(all[i]) < 0 && all[i].charAt(0) !== ".") out.push(all[i]);
        return out;
    }
    readonly property var sizes: [8, 9, 10, 11, 12, 14, 16, 18, 20, 24, 28, 32, 36, 48, 72]
    readonly property var swatches: ["#1a1a1a", "#5f6368", "#d93025", "#e8710a", "#f9ab00", "#188038", "#1a73e8", "#5b8cff", "#8b5cf6", "#a142f4", "#c2185b", "#ffffff"]
    readonly property var marks: ["#fff176", "#aed581", "#81d4fa", "#ce93d8", "#ffab91", "#ffffff"]

    title: (modified ? "• " : "") + fileName + " — Alloy Write"
    implicitWidth: 1400
    implicitHeight: 920
    color: Theme.glassRoom
    BackgroundEffect.blurRegion: Theme.glass ? windowGlass : null      // 2.3
    Region { id: windowGlass; item: win.contentItem }

    onVisibleChanged: if (!visible) leave()
    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: if (!win.visible) win.leave()
    }

    Component.onCompleted: {
        refreshRecent();
        if (startPath !== "") loadFile(startPath, checkRecovery);
        else checkRecovery();
        edit.forceActiveFocus();
    }

    // ---- talking to the helper ----
    Component {
        id: callComp
        Process {
            id: proc
            property var done: null
            property string input: ""
            stdinEnabled: input !== ""
            onRunningChanged: {
                if (running && input !== "") { write(input); stdinEnabled = false; }
            }
            stdout: StdioCollector {
                onStreamFinished: {
                    var r = null;
                    try { r = JSON.parse(this.text); } catch (e) { r = null; }
                    if (proc.done) proc.done(r);
                    proc.destroy();
                }
            }
        }
    }
    function call(args, input, done) {
        var p = callComp.createObject(win, { command: ["/usr/libexec/facet/write.py"].concat(args), input: input || "", done: done });
        p.running = true;
    }
    Component {
        id: pickComp
        Process {
            id: pick
            property var done: null
            stdout: StdioCollector {
                onStreamFinished: {
                    var f = this.text.trim();
                    if (f !== "" && pick.done) pick.done(f);
                    pick.destroy();
                }
            }
        }
    }
    // Alloy's own Open and Save windows (5.1; KDE's if they can't open)
    function pickFile(args, done) {
        var p = pickComp.createObject(win, { command: ["/usr/libexec/facet/pick.py", "--title", "Alloy Write"].concat(args), done: done });
        p.running = true;
    }

    // ---- files ----
    function leave() {
        if (quitting) return;
        quitting = true;
        if (modified) call(["autosave", "save", path], edit.text, function () { Qt.quit(); });
        else call(["autosave", "clear"], "", function () { Qt.quit(); });
    }
    // work left behind by a window that was closed or crashed
    function checkRecovery() {
        call(["autosave", "check"], "", function (r) {
            if (r && r.exists) { win.recovery = r; win.panel = "recover"; }
        });
    }
    function recover() {
        var r0 = recovery;
        call(["load", r0.file], "", function (r) {
            if (!r || !r.ok) { win.status = "Couldn't bring that work back."; return; }
            win.loading = true;
            edit.text = r.html;
            win.loading = false;
            win.path = r0.path || "";
            win.modified = true;
            win.panel = "";
            win.status = "Recovered. Save it to keep it.";
            win.call(["autosave", "save", win.path], edit.text, function (k) { if (k && k.ok) win.call(["autosave", "clear", r0.file], "", null); });
        });
    }
    // unsaved changes: ask before they're replaced
    function guard(next) {
        if (!modified) { next(); return; }
        pending = next;
        panel = "unsaved";
    }
    function goOn() {
        var next = pending;
        pending = null;
        panel = "";
        if (next) next();
    }
    function newDoc() { guard(blankDoc); }
    function blankDoc() {
        loading = true;
        edit.text = "";
        path = "";
        modified = false;
        loading = false;
        panel = "";
        status = "";
        edit.forceActiveFocus();
    }
    function openFile(f) { guard(function () { win.loadFile(f, null); }); }
    function loadFile(f, then) {
        status = "Opening…";
        call(["load", f], "", function (r) {
            if (!r || !r.ok) { win.status = r && r.message ? r.message : "Couldn't open that file."; if (then) then(); return; }
            win.loading = true;
            edit.text = r.html;
            win.loading = false;
            win.path = f;
            win.modified = false;
            win.status = "";
            win.panel = "";
            edit.cursorPosition = 0;
            win.refreshRecent();
            win.updateCounts();
            if (then) then();
        });
    }
    function browseOpen() {
        panel = "";
        pickFile(["--getopenfilename", path !== "" ? path : home + "/Documents",
                  "*.docx *.odt *.rtf *.txt|Documents\n*.docx|Word document\n*.odt|OpenDocument text\n*.rtf|Rich text\n*.txt|Plain text"],
                 function (f) { win.openFile(f); });
    }
    function saveTo(f, then) {
        status = "Saving…";
        var at = rev;
        call(["save", "-", f], edit.text, function (r) {
            if (!r || !r.ok) { win.status = r && r.message ? r.message : "Couldn't save."; return; }
            win.path = r.path;
            win.modified = win.rev !== at;      // typed some more while it was saving
            win.status = (r.format === "txt" ? "Saved as plain text (no formatting)" : "Saved") + " · " + Qt.formatTime(new Date(), Theme.timeFormat);
            if (!win.modified) win.call(["autosave", "clear"], "", null);
            win.refreshRecent();
            if (then) then();
        });
    }
    function save(then) {
        if (path === "") saveAs(then);
        else saveTo(path, then);
    }
    function saveAs(then) {
        var start = path !== "" ? path : home + "/Documents/Untitled.docx";
        pickFile(["--getsavefilename", start,
                  "*.docx|Word document (.docx)\n*.odt|OpenDocument text (.odt)\n*.rtf|Rich text (.rtf)\n*.txt|Plain text (.txt)"],
                 function (f) { win.saveTo(f, then); });
    }
    function refreshRecent() {
        call(["recent"], "", function (r) { win.recent = Array.isArray(r) ? r : []; });
    }

    // ---- autosave: every 30 seconds while there are unsaved changes ----
    Timer {
        interval: 30000
        running: win.modified
        repeat: true
        onTriggered: win.call(["autosave", "save", win.path], edit.text, null)
    }

    // ---- formatting ----
    function sel() { return edit.cursorSelection; }
    function toggle(what) {
        var prop = { b: "bold", i: "italic", u: "underline", s: "strikeout" }[what];
        var on = !{ b: isBold, i: isItalic, u: isUnderline, s: isStrike }[what];
        setFont(prop, on);
    }
    function setFamily(fam) { setFont("family", fam); edit.forceActiveFocus(); }
    function setSize(pt) { setFont("pointSize", pt); edit.forceActiveFocus(); }
    // Qt sets a selection's whole font at once, which would give all of it one size
    // and family: with several styles in the selection, go through it piece by piece.
    function setFont(prop, value) {
        var a = Math.min(edit.selectionStart, edit.selectionEnd);
        var b = Math.max(edit.selectionStart, edit.selectionEnd);
        var pieces = [[a, b]];
        probing = true;
        if (b - a > 1 && mixedStyles(a, b)) {
            pieces = [];
            var last = "";
            for (var i = a; i < b; i++) {
                edit.select(i, i + 1);
                var c = sel().font;
                var key = [c.family, c.pointSize, c.bold, c.italic, c.underline, c.strikeout].join("|");
                if (key === last) pieces[pieces.length - 1][1] = i + 1;
                else pieces.push([i, i + 1]);
                last = key;
            }
        }
        for (var k = 0; k < pieces.length; k++) {
            if (b > a) edit.select(pieces[k][0], pieces[k][1]);
            var f = sel().font;
            f[prop] = value;
            sel().font = f;
        }
        if (b > a) edit.select(a, b);
        probing = false;
        syncState();
    }
    function mixedStyles(a, b) {
        var h = fragment(a, b), styles = {};
        (h.match(/<span[^>]*>/g) || []).forEach(function (s) { styles[s] = true; });
        if (h.replace(/<span[^>]*>[\s\S]*?<\/span>/g, "").replace(/<[^>]*>/g, "").trim() !== "") styles[""] = true;
        return Object.keys(styles).length > 1;
    }
    function setColor(c) { sel().color = c; panel = ""; edit.forceActiveFocus(); }
    function setAlign(a) { sel().alignment = a; syncState(); edit.forceActiveFocus(); }
    function syncState() {
        var s = sel();
        if (!s || probing) return;
        var f = s.font;
        isBold = f.bold;
        isItalic = f.italic;
        isUnderline = f.underline;
        isStrike = f.strikeout;
        curFamily = f.family;
        curSize = f.pointSize > 0 ? f.pointSize : 11;
        curAlign = s.alignment;
    }

    // Paragraph-level changes (lists, line spacing) and highlight: rewrite the
    // selected HTML and put it back, so Qt's rich text keeps everything else.
    function paraRange() {
        var t = edit.getText(0, edit.length);
        var a = Math.min(edit.selectionStart, edit.selectionEnd);
        var b = Math.max(edit.selectionStart, edit.selectionEnd);
        // rich text hands out its paragraph ends as U+2029, not "\n"
        var s = a > 0 ? t.lastIndexOf("\u2029", a - 1) + 1 : 0;
        var e = t.indexOf("\u2029", b);
        if (e < 0) e = edit.length;
        return [s, e];
    }
    function fragment(a, b) {
        var h = edit.getFormattedText(a, b);
        var m = /<!--StartFragment-->([\s\S]*)<!--EndFragment-->/.exec(h);
        if (m) return m[1];
        m = /<body[^>]*>([\s\S]*)<\/body>/.exec(h);
        return m ? m[1] : h;
    }
    function bodyOf(a, b) {
        var h = edit.getFormattedText(a, b);
        var m = /<body[^>]*>([\s\S]*)<\/body>/.exec(h);
        var body = m ? m[1] : h;
        // Qt puts an empty paragraph in front when it starts with a list
        if (body.indexOf("<!--StartFragment-->") < 0) body = body.replace(/^\s*<p[^>]*-qt-paragraph-type:empty[^>]*><br \/><\/p>\s*(?=<[uo]l\b)/, "");
        return body.replace(/<!--(Start|End)Fragment-->|\n/g, "");
    }
    // the insides of a..b, which lies within one paragraph
    function inlineOf(a, b) {
        var h = edit.getFormattedText(a, b).replace(/<!--StartFragment-->/g, "");
        var end = h.indexOf("<!--EndFragment-->"), at = 0, m;
        if (end >= 0) h = h.substring(0, end);
        var block = /<(?:p|li|h[1-6])\b[^>]*>/g;
        while ((m = block.exec(h)) !== null) at = block.lastIndex;
        return h.substring(at).replace(/<\/(?:p|li|h[1-6]|ul|ol|body|html)>/g, "").trim() === "" ? "" : h.substring(at);
    }
    // Whole paragraphs a..b with new ones. The first would melt into the paragraph
    // that's there (and keep its style), so it goes after a throwaway one.
    function replaceParas(a, b, html) {
        edit.remove(a, b);
        edit.insert(a, "<p>x</p>" + html);
        edit.remove(a, a + 1);
        edit.remove(a, a + 1);
        win.modified = true;
    }
    // the paragraphs r, plus the ones next to them that are in the same kind of list,
    // so a list stays one list (and keeps counting)
    function wholeList(r, kind) {
        var t = edit.getText(0, edit.length), s = r[0], e = r[1];
        function there(a, b) { return new RegExp("<" + kind + "\\b").test(edit.getFormattedText(a, b)); }
        while (s > 0) {
            var a = s > 1 ? t.lastIndexOf("\u2029", s - 2) + 1 : 0;
            if (!there(a, s - 1)) break;
            s = a;
        }
        while (e < edit.length) {
            var b = t.indexOf("\u2029", e + 1);
            if (b < 0) b = edit.length;
            if (!there(e + 1, b)) break;
            e = b;
        }
        return [s, e];
    }
    function replaceRange(a, b, html) {
        edit.remove(a, b);
        edit.insert(a, html);
        win.modified = true;
    }
    function toggleList(kind) {
        var r = paraRange(), at = r[0];
        var html = bodyOf(r[0], r[1]);
        var inList = /<(ul|ol)\b/.test(html);
        var same = new RegExp("<" + kind + "\\b").test(html);
        if (!(inList && same)) { r = wholeList(r, kind); html = bodyOf(r[0], r[1]); }
        var stripped = html.replace(/<\/?(ul|ol)[^>]*>/g, "").replace(/<li\b/g, "<p").replace(/<\/li>/g, "</p>");
        var out = (inList && same) ? stripped
            : "<" + kind + ">" + stripped.replace(/<p\b/g, "<li").replace(/<\/p>/g, "</li>") + "</" + kind + ">";
        replaceParas(r[0], r[1], out);
        edit.cursorPosition = Math.min(edit.length, at);
        edit.forceActiveFocus();
    }
    function setSpacing(pct) {
        var r = paraRange(), at = r[0];
        if (/<ol\b/.test(bodyOf(r[0], r[1]))) r = wholeList(r, "ol");
        var html = bodyOf(r[0], r[1]).replace(/line-height:[^;\x22]*;?/g, "");
        html = html.replace(/<(p|li)\b([^>]*?)style=\x22/g, '<$1$2style="line-height:' + pct + '%; ')
                   .replace(/<(p|li)\b(?![^>]*style=)/g, '<$1 style="line-height:' + pct + '%;"');
        replaceParas(r[0], r[1], html);
        edit.cursorPosition = Math.min(edit.length, at);
        panel = "";
        edit.forceActiveFocus();
    }
    function setHighlight(c) {
        var a = Math.min(edit.selectionStart, edit.selectionEnd);
        var b = Math.max(edit.selectionStart, edit.selectionEnd);
        panel = "";
        if (a === b) { status = "Select some text first, then pick a highlight."; return; }
        var t = edit.getText(0, edit.length);
        for (var e = b; e > a; ) {          // one paragraph at a time, from the end
            var s = Math.max(a, t.lastIndexOf("\u2029", e - 1) + 1);
            if (e > s) {
                var frag = inlineOf(s, e).replace(/background-color:[^;\x22]*;?/g, "");
                if (c !== "") frag = frag.replace(/<span style=\x22/g, '<span style="background-color:' + c + ';');
                replaceRange(s, e, '<span style="white-space:pre-wrap;' + (c === "" ? "" : "background-color:" + c + ";") + '">' + frag + "</span>");
            }
            e = s - 1;
        }
        edit.select(a, b);
        edit.forceActiveFocus();
    }
    function insertPicture() {
        pickFile(["--getopenfilename", home + "/Pictures", "*.png *.jpg *.jpeg *.gif|Pictures"], function (f) {
            var url = "file://" + f.split("/").map(encodeURIComponent).join("/");
            edit.insert(edit.cursorPosition, '<img src="' + url + '" width="320" />');
            win.modified = true;
            edit.forceActiveFocus();
        });
    }
    function insertDate() {
        var t = Qt.formatDateTime(new Date(), "dddd, MMMM d, yyyy  " + Theme.timeFormat);
        edit.insert(edit.cursorPosition, t.replace(/&/g, "&amp;").replace(/</g, "&lt;"));
        edit.forceActiveFocus();
    }
    function zoomBy(d) { zoom = Math.max(0.5, Math.min(3, Math.round((zoom + d) * 10) / 10)); }
    function updateCounts() {
        var t = edit.getText(0, edit.length);
        chars = t.replace(/\s/g, "").length;
        var w = t.trim().split(/\s+/);
        words = t.trim() === "" ? 0 : w.length;
    }

    // ---- find and replace ----
    function plain() { return edit.getText(0, edit.length); }
    function findNext(back) {
        var q = findField.text;
        if (q === "") return false;
        var t = plain().toLowerCase();
        var ql = q.toLowerCase();
        var from = back ? Math.min(edit.selectionStart, edit.selectionEnd) - 1 : Math.max(edit.selectionStart, edit.selectionEnd);
        var i = back ? (from < 0 ? -1 : t.lastIndexOf(ql, from)) : t.indexOf(ql, from);
        if (i < 0) i = back ? t.lastIndexOf(ql) : t.indexOf(ql);     // wrap around
        if (i < 0) { status = "No matches for \"" + q + "\""; return false; }
        edit.select(i, i + q.length);
        status = "";
        return true;
    }
    // plain text in place of a..b, in the same style as what it replaces
    function putText(a, b, text) {
        edit.select(a, b);
        edit.cursorSelection.text = text;
        edit.cursorPosition = a + text.length;
    }
    function replaceOne() {
        var q = findField.text;
        var a = Math.min(edit.selectionStart, edit.selectionEnd);
        var b = Math.max(edit.selectionStart, edit.selectionEnd);
        if (q !== "" && edit.getText(a, b).toLowerCase() === q.toLowerCase()) {
            putText(a, b, replaceField.text);
            win.modified = true;
        }
        findNext(false);
    }
    function replaceAll() {
        var q = findField.text;
        if (q === "") return;
        var t = plain().toLowerCase();
        var ql = q.toLowerCase();
        var hits = [];
        for (var i = t.indexOf(ql); i >= 0; i = t.indexOf(ql, i + ql.length)) hits.push(i);
        for (var k = hits.length - 1; k >= 0; k--) putText(hits[k], hits[k] + q.length, replaceField.text);
        if (hits.length > 0) win.modified = true;
        status = hits.length === 0 ? "No matches for \"" + q + "\"" : "Replaced " + hits.length + (hits.length === 1 ? " time" : " times");
    }

    // ---- printing ----
    function openPrint() {
        call(["printers"], "", function (r) {
            win.printers = Array.isArray(r) ? r : [];
            win.printer = "";
            for (var i = 0; i < win.printers.length; i++)
                if (win.printers[i].default || win.printer === "") win.printer = win.printers[i].name;
            win.copies = 1;
            win.panel = "print";
        });
    }
    function doPrint() {
        if (printer === "") return;
        status = "Printing…";
        call(["print", "-", printer, String(copies)], edit.text, function (r) {
            win.status = r && r.message ? r.message : "Couldn't print.";
            win.panel = "";
        });
    }

    // ---- keyboard shortcuts (the same ones WordPad uses) ----
    Shortcut { sequence: "Ctrl+N"; onActivated: win.newDoc() }
    Shortcut { sequence: "Ctrl+O"; onActivated: win.panel = "open" }
    Shortcut { sequence: "Ctrl+S"; onActivated: win.save() }
    Shortcut { sequence: "Ctrl+Shift+S"; onActivated: win.saveAs() }
    Shortcut { sequence: "F12"; onActivated: win.saveAs() }
    Shortcut { sequence: "Ctrl+P"; onActivated: win.openPrint() }
    Shortcut { sequence: "Ctrl+F"; onActivated: { win.panel = "find"; findField.focusInput(); } }
    Shortcut { sequence: "Ctrl+H"; onActivated: { win.panel = "find"; replaceField.focusInput(); } }
    Shortcut { sequence: "F3"; onActivated: win.findNext(false) }
    Shortcut { sequence: "Shift+F3"; onActivated: win.findNext(true) }
    Shortcut { sequence: "Ctrl+B"; onActivated: win.toggle("b") }
    Shortcut { sequence: "Ctrl+I"; onActivated: win.toggle("i") }
    Shortcut { sequence: "Ctrl+U"; onActivated: win.toggle("u") }
    Shortcut { sequence: "Ctrl+L"; onActivated: win.setAlign(Text.AlignLeft) }
    Shortcut { sequence: "Ctrl+E"; onActivated: win.setAlign(Text.AlignHCenter) }
    Shortcut { sequence: "Ctrl+R"; onActivated: win.setAlign(Text.AlignRight) }
    Shortcut { sequence: "Ctrl+J"; onActivated: win.setAlign(Text.AlignJustify) }
    Shortcut { sequence: "Ctrl+Y"; onActivated: edit.redo() }
    Shortcut { sequence: "Ctrl+="; onActivated: win.zoomBy(0.1) }
    Shortcut { sequence: "Ctrl++"; onActivated: win.zoomBy(0.1) }
    Shortcut { sequence: "Ctrl+-"; onActivated: win.zoomBy(-0.1) }
    Shortcut { sequence: "Ctrl+0"; onActivated: win.zoom = 1 }
    Shortcut { sequence: "F5"; onActivated: win.insertDate() }
    Shortcut { sequence: "Escape"; onActivated: { win.panel = ""; win.pending = null; edit.forceActiveFocus(); } }

    // ═══════════════════════════════ layout ═══════════════════════════════
    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ── toolbar ──
        Glass {
            Layout.fillWidth: true
            Layout.margins: 10
            Layout.bottomMargin: 0
            implicitHeight: 58
            radius: 16
            strong: true

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 2

                Image {
                    source: "file:///usr/share/icons/hicolor/scalable/apps/facet-write.svg"
                    sourceSize: Qt.size(56, 56)
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    Layout.rightMargin: 8
                }
                Tool { facet: "doc-new"; tip: "New (Ctrl+N)"; onClicked: win.newDoc() }
                Tool { facet: "folder"; tip: "Open (Ctrl+O)"; active: win.panel === "open"; onClicked: win.panel = win.panel === "open" ? "" : "open" }
                Tool { facet: "save"; tip: "Save (Ctrl+S)"; onClicked: win.save() }
                Sep {}
                Tool { facet: "undo"; tip: "Undo (Ctrl+Z)"; onClicked: edit.undo() }
                Tool { facet: "redo"; tip: "Redo (Ctrl+Y)"; onClicked: edit.redo() }
                Sep {}
                Pick {
                    Layout.preferredWidth: 170
                    label: win.curFamily
                    labelFont: win.curFamily
                    active: win.panel === "font"
                    onClicked: win.panel = win.panel === "font" ? "" : "font"
                }
                Pick {
                    Layout.preferredWidth: 64
                    label: String(Math.round(win.curSize * 10) / 10)
                    active: win.panel === "size"
                    onClicked: win.panel = win.panel === "size" ? "" : "size"
                }
                Sep {}
                Tool { letter: "B"; bold: true; tip: "Bold (Ctrl+B)"; active: win.isBold; onClicked: win.toggle("b") }
                Tool { letter: "I"; italic: true; tip: "Italic (Ctrl+I)"; active: win.isItalic; onClicked: win.toggle("i") }
                Tool { letter: "U"; underline: true; tip: "Underline (Ctrl+U)"; active: win.isUnderline; onClicked: win.toggle("u") }
                Tool { letter: "S"; strike: true; tip: "Strikethrough"; active: win.isStrike; onClicked: win.toggle("s") }
                Tool { facet: "text-color"; tip: "Text colour"; active: win.panel === "color"; onClicked: win.panel = win.panel === "color" ? "" : "color" }
                Tool { facet: "highlight"; tip: "Highlight"; active: win.panel === "highlight"; onClicked: win.panel = win.panel === "highlight" ? "" : "highlight" }
                Sep {}
                Tool { facet: "align-left"; tip: "Left (Ctrl+L)"; active: win.curAlign === Text.AlignLeft; onClicked: win.setAlign(Text.AlignLeft) }
                Tool { facet: "align-center"; tip: "Centre (Ctrl+E)"; active: win.curAlign === Text.AlignHCenter; onClicked: win.setAlign(Text.AlignHCenter) }
                Tool { facet: "align-right"; tip: "Right (Ctrl+R)"; active: win.curAlign === Text.AlignRight; onClicked: win.setAlign(Text.AlignRight) }
                Tool { facet: "align-justify"; tip: "Justify (Ctrl+J)"; active: win.curAlign === Text.AlignJustify; onClicked: win.setAlign(Text.AlignJustify) }
                Sep {}
                Tool { facet: "list-bullet"; tip: "Bullets"; onClicked: win.toggleList("ul") }
                Tool { facet: "list-number"; tip: "Numbering"; onClicked: win.toggleList("ol") }
                Tool { facet: "line-spacing"; tip: "Line spacing"; active: win.panel === "spacing"; onClicked: win.panel = win.panel === "spacing" ? "" : "spacing" }
                Sep {}
                Tool { facet: "photo"; tip: "Insert picture"; onClicked: win.insertPicture() }
                Tool { facet: "clock"; tip: "Insert date and time (F5)"; onClicked: win.insertDate() }
                Item { Layout.fillWidth: true }
                Tool { facet: "find-replace"; tip: "Find and replace (Ctrl+F)"; active: win.panel === "find"; onClicked: { win.panel = win.panel === "find" ? "" : "find"; if (win.panel === "find") findField.focusInput(); } }
                Tool { facet: "print"; tip: "Print (Ctrl+P)"; active: win.panel === "print"; onClicked: win.panel === "print" ? win.panel = "" : win.openPrint() }
            }
        }

        // ── the page ──
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Flickable {
                id: flick
                anchors.fill: parent
                anchors.topMargin: 10
                clip: true
                contentWidth: Math.max(width, page.width * win.zoom + 80)
                contentHeight: page.height * win.zoom + 60
                boundsBehavior: Flickable.StopAtBounds
                // keep the cursor in view while typing
                function follow(r) {
                    var top = (r.y + 72) * win.zoom + 20;
                    var bottom = top + r.height * win.zoom + 40;
                    if (top < contentY) contentY = Math.max(0, top - 40);
                    else if (bottom > contentY + height) contentY = Math.min(contentHeight - height, bottom - height + 40);
                }

                Item {
                    width: flick.contentWidth
                    height: flick.contentHeight

                    Rectangle {
                        id: page
                        // US Letter at 96 dpi: 8.5 in wide, 1 in margins
                        width: 816
                        height: Math.max(1056, edit.contentHeight + 192)
                        x: (parent.width - width * win.zoom) / 2
                        y: 20
                        transformOrigin: Item.TopLeft
                        scale: win.zoom
                        color: "#ffffff"
                        radius: 4
                        border.width: 1
                        border.color: Theme.over(0.25)

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.IBeamCursor
                            onClicked: { edit.forceActiveFocus(); edit.cursorPosition = edit.length; }
                        }

                        TextEdit {
                            id: edit
                            x: 96
                            y: 96
                            width: page.width - 192
                            textFormat: TextEdit.RichText
                            wrapMode: TextEdit.Wrap
                            color: "#1a1a1a"
                            selectionColor: "#9db8ff"
                            selectedTextColor: "#0a0d17"
                            selectByMouse: true
                            persistentSelection: true
                            font.family: "Noto Sans"
                            font.pointSize: 11
                            onTextChanged: { if (!win.loading) { win.modified = true; win.rev++; } countLater.restart(); }
                            onCursorPositionChanged: win.syncState()
                            onSelectionStartChanged: win.syncState()
                            onCursorRectangleChanged: flick.follow(cursorRectangle)
                            onLinkActivated: link => { if (/^(https?|mailto):/i.test(link)) Quickshell.execDetached(["xdg-open", link]); }
                        }
                    }
                }
            }
            Timer { id: countLater; interval: 400; onTriggered: win.updateCounts() }

            // ── panels that drop down under the toolbar ──
            Glass {
                id: drop
                visible: win.panel !== ""
                revealed: visible
                revealOrigin: Item.Top
                strong: true
                radius: 16
                anchors.top: parent.top
                anchors.topMargin: 8
                anchors.horizontalCenter: parent.horizontalCenter
                width: win.panel === "find" ? 640 : (win.panel === "open" || win.panel === "recover" || win.panel === "unsaved" ? 620 : 440)
                height: dropBody.implicitHeight + 32
                z: 5

                ColumnLayout {
                    id: dropBody
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 16
                    spacing: 10

                    // Open: recent files + browse
                    ColumnLayout {
                        visible: win.panel === "open"
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: "Open"; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                        Text {
                            visible: win.recent.length === 0
                            text: "Nothing opened yet."
                            color: Theme.dim; font.family: Theme.font; font.pixelSize: 15
                        }
                        Repeater {
                            model: win.recent
                            delegate: Rectangle {
                                required property string modelData
                                Layout.fillWidth: true
                                implicitHeight: 40
                                radius: Theme.cornerR(10, 3)
                                color: rm.containsMouse ? Theme.hover : "transparent"
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10
                                    Icon { facet: "write"; size: 18; tint: Theme.dim }
                                    Text {
                                        text: modelData.substring(modelData.lastIndexOf("/") + 1)
                                        color: Theme.text; font.family: Theme.font; font.pixelSize: 16
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.substring(0, modelData.lastIndexOf("/")).replace(win.home, "~")
                                        color: Theme.faint; font.family: Theme.font; font.pixelSize: 14
                                        elide: Text.ElideMiddle
                                    }
                                }
                                MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.openFile(modelData) }
                            }
                        }
                        RowLayout {
                            Layout.topMargin: 6
                            FButton { text: "Browse…"; primary: true; onClicked: win.browseOpen() }
                            FButton { text: "Save as…"; onClicked: { win.panel = ""; win.saveAs(); } }
                        }
                    }

                    // Font list, each name shown in its own typeface
                    ColumnLayout {
                        visible: win.panel === "font"
                        Layout.fillWidth: true
                        spacing: 6
                        Text { text: "Font"; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                        ListView {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 360
                            clip: true
                            model: win.fonts
                            delegate: Rectangle {
                                required property string modelData
                                width: ListView.view.width
                                height: 36
                                radius: Theme.cornerR(9, 3)
                                color: win.curFamily === modelData ? Theme.acc(0.22) : (fm.containsMouse ? Theme.hover : "transparent")
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: 12
                                    text: modelData
                                    color: Theme.text
                                    font.family: modelData
                                    font.pixelSize: 17
                                }
                                MouseArea { id: fm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { win.panel = ""; win.setFamily(modelData); } }
                            }
                        }
                    }

                    // Sizes
                    ColumnLayout {
                        visible: win.panel === "size"
                        Layout.fillWidth: true
                        spacing: 8
                        Text { text: "Size"; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: win.sizes
                                delegate: FButton {
                                    required property var modelData
                                    text: String(modelData)
                                    primary: Math.round(win.curSize) === modelData
                                    onClicked: { win.panel = ""; win.setSize(modelData); }
                                }
                            }
                        }
                    }

                    // Find and replace
                    ColumnLayout {
                        visible: win.panel === "find"
                        Layout.fillWidth: true
                        spacing: 8
                        RowLayout {
                            spacing: 8
                            WriteField { id: findField; Layout.fillWidth: true; placeholder: "Find"; onAccepted: win.findNext(false) }
                            FButton { text: "Previous"; onClicked: win.findNext(true) }
                            FButton { text: "Next"; primary: true; onClicked: win.findNext(false) }
                        }
                        RowLayout {
                            spacing: 8
                            WriteField { id: replaceField; Layout.fillWidth: true; placeholder: "Replace with"; onAccepted: win.replaceOne() }
                            FButton { text: "Replace"; onClicked: win.replaceOne() }
                            FButton { text: "Replace all"; onClicked: win.replaceAll() }
                        }
                    }

                    // Text colour / highlight swatches
                    ColumnLayout {
                        visible: win.panel === "color" || win.panel === "highlight"
                        Layout.fillWidth: true
                        spacing: 10
                        Text {
                            text: win.panel === "color" ? "Text colour" : "Highlight"
                            color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 8
                            Repeater {
                                model: win.panel === "color" ? win.swatches : win.marks
                                delegate: Rectangle {
                                    required property string modelData
                                    width: 34
                                    height: 34
                                    radius: Theme.cornerR(9, 3)
                                    color: modelData
                                    border.width: sw.containsMouse ? 2 : 1
                                    border.color: sw.containsMouse ? Theme.accent : Theme.over(0.3)
                                    MouseArea {
                                        id: sw
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.panel === "color" ? win.setColor(modelData) : win.setHighlight(modelData)
                                    }
                                }
                            }
                        }
                        FButton {
                            visible: win.panel === "highlight"
                            text: "No highlight"
                            onClicked: win.setHighlight("")
                        }
                    }

                    // Line spacing
                    ColumnLayout {
                        visible: win.panel === "spacing"
                        Layout.fillWidth: true
                        spacing: 8
                        Text { text: "Line spacing"; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                        RowLayout {
                            spacing: 8
                            Repeater {
                                model: [{ l: "1.0", v: 100 }, { l: "1.15", v: 115 }, { l: "1.5", v: 150 }, { l: "2.0", v: 200 }]
                                delegate: FButton {
                                    required property var modelData
                                    text: modelData.l
                                    onClicked: win.setSpacing(modelData.v)
                                }
                            }
                        }
                    }

                    // Print
                    ColumnLayout {
                        visible: win.panel === "print"
                        Layout.fillWidth: true
                        spacing: 8
                        Text { text: "Print"; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                        Text {
                            visible: win.printers.length === 0
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: "No printer is set up yet. Add one in Settings > Devices > Printers, then come back here."
                            color: Theme.dim; font.family: Theme.font; font.pixelSize: 15
                        }
                        Repeater {
                            model: win.printers
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: 38
                                radius: Theme.cornerR(10, 3)
                                color: win.printer === modelData.name ? Theme.acc(0.22) : (pm.containsMouse ? Theme.hover : "transparent")
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: 12
                                    textFormat: Text.PlainText
                                    text: modelData.name + (modelData.default ? "  (default)" : "")
                                    color: Theme.text; font.family: Theme.font; font.pixelSize: 16
                                }
                                MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; onClicked: win.printer = modelData.name }
                            }
                        }
                        RowLayout {
                            visible: win.printers.length > 0
                            spacing: 8
                            Text { text: "Copies"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 15 }
                            FButton { text: "−"; onClicked: win.copies = Math.max(1, win.copies - 1) }
                            Text { text: win.copies; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                            FButton { text: "+"; onClicked: win.copies = Math.min(99, win.copies + 1) }
                            Item { Layout.fillWidth: true }
                            FButton { text: "Print"; primary: true; onClicked: win.doPrint() }
                        }
                    }

                    // Recover after a crash
                    ColumnLayout {
                        visible: win.panel === "recover"
                        Layout.fillWidth: true
                        spacing: 8
                        Text { text: "Recover your unsaved work?"; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: win.recovery ? "Alloy Write kept a copy of " + (win.recovery.path ? win.recovery.path.substring(win.recovery.path.lastIndexOf("/") + 1) : "an untitled document")
                                  + " from " + Qt.formatDateTime(new Date(win.recovery.time * 1000), "ddd " + Theme.timeFormat) + " that wasn't saved." : ""
                            color: Theme.dim; font.family: Theme.font; font.pixelSize: 15
                        }
                        RowLayout {
                            spacing: 8
                            FButton {
                                text: "Recover"
                                primary: true
                                onClicked: win.guard(win.recover)
                            }
                            FButton { text: "Discard"; onClicked: { win.panel = ""; win.call(["autosave", "clear", win.recovery.file], "", win.checkRecovery); } }
                        }
                    }

                    // Unsaved changes, and something else is about to take their place
                    ColumnLayout {
                        visible: win.panel === "unsaved"
                        Layout.fillWidth: true
                        spacing: 8
                        Text { text: "Save your changes first?"; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            textFormat: Text.PlainText
                            text: (win.path === "" ? "This document" : win.fileName) + " has changes that aren't saved yet."
                            color: Theme.dim; font.family: Theme.font; font.pixelSize: 15
                        }
                        RowLayout {
                            spacing: 8
                            FButton { text: "Save"; primary: true; onClicked: { var next = win.pending; win.save(function () { win.pending = next; win.goOn(); }); } }
                            FButton { text: "Don't save"; onClicked: win.goOn() }
                            FButton { text: "Cancel"; onClicked: { win.pending = null; win.panel = ""; } }
                        }
                    }
                }
            }
        }

        // ── status bar ──
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 14
            Layout.preferredHeight: 34
            spacing: 14
            Text {
                text: win.words + (win.words === 1 ? " word" : " words") + "  ·  " + win.chars + " characters"
                color: Theme.dim; font.family: Theme.font; font.pixelSize: 14
            }
            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: win.status
                color: Theme.text; font.family: Theme.font; font.pixelSize: 14
                elide: Text.ElideRight
            }
            Text {
                text: win.path === "" ? "Not saved yet" : win.path.replace(win.home, "~")
                color: Theme.faint; font.family: Theme.font; font.pixelSize: 14
                elide: Text.ElideMiddle
                Layout.maximumWidth: 420
            }
            IconButton { implicitWidth: 28; implicitHeight: 28; facet: "zoom-out"; iconSize: 14; tint: Theme.text; onClicked: win.zoomBy(-0.1) }
            Text {
                text: Math.round(win.zoom * 100) + "%"
                color: Theme.text; font.family: Theme.font; font.pixelSize: 14
                Layout.preferredWidth: 40
                horizontalAlignment: Text.AlignHCenter
                MouseArea { anchors.fill: parent; onClicked: win.zoom = 1 }
            }
            IconButton { implicitWidth: 28; implicitHeight: 28; facet: "zoom-in"; iconSize: 14; tint: Theme.text; onClicked: win.zoomBy(0.1) }
        }
    }

    // smoke test: report what the app ended up showing
    Timer {
        running: Quickshell.env("FACET_WRITE_TEST") === "1"
        interval: 5000
        onTriggered: console.info("FACET-WRITE loaded=" + (win.path !== "") + " words=" + win.words + " fonts=" + win.fonts.length
                                  + " len=" + edit.length + " bold=" + edit.getFormattedText(0, edit.length).indexOf("font-weight:700") + " ")
    }
}
