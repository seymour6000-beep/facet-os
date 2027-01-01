.pragma library
// Pure helper functions for the Facet shell (no Quickshell objects here,
// so they can be unit-tested with Node).

// 4.0: what the system calls itself. From 4.0 on it's "Alloy 27 OS"; an older one (you can go
// back to it) keeps the name it had.
function osName(version) {
    var major = parseInt(String(version || ""), 10);
    return major < 4 ? "Alloy OS" : "Alloy 27 OS";
}
function osLabel(version) { return version ? osName(version) + " " + version : osName(""); }

// Score how well `query` matches `text` (higher is better, 0 = no match).
function score(text, query) {
    if (!text) return 0;
    var t = String(text).toLowerCase();
    var q = String(query).toLowerCase().trim();
    if (!q) return 1;
    if (t === q) return 1000;
    if (t.indexOf(q) === 0) return 800 - t.length;
    var words = t.split(/[\s\-_.]+/);
    for (var w = 0; w < words.length; w++)
        if (words[w].indexOf(q) === 0) return 600 - t.length;
    var at = t.indexOf(q);
    if (at >= 0) return 400 - at;
    // Letters in order ("gchr" -> "Google Chrome")
    var ti = 0, gaps = 0;
    for (var qi = 0; qi < q.length; qi++) {
        var c = q[qi];
        if (c === " ") continue;
        var found = t.indexOf(c, ti);
        if (found < 0) return 0;
        gaps += found - ti;
        ti = found + 1;
    }
    return Math.max(1, 200 - gaps * 5 - t.length);
}

// items: [{name, generic, keywords:[...], comment}], returns matching items sorted.
function rank(items, query) {
    var q = String(query || "").trim();
    var out = [];
    for (var i = 0; i < items.length; i++) {
        var it = items[i];
        if (!it || !it.name) continue;
        var s;
        if (!q) {
            s = 1;
        } else {
            s = score(it.name, q) * 3;
            s = Math.max(s, score(it.generic, q) * 2);
            var kw = it.keywords || [];
            for (var k = 0; k < kw.length; k++) s = Math.max(s, score(kw[k], q) * 2);
            if (q.length >= 3) s = Math.max(s, score(it.comment, q) > 300 ? 150 : 0);
        }
        if (s > 0) out.push({ item: it, s: s });
    }
    out.sort(function (a, b) {
        if (b.s !== a.s) return b.s - a.s;
        return a.item.name.toLowerCase() < b.item.name.toLowerCase() ? -1 : 1;
    });
    var seen = {};
    var res = [];
    for (var j = 0; j < out.length; j++) {
        var key = out[j].item.id || out[j].item.name;
        if (seen[key]) continue;
        seen[key] = true;
        res.push(out[j].item);
    }
    return res;
}

// Wi-Fi bars (0-4) from signal percentage.
function bars(signal) {
    var s = Number(signal) || 0;
    if (s >= 75) return 4;
    if (s >= 50) return 3;
    if (s >= 25) return 2;
    if (s > 0) return 1;
    return 0;
}

function wifiIcon(signal, connected) {
    if (!connected) return "network-wireless-offline-symbolic";
    return ["network-wireless-signal-none-symbolic", "network-wireless-signal-weak-symbolic",
            "network-wireless-signal-ok-symbolic", "network-wireless-signal-good-symbolic",
            "network-wireless-signal-excellent-symbolic"][bars(signal)];
}

function volumeIcon(volume, muted) {
    if (muted || volume <= 0.001) return "audio-volume-muted-symbolic";
    if (volume < 0.34) return "audio-volume-low-symbolic";
    if (volume < 0.67) return "audio-volume-medium-symbolic";
    return "audio-volume-high-symbolic";
}

// UPower reports 0-1 in some Quickshell versions and 0-100 in others.
function percent(value) {
    var v = Number(value) || 0;
    return Math.round(v <= 1 ? v * 100 : v);
}

function batteryIcon(pct, charging) {
    var level = Math.max(0, Math.min(100, Math.round(pct / 10) * 10));
    var name = "battery-" + (level === 100 ? "100" : ("00" + level).slice(-3));
    return name + (charging ? "-charging" : "") + "-symbolic";
}

// Parse JSON from a helper; never throws.
function parse(text, fallback) {
    try {
        var v = JSON.parse(String(text || "").trim() || "null");
        return v === null ? fallback : v;
    } catch (e) {
        return fallback;
    }
}

function webSearchUrl(query) {
    var q = String(query || "").trim();
    if (/^(https?:\/\/)?[a-z0-9-]+(\.[a-z0-9-]+)+(\/\S*)?$/i.test(q) && q.indexOf(" ") < 0)
        return /^https?:\/\//i.test(q) ? q : "https://" + q;
    var enc;
    try {
        enc = encodeURIComponent(q);
    } catch (e) {
        // Broken characters (e.g. half an emoji from a paste) would throw; drop them.
        enc = encodeURIComponent(q.replace(/[\uD800-\uDFFF]/g, ""));
    }
    return "https://www.google.com/search?q=" + enc;
}

function greeting(hour) {
    if (hour < 5) return "Good night";
    if (hour < 12) return "Good morning";
    if (hour < 18) return "Good afternoon";
    return "Good evening";
}

// 4.0: release notes (CHANGELOG markdown) as blocks for Alloy Updates:
//   { kind: "version" | "heading" | "bullet" | "sub" | "text", html }
// Only bold and plain text survive; everything else is escaped, so nothing in
// the notes can load a picture or a link.
function noteBlocks(md) {
    function html(s) {
        return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
                .replace(/\*\*(.+?)\*\*/g, "<b>$1</b>").replace(/`([^`]+)`/g, "$1");
    }
    var out = [], lines = String(md || "").split("\n");
    for (var i = 0; i < lines.length; i++) {
        var l = lines[i], m;
        if (l.trim() === "") continue;
        if ((m = l.match(/^#+\s+(.*)$/))) out.push({ kind: "version", html: html(m[1]) });
        else if ((m = l.match(/^\*\*([^*]+)\*\*$/))) out.push({ kind: "heading", html: html(m[1]) });
        else if ((m = l.match(/^[-*]\s+(.*)$/))) out.push({ kind: "bullet", html: html(m[1]) });
        else if ((m = l.match(/^\s+[-*]\s+(.*)$/))) out.push({ kind: "sub", html: html(m[1]) });
        else if (/^\s/.test(l) && out.length > 0) out[out.length - 1].html += " " + html(l.trim());
        else out.push({ kind: "text", html: html(l.trim()) });
    }
    return out;
}
