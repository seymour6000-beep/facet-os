.pragma library
.import QtQuick.LocalStorage as Sql

// Alloy Browser's own data: bookmarks, history, top sites, settings, the open
// tabs and the list of saved sign-ins (sites and user names only; the
// passwords themselves are in the keyring, see browser.py). The same database
// file is written by browser.py when bringing things over from Chrome.

var _db = null;
var SCHEMA = [
    "CREATE TABLE IF NOT EXISTS bookmarks(id INTEGER PRIMARY KEY, parent INTEGER, folder INTEGER, title TEXT, url TEXT, pos REAL, source TEXT)",
    "CREATE TABLE IF NOT EXISTS history(url TEXT PRIMARY KEY, title TEXT, visits INTEGER, typed INTEGER, last INTEGER)",
    "CREATE INDEX IF NOT EXISTS history_last ON history(last)",
    "CREATE TABLE IF NOT EXISTS logins(id INTEGER PRIMARY KEY, origin TEXT, host TEXT, username TEXT, updated INTEGER, UNIQUE(origin, username))",
    "CREATE TABLE IF NOT EXISTS never(host TEXT PRIMARY KEY)",
    "CREATE TABLE IF NOT EXISTS settings(key TEXT PRIMARY KEY, value TEXT)",
    "CREATE TABLE IF NOT EXISTS engines(keyword TEXT PRIMARY KEY, name TEXT, url TEXT)",
    "CREATE TABLE IF NOT EXISTS topsites(url TEXT PRIMARY KEY, title TEXT, rank INTEGER)",
    "CREATE TABLE IF NOT EXISTS session(pos INTEGER, url TEXT, title TEXT, pinned INTEGER)",
    "CREATE TABLE IF NOT EXISTS downloads(id INTEGER PRIMARY KEY, url TEXT, path TEXT, name TEXT, time INTEGER, state TEXT, size INTEGER)"
];

var GOOGLE = { keyword: "google.com", name: "Google", url: "https://www.google.com/search?q=%s" };
var DEFAULT_ENGINES = [
    GOOGLE,
    { keyword: "duckduckgo.com", name: "DuckDuckGo", url: "https://duckduckgo.com/?q=%s" },
    { keyword: "bing.com", name: "Bing", url: "https://www.bing.com/search?q=%s" },
    { keyword: "youtube.com", name: "YouTube", url: "https://www.youtube.com/results?search_query=%s" }
];

function db() {
    if (_db) return _db;
    _db = Sql.LocalStorage.openDatabaseSync("VertexBrowser", "1", "Alloy Browser", 100000000);
    _db.transaction(function (tx) {
        for (var i = 0; i < SCHEMA.length; i++) tx.executeSql(SCHEMA[i]);
        var roots = [[1, "Bookmarks bar"], [2, "Other bookmarks"], [3, "Mobile bookmarks"]];
        for (var j = 0; j < roots.length; j++)
            tx.executeSql("INSERT OR IGNORE INTO bookmarks(id, parent, folder, title, url, pos, source) VALUES(?, 0, 1, ?, '', ?, 'vertex')",
                          [roots[j][0], roots[j][1], roots[j][0]]);
    });
    return _db;
}

function q(sql, args) {
    var out = [];
    db().readTransaction(function (tx) {
        var r = tx.executeSql(sql, args || []);
        for (var i = 0; i < r.rows.length; i++) out.push(r.rows.item(i));
    });
    return out;
}

function x(sql, args) {
    var id = 0;
    db().transaction(function (tx) { var r = tx.executeSql(sql, args || []); id = r.insertId; });
    return id;
}

// ---- settings
function setting(key, fallback) {
    var r = q("SELECT value FROM settings WHERE key = ?", [key]);
    if (!r.length) return fallback;
    try { return JSON.parse(r[0].value); } catch (e) { return fallback; }
}
function setSetting(key, value) { x("INSERT OR REPLACE INTO settings(key, value) VALUES(?, ?)", [key, JSON.stringify(value)]); }

function engines() {
    var list = q("SELECT keyword, name, url FROM engines ORDER BY name");
    var seen = {};
    for (var i = 0; i < list.length; i++) seen[list[i].url] = true;
    for (var j = 0; j < DEFAULT_ENGINES.length; j++) if (!seen[DEFAULT_ENGINES[j].url]) list.push(DEFAULT_ENGINES[j]);
    return list;
}
function engine() { return setting("engine", GOOGLE) || GOOGLE; }

// ---- history
function hostOf(url) {
    // without "user:password@", or https://bank.com@evil.com would read as bank.com
    var m = /^[a-z]+:\/\/(?:[^\/?#]*@)?([^\/?#]+)/i.exec(url || "");
    return m ? m[1].toLowerCase() : "";
}
function addVisit(url, title, typed) {
    if (!/^https?:/.test(url)) return;
    x("INSERT INTO history(url, title, visits, typed, last) VALUES(?, ?, 1, ?, ?) " +
      "ON CONFLICT(url) DO UPDATE SET visits = visits + 1, typed = typed + excluded.typed, last = excluded.last, " +
      "title = CASE WHEN excluded.title != '' THEN excluded.title ELSE title END",
      [url, title || "", typed ? 1 : 0, Date.now()]);
}
function setTitle(url, title) { if (title) x("UPDATE history SET title = ? WHERE url = ?", [title, url]); }
function historyList(text, limit) {
    if (text) {
        var like = "%" + text + "%";
        return q("SELECT url, title, last FROM history WHERE url LIKE ? OR title LIKE ? ORDER BY last DESC LIMIT ?", [like, like, limit || 300]);
    }
    return q("SELECT url, title, last FROM history ORDER BY last DESC LIMIT ?", [limit || 300]);
}
function deleteHistory(url) { x("DELETE FROM history WHERE url = ?", [url]); }
function clearHistory() { x("DELETE FROM history"); x("DELETE FROM topsites"); }

function topSites(n) {
    var list = q("SELECT url, title FROM topsites ORDER BY rank LIMIT ?", [n]);
    if (list.length >= n) return list;
    var seen = {};
    for (var i = 0; i < list.length; i++) seen[hostOf(list[i].url)] = true;
    var more = q("SELECT url, title, visits FROM history ORDER BY visits DESC LIMIT 200");
    for (var j = 0; j < more.length && list.length < n; j++) {
        var h = hostOf(more[j].url);
        if (seen[h]) continue;
        seen[h] = true;
        list.push({ url: more[j].url, title: more[j].title });
    }
    return list;
}

// Address bar suggestions: bookmarks and history that match what's typed.
function suggest(text, n) {
    if (!text) return [];
    var like = "%" + text + "%";
    var start = text + "%";
    var hist = q("SELECT url, title, visits, typed FROM history WHERE url LIKE ? OR title LIKE ? " +
                 "ORDER BY (url LIKE ? OR url LIKE ? OR url LIKE ?) DESC, typed DESC, visits DESC LIMIT ?",
                 [like, like, "http://" + start, "https://" + start, "https://www." + start, n * 2]);
    var bms = q("SELECT url, title FROM bookmarks WHERE folder = 0 AND (url LIKE ? OR title LIKE ?) LIMIT ?", [like, like, n]);
    var out = [], seen = {};
    for (var i = 0; i < bms.length && out.length < n; i++) {
        seen[bms[i].url] = true;
        out.push({ kind: "bookmark", url: bms[i].url, title: bms[i].title });
    }
    for (var j = 0; j < hist.length && out.length < n; j++) {
        if (seen[hist[j].url]) continue;
        seen[hist[j].url] = true;
        out.push({ kind: "history", url: hist[j].url, title: hist[j].title });
    }
    return out;
}

// ---- bookmarks
function children(parent) {
    return q("SELECT id, parent, folder, title, url FROM bookmarks WHERE parent = ? ORDER BY pos, id", [parent]);
}
function bookmarkFor(url) {
    var r = q("SELECT id, parent, title FROM bookmarks WHERE folder = 0 AND url = ? LIMIT 1", [url]);
    return r.length ? r[0] : null;
}
function addBookmark(url, title, parent, folder) {
    var p = parent || 1;
    var r = q("SELECT COALESCE(MAX(pos), 0) + 1 AS n FROM bookmarks WHERE parent = ?", [p]);
    return x("INSERT INTO bookmarks(parent, folder, title, url, pos, source) VALUES(?, ?, ?, ?, ?, 'vertex')",
             [p, folder ? 1 : 0, title || url, folder ? "" : url, r[0].n]);
}
function removeBookmark(id) {
    if (id <= 3) return;
    var kids = children(id);
    for (var i = 0; i < kids.length; i++) removeBookmark(kids[i].id);
    x("DELETE FROM bookmarks WHERE id = ?", [id]);
}
function renameBookmark(id, title, url) {
    if (url !== undefined) x("UPDATE bookmarks SET title = ?, url = ? WHERE id = ?", [title, url, id]);
    else x("UPDATE bookmarks SET title = ? WHERE id = ?", [title, id]);
}
// Is folder `id` the folder `root`, or somewhere inside it?
function isInside(id, root) {
    for (var n = 0; id && n < 100; n++) {
        if (id === root) return true;
        var r = q("SELECT parent FROM bookmarks WHERE id = ?", [id]);
        id = r.length ? r[0].parent : 0;
    }
    return false;
}
function moveBookmark(id, parent) {
    if (isInside(parent, id)) return;        // a folder can't go inside itself: it would vanish
    var r = q("SELECT COALESCE(MAX(pos), 0) + 1 AS n FROM bookmarks WHERE parent = ?", [parent]);
    x("UPDATE bookmarks SET parent = ?, pos = ? WHERE id = ?", [parent, r[0].n, id]);
}
function folders() {
    var out = [];
    function walk(parent, depth) {
        var kids = q("SELECT id, title FROM bookmarks WHERE parent = ? AND folder = 1 ORDER BY pos, id", [parent]);
        for (var i = 0; i < kids.length; i++) {
            out.push({ id: kids[i].id, title: kids[i].title, depth: depth });
            walk(kids[i].id, depth + 1);
        }
    }
    walk(0, 0);
    return out;
}
function searchBookmarks(text) {
    var like = "%" + text + "%";
    return q("SELECT id, parent, folder, title, url FROM bookmarks WHERE folder = 0 AND (title LIKE ? OR url LIKE ?) ORDER BY title LIMIT 300", [like, like]);
}

// ---- saved sign-ins (no passwords here)
function loginsFor(url) {
    var h = hostOf(url);
    if (!h) return [];
    var m = /^[a-z]+:\/\/[^\/?#]+/i.exec(url);
    var origin = m ? m[0].toLowerCase() : "";
    // exact site first; the same site without "www." or with "accounts." etc. too
    var bare = h.replace(/^www\./, "");
    // a password saved on a secure page is never offered on an insecure one
    return q("SELECT id, origin, host, username FROM logins WHERE (origin = ? OR host = ? OR host = ? OR host LIKE ?) " +
             "AND (? = 1 OR origin NOT LIKE 'https:%') ORDER BY (origin = ?) DESC, updated DESC",
             [origin, h, bare, "%." + bare, /^https:/i.test(url) ? 1 : 0, origin]);
}
function allLogins(text) {
    if (text) {
        var like = "%" + text + "%";
        return q("SELECT id, origin, host, username FROM logins WHERE host LIKE ? OR username LIKE ? ORDER BY host", [like, like]);
    }
    return q("SELECT id, origin, host, username FROM logins ORDER BY host");
}
function isNever(url) { return q("SELECT host FROM never WHERE host = ?", [hostOf(url)]).length > 0; }
function addNever(url) { x("INSERT OR IGNORE INTO never(host) VALUES(?)", [hostOf(url)]); }
function neverList() { return q("SELECT host FROM never ORDER BY host"); }
function removeNever(host) { x("DELETE FROM never WHERE host = ?", [host]); }

// ---- open tabs, to come back to them next time
function saveSession(tabs) {
    db().transaction(function (tx) {
        tx.executeSql("DELETE FROM session");
        for (var i = 0; i < tabs.length; i++)
            tx.executeSql("INSERT INTO session(pos, url, title, pinned) VALUES(?, ?, ?, ?)", [i, tabs[i].url, tabs[i].title, tabs[i].pinned ? 1 : 0]);
    });
}
function loadSession() { return q("SELECT url, title, pinned FROM session ORDER BY pos"); }

// ---- downloads
function addDownload(d) {
    return x("INSERT INTO downloads(url, path, name, time, state, size) VALUES(?, ?, ?, ?, ?, ?)",
             [d.url, d.path, d.name, Date.now(), d.state, d.size || 0]);
}
function updateDownload(id, state, size) { x("UPDATE downloads SET state = ?, size = ? WHERE id = ?", [state, size || 0, id]); }
// ones that were still going when the browser last closed
function endDownloads() { x("UPDATE downloads SET state = 'failed' WHERE state = 'progress'"); }
function downloads() { return q("SELECT * FROM downloads ORDER BY time DESC LIMIT 200"); }
function clearDownloads() { x("DELETE FROM downloads WHERE state != 'progress'"); }

// ---- what the address bar's text means
function looksLikeUrl(t) {
    if (/^[a-z][a-z0-9+.-]*:\/\//i.test(t) || /^(about|data|file|view-source):/i.test(t)) return true;
    if (/\s/.test(t)) return false;
    if (/^localhost(:\d+)?(\/|$)/i.test(t)) return true;
    if (/^\d{1,3}(\.\d{1,3}){3}(:\d+)?(\/|$)/.test(t)) return true;
    return /^[^\/?#]+\.[a-z]{2,}(:\d+)?([\/?#].*)?$/i.test(t);
}
function resolve(text) {
    var t = text.trim();
    if (t === "") return "";
    if (/^(vertex|alloy):\/\//i.test(t)) return t.toLowerCase().replace(/^alloy:/, "vertex:");       // shown as alloy:, kept as vertex: in saved tabs
    if (/^javascript:/i.test(t)) return "";        // never run code typed into the address bar
    if (looksLikeUrl(t)) return /^[a-z][a-z0-9+.-]*:/i.test(t) ? t : "https://" + t;
    return engine().url.replace("%s", encodeURIComponent(t));
}
function fileUrl(path) { return "file://" + path.split("/").map(encodeURIComponent).join("/"); }
function prettyUrl(url) {
    if (!url) return "";
    return url.replace(/^https:\/\//, "").replace(/^www\./, "").replace(/\/$/, "");
}
