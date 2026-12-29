import QtQuick
import QtQuick.Window
import QtQuick.Shapes
import QtWebEngine
import "store.js" as Store

// An Alloy Browser window: the Alloy 2 frame (cut top-left corner, lit
// edges, flat window buttons) with the tabs in the title bar, the toolbar
// and bookmarks bar under it, and the pages below.
Window {
    id: bw

    property var browser
    property var profile
    property bool isPrivate: false
    property var tabs: []
    property int current: 0
    readonly property var tab: current >= 0 && current < tabs.length ? tabs[current] : null
    property var closedTabs: []
    property bool showBookmarks: Store.setting("bookmarksBar", true)
    property bool contentFullScreen: false
    property string hoverLink: ""
    property var findResult: null
    readonly property bool maxed: visibility === Window.Maximized || visibility === Window.FullScreen || Host.env("VERTEX_TEST_MAXED") === "1"
    readonly property real cornerCut: maxed || Theme.roundCorners || Theme.cutsFor(Theme.cornerStyle, 22)[0] === 0 ? 0 : 22
    property alias menu: menuItem
    property alias importer: importPanel
    property alias address: addr
    property alias extButton: extBtn

    width: 1600
    height: 980
    minimumWidth: 640
    minimumHeight: 420
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    title: (tab ? tab.title + " — " : "") + (isPrivate ? "Alloy Browser (private)" : "Alloy Browser")

    onClosing: browser.windowClosed(bw)
    onCurrentChanged: tabShown()
    function tabShown() {
        if (tab) tab.wake();
        if (contentFullScreen) leaveContentFullScreen();
        findBar.visible = false;
        signInCard.hide();
        saveCard.hide();
        Qt.callLater(contentFocus);
    }

    // ---------------------------------------------------------------- tabs
    Component { id: tabComp; Tab {} }

    function newTab(url, opts) {
        opts = opts || {};
        var t = tabComp.createObject(pages, { win: bw });
        var at = tabs.length;
        if (opts.after) {
            at = Math.max(pins(), tabs.indexOf(opts.after) + 1);       // (never in between pinned tabs)
            // links opened from a tab line up after the ones already opened from it
            while (at < tabs.length && tabs[at].openerOf === opts.after) at++;
            t.openerOf = opts.after;
        }
        var list = tabs.slice();
        list.splice(at, 0, t);
        tabs = list;
        if (opts.lazy) { t.lazyUrl = url; t.lazyTitle = opts.title || ""; }
        else if (url && url !== "vertex://newtab") t.load(url, opts.typed);
        if (opts.focus !== false || tabs.length === 1) current = at;
        else if (at <= current && tabs.length > 1) current = current + 1;
        sessionChanged();
        return t;
    }
    function closeTab(t) {
        var i = tabs.indexOf(t);
        if (i < 0) return;
        if (t.page !== "newtab" || t.everWeb) closedTabs = closedTabs.concat([{ url: t.url, at: i }]).slice(-25);
        var list = tabs.slice();
        list.splice(i, 1);
        if (list.length === 0) { tabs = list; close(); return; }
        dropQuestions(t);
        var before = current, next = current;
        if (i < current || (i === current && i === list.length)) next = current - 1;
        tabs = list;
        current = Math.max(0, Math.min(next, list.length - 1));
        if (i === before && current === before) tabShown();      // the next tab slid into the same place
        t.destroy();
        sessionChanged();
    }
    function reopenClosed() {
        if (!closedTabs.length) return;
        var c = closedTabs[closedTabs.length - 1];
        closedTabs = closedTabs.slice(0, -1);
        var t = newTab(c.url, { focus: true });
        moveTab(tabs.indexOf(t), Math.min(c.at, tabs.length - 1));
    }
    function pins() { return tabs.filter(t => t.pinned).length; }
    function moveTab(from, to) {
        // pinned tabs stay together at the start
        if (from >= 0 && from < tabs.length) to = tabs[from].pinned ? Math.min(to, pins() - 1) : Math.max(to, pins());
        if (from === to || from < 0 || to < 0 || to >= tabs.length) return;
        var cur = tab;
        var list = tabs.slice();
        var t = list.splice(from, 1)[0];
        list.splice(to, 0, t);
        tabs = list;
        current = tabs.indexOf(cur);
        sessionChanged();
    }
    function sortPinned() {
        var cur = tab;
        tabs = tabs.filter(t => t.pinned).concat(tabs.filter(t => !t.pinned));
        current = Math.max(0, tabs.indexOf(cur));
    }
    function openUrl(u) {
        if (!tab) newTab(u, { focus: true }); else tab.load(u);
    }
    function sessionChanged() { if (!isPrivate) browser.sessionChanged(); }
    function contentFocus() {
        if (tab && tab.page === "" && tab.view) tab.view.forceActiveFocus();
        else if (tab && tab.page === "newtab") addr.focusAndSelect();
        else pages.forceActiveFocus();
    }
    // in every window, and on the bookmarks page if it's open
    signal bookmarksChanged()
    onBookmarksChanged: { bookmarksBar.reload(); addr.refresh(); }
    function reloadBookmarks() {
        for (var i = 0; i < browser.windows.length; i++) browser.windows[i].bookmarksChanged();
        if (browser.windows.indexOf(bw) < 0) bookmarksChanged();
    }

    function adoptNewWindow(from, request) {
        var bg = request.destination === WebEngineNewWindowRequest.InNewBackgroundTab;
        var t = tabComp.createObject(pages, { win: bw });
        t.everWeb = true;
        t.page = "";
        var at = Math.max(pins(), tabs.indexOf(from) + 1);
        // several links opened from one page stay in the order you clicked them
        while (bg && at < tabs.length && tabs[at].openerOf === from) at++;
        t.openerOf = from;
        var list = tabs.slice();
        list.splice(at, 0, t);
        tabs = list;
        if (!bg) current = at; else if (at <= current) current++;
        request.openIn(t.view);
        sessionChanged();
    }

    // ---------------------------------------------------------------- full screen
    property bool wasMaximized: true         // what to go back to
    function enterFullScreen() {
        if (visibility === Window.FullScreen) return;
        wasMaximized = visibility === Window.Maximized;
        showFullScreen();
    }
    function exitFullScreen() {
        if (visibility !== Window.FullScreen) return;
        if (wasMaximized) showMaximized(); else showNormal();
    }
    function setContentFullScreen(on) {
        if (contentFullScreen === on) return;
        contentFullScreen = on;
        if (on) enterFullScreen(); else exitFullScreen();
    }
    function leaveContentFullScreen() {
        for (var i = 0; i < tabs.length; i++) if (tabs[i].view && tabs[i].view.isFullScreen) tabs[i].view.fullScreenCancelled();
        setContentFullScreen(false);
    }
    function toggleFullScreen() {
        if (contentFullScreen) leaveContentFullScreen();
        else if (visibility === Window.FullScreen) exitFullScreen();
        else enterFullScreen();
    }

    // ---------------------------------------------------------------- tooltips
    property var tipOwner: null
    function showTip(owner, text) {
        tipOwner = owner;
        tipText.text = text;
        tipTimer.restart();
    }
    function hideTip(owner) {
        if (owner === tipOwner) { tipOwner = null; tip.visible = false; tipTimer.stop(); }
    }
    Timer {
        id: tipTimer
        interval: 550
        onTriggered: {
            if (!bw.tipOwner) return;
            var p = bw.tipOwner.mapToItem(bw.contentItem, bw.tipOwner.width / 2, bw.tipOwner.height + 8);
            tip.x = Math.max(6, Math.min(p.x - tip.width / 2, bw.width - tip.width - 6));
            tip.y = p.y;
            tip.visible = true;
        }
    }

    // ---------------------------------------------------------------- menus
    function tabMenu(t, p) {
        menuItem.open([
            { text: "New tab to the right", icon: "tab-new", action: function () { var n = newTab("vertex://newtab", { focus: true }); moveTab(tabs.indexOf(n), tabs.indexOf(t) + 1); } },
            { sep: true },
            { text: "Reload", icon: "restart", on: t.page === "", action: function () { t.reload(); } },
            { text: "Duplicate", icon: "copy", action: function () { var n = newTab(t.url, { focus: true }); moveTab(tabs.indexOf(n), tabs.indexOf(t) + 1); } },
            { text: t.pinned ? "Unpin" : "Pin", icon: "pin", action: function () { t.pinned = !t.pinned; sortPinned(); sessionChanged(); } },
            { text: t.muted ? "Unmute site" : "Mute site", icon: t.muted ? "vol-2" : "vol-muted", on: !!t.view, action: function () { t.view.audioMuted = !t.view.audioMuted; } },
            { text: "Move to new window", icon: "window-new", on: tabs.length > 1, action: function () { var u = t.url; closeTab(t); browser.openWindow([u], isPrivate); } },
            { sep: true },
            { text: "Close", icon: "close", shortcut: "Ctrl+W", action: function () { closeTab(t); } },
            { text: "Close other tabs", on: tabs.length > 1, action: function () { var keep = t; tabs.slice().forEach(function (x) { if (x !== keep && !x.pinned) closeTab(x); }); } },
            { text: "Close tabs to the right", on: tabs.indexOf(t) < tabs.length - 1, action: function () { var i = tabs.indexOf(t); tabs.slice(i + 1).forEach(function (x) { closeTab(x); }); } },
            { text: "Reopen closed tab", icon: "undo", shortcut: "Ctrl+Shift+T", on: closedTabs.length > 0, action: reopenClosed }
        ], t.title, p.x, p.y);
    }
    function mainMenu() {
        var p = menuBtn.mapToItem(contentItem, menuBtn.width - 300, menuBtn.height + 6);
        var items = [
            { text: "New tab", icon: "tab-new", shortcut: "Ctrl+T", action: function () { newTab("vertex://newtab", { focus: true }); } },
            { text: "New window", icon: "window-new", shortcut: "Ctrl+N", action: function () { browser.openWindow([], false); } },
            { text: "New private window", icon: "private", shortcut: "Ctrl+Shift+N", action: function () { browser.openWindow([], true); } },
            { sep: true },
            { text: "History", icon: "history", shortcut: "Ctrl+H", action: function () { openPage("history"); } },
            { text: "Downloads", icon: "download", shortcut: "Ctrl+J", action: function () { openPage("downloads"); } },
            { text: "Bookmarks", icon: "star", sub: function () { return bookmarksSubmenu(); } },
            { text: "Passwords", icon: "key", action: function () { openPage("passwords"); } },
            { text: "Extensions", icon: "puzzle", action: function () { openPage("extensions"); } },
            { sep: true },
            { text: "Zoom", icon: "zoom-in", zoom: true },
            { sep: true },
            { text: "Find on page…", icon: "page-find", shortcut: "Ctrl+F", on: !!tab && tab.page === "", action: openFind },
            { text: "Save page as PDF", icon: "pdf", shortcut: "Ctrl+P", on: !!tab && tab.page === "", action: savePdf },
            { sep: true },
            { text: "Bring everything from Chrome", icon: "import", action: function () { importPanel.open(); } },
            { text: "Settings", icon: "settings", action: function () { openPage("settings"); } }
        ];
        menuItem.zoomValue = tab ? tab.zoom : 1;
        menuItem.open(items, isPrivate ? "Alloy Browser · private" : "Alloy Browser", p.x, p.y);
    }
    function bookmarksSubmenu() {
        var list = [
            { text: addr.bookmarked ? "Edit bookmark…" : "Bookmark this page", icon: "star", shortcut: "Ctrl+D", on: !!tab && tab.page === "", action: function () { bookmarkCurrent(addr); } },
            { text: "Show bookmarks bar", checked: showBookmarks, shortcut: "Ctrl+Shift+B", action: toggleBookmarksBar },
            { text: "Bookmark manager", icon: "bookmark", shortcut: "Ctrl+Shift+O", action: function () { openPage("bookmarks"); } },
            { sep: true }
        ];
        return list.concat(bookmarksBar.folderItems(1));
    }
    function siteMenu(anchor) {
        if (!tab) return;
        var p = anchor.mapToItem(contentItem, 0, anchor.height + 6);
        var host = Store.hostOf(tab.url);
        var logins = Store.loginsFor(tab.url);
        var items = [
            { text: tab.page !== "" ? "This is an Alloy Browser page" : tab.secure ? "Connection is secure" : "Connection is not secure", icon: tab.secure ? "lock" : "shield-warn", on: false },
            { sep: true },
            { text: "Copy address", icon: "copy", action: function () { Host.copy(tab.url); } }
        ];
        if (logins.length) items.push({ text: "Saved passwords (" + logins.length + ")", icon: "key", action: function () { offerSignIn(tab, true); } });
        if (tab.page === "") items.push({ text: "Reload without cache", icon: "restart", shortcut: "Ctrl+Shift+R", action: function () { tab.reload(true); } });
        menuItem.open(items, host || "Alloy Browser", p.x, p.y);
    }
    function pageMenu(t, req) {
        var p = t.mapToItem(contentItem, req.position.x, req.position.y);
        var items = [];
        var link = req.linkUrl.toString();
        var media = req.mediaUrl.toString();
        if (link !== "") {
            items.push({ text: "Open link in new tab", icon: "tab-new", action: function () { newTab(link, { focus: false, after: t }); } });
            items.push({ text: "Open link in new window", icon: "window-new", action: function () { browser.openWindow([link], isPrivate); } });
            items.push({ text: "Open link in private window", icon: "private", action: function () { browser.openWindow([link], true); } });
            items.push({ text: "Copy link", icon: "copy", action: function () { Host.copy(link); } });
            items.push({ text: "Save link as…", icon: "download", action: function () { t.view.triggerWebAction(WebEngineView.DownloadLinkToDisk); } });
            items.push({ sep: true });
        }
        if (media !== "" && req.mediaType === ContextMenuRequest.MediaTypeImage) {
            items.push({ text: "Open image in new tab", icon: "photo", action: function () { newTab(media, { focus: false, after: t }); } });
            items.push({ text: "Save image as…", icon: "download", action: function () { t.view.triggerWebAction(WebEngineView.DownloadImageToDisk); } });
            items.push({ text: "Copy image", icon: "copy", action: function () { t.view.triggerWebAction(WebEngineView.CopyImageToClipboard); } });
            items.push({ sep: true });
        }
        if (req.isContentEditable) {
            items.push({ text: "Undo", icon: "undo", shortcut: "Ctrl+Z", action: function () { t.view.triggerWebAction(WebEngineView.Undo); } });
            items.push({ text: "Cut", shortcut: "Ctrl+X", action: function () { t.view.triggerWebAction(WebEngineView.Cut); } });
            items.push({ text: "Copy", icon: "copy", shortcut: "Ctrl+C", on: req.selectedText !== "", action: function () { t.view.triggerWebAction(WebEngineView.Copy); } });
            items.push({ text: "Paste", shortcut: "Ctrl+V", action: function () { t.view.triggerWebAction(WebEngineView.Paste); } });
            items.push({ text: "Select all", shortcut: "Ctrl+A", action: function () { t.view.triggerWebAction(WebEngineView.SelectAll); } });
            var logins = Store.loginsFor(t.url);
            if (logins.length) {
                items.push({ sep: true });
                items.push({ text: "Fill saved password", icon: "key", action: function () { offerSignIn(t, true); } });
            }
        } else if (req.selectedText !== "") {
            var sel = req.selectedText;
            items.push({ text: "Copy", icon: "copy", shortcut: "Ctrl+C", action: function () { t.view.triggerWebAction(WebEngineView.Copy); } });
            items.push({ text: "Search " + Store.engine().name + " for “" + (sel.length > 24 ? sel.slice(0, 24) + "…" : sel) + "”", icon: "search",
                         action: function () { newTab(Store.resolve(sel), { focus: true, after: t }); } });
        } else if (link === "" && media === "") {
            items.push({ text: "Back", icon: "back", shortcut: "Alt+←", on: t.canBack, action: function () { t.back(); } });
            items.push({ text: "Forward", icon: "forward", shortcut: "Alt+→", on: t.canForward, action: function () { t.forward(); } });
            items.push({ text: "Reload", icon: "restart", shortcut: "Ctrl+R", action: function () { t.reload(); } });
            items.push({ sep: true });
            items.push({ text: "Save page as PDF", icon: "pdf", action: savePdf });
            items.push({ text: "View page source", icon: "write", action: function () { newTab("view-source:" + t.url, { focus: true, after: t }); } });
        }
        if (items.length && items[items.length - 1].sep) items.pop();
        menuItem.open(items, link !== "" ? Store.prettyUrl(link) : Store.hostOf(t.url), p.x, p.y);
    }
    function openPage(name) {
        for (var i = 0; i < tabs.length; i++) if (tabs[i].page === name) { current = i; return; }
        if (tab && tab.page === "newtab" && !tab.everWeb) tab.load("vertex://" + name);
        else newTab("vertex://" + name, { focus: true });
    }
    function openImport() { importPanel.open(); }
    function toggleBookmarksBar() {
        showBookmarks = !showBookmarks;
        Store.setSetting("bookmarksBar", showBookmarks);
    }

    // ---------------------------------------------------------------- bookmarks
    function bookmarkCurrent(anchor) {
        if (!tab || tab.page !== "") return;
        var b = Store.bookmarkFor(tab.url);
        if (!b) {
            var id = Store.addBookmark(tab.url, tab.title, 1);
            b = { id: id, title: tab.title, url: tab.url, parent: 1 };
            reloadBookmarks();
        }
        editBookmark(b, starAnchor(), true);
    }
    function starAnchor() { return addr; }
    function editBookmark(b, anchor, isNew) {
        bmCard.bm = b;
        bmCard.isNew = !!isNew;
        bmName.text = b.title || "";
        bmUrl.text = b.url || "";
        bmCard.show();
    }

    // ---------------------------------------------------------------- passwords
    function offerSignIn(t, force) {
        if (t !== tab || t.page !== "") return;
        var list = Store.loginsFor(t.url);
        if (!list.length) return;
        if (!force && signInCard.shownFor === t.url) return;
        signInCard.shownFor = t.url;
        signInCard.logins = list;
        signInCard.show();
    }
    function fillLogin(t, login) {
        var site = Store.hostOf(t.url);
        browser.call(["password-get", String(login.id)], "", function (r) {
            // the keyring can take a while to unlock: never into a site you went to since
            if (r.ok && (!t || t.page !== "" || Store.hostOf(t.url) !== site)) toast("Password not filled in", "The page changed in the meantime.");
            else if (r.ok) t.fill(login.username, r.password);
            else toast("Couldn't fill the password", r.message || "");
        });
        signInCard.hide();
    }
    function offerSave(t) {
        var c = t.pendingCred;
        t.pendingCred = null;
        if (!c || !c.password || isPrivate) return;
        if (Store.isNever(c.origin)) return;
        var have = Store.loginsFor(c.origin).filter(l => l.username === c.username && l.origin === c.origin.toLowerCase());
        var show = function (update) {
            saveCard.cred = c;
            saveCard.isUpdate = update;
            saveCard.show();
            saveTimer.restart();
        };
        if (!have.length) { show(false); return; }
        browser.call(["password-get", String(have[0].id)], "", function (r) { if (r.ok && r.password !== c.password) show(true); });
    }
    Timer { id: saveTimer; interval: 30000; onTriggered: saveCard.hide() }

    // ---------------------------------------------------------------- permissions
    property var permQueue: []
    function askPermission(t, perm, legacy) {
        var origin = perm ? perm.origin.toString() : legacy.origin.toString();
        var kind = perm ? perm.permissionType : legacy.feature;
        var what = permissionText(perm ? "p" + kind : "f" + kind);
        if (!what) { if (perm) perm.deny(); else t.view.grantFeaturePermission(legacy.origin, legacy.feature, false); return; }
        permQueue = permQueue.concat([{ tab: t, perm: perm, legacy: legacy, origin: origin, what: what }]);
        if (!permCard.visible) nextPermission();
    }
    function permissionText(k) {
        // Qt 6.8+ WebEnginePermission types ("p…"), and the older WebEngineView.Feature ones ("f…")
        var map = {};
        var add = function (key, words, icon) { if (key !== undefined && key !== "pundefined" && key !== "fundefined") map[key] = [words, icon]; };
        try {
            var P = WebEnginePermission;
            add("p" + P.Geolocation, "know your location", "place");
            add("p" + P.MediaAudioCapture, "use your microphone", "sound");
            add("p" + P.MediaVideoCapture, "use your camera", "photo");
            add("p" + P.MediaAudioVideoCapture, "use your camera and microphone", "photo");
            add("p" + P.Notifications, "show notifications", "bell");
            add("p" + P.DesktopVideoCapture, "see your screen", "display");
            add("p" + P.DesktopAudioVideoCapture, "see your screen and hear its sound", "display");
            add("p" + P.ClipboardReadWrite, "see what you copy", "copy");
            add("p" + P.MouseLock, "take over the mouse pointer (for games)", "controller");
            add("p" + P.LocalFontsAccess, "see your PC's fonts", "write");
        } catch (e) { }
        try {
            var F = WebEngineView;
            add("f" + F.Geolocation, "know your location", "place");
            add("f" + F.MediaAudioCapture, "use your microphone", "sound");
            add("f" + F.MediaVideoCapture, "use your camera", "photo");
            add("f" + F.MediaAudioVideoCapture, "use your camera and microphone", "photo");
            add("f" + F.Notifications, "show notifications", "bell");
            add("f" + F.DesktopVideoCapture, "see your screen", "display");
            add("f" + F.DesktopAudioVideoCapture, "see your screen and hear its sound", "display");
            add("f" + F.ClipboardReadWrite, "see what you copy", "copy");
        } catch (e2) { }
        return map[k] || null;
    }
    function nextPermission() {
        if (!permQueue.length) { permCard.hide(); return; }
        permCard.req = permQueue[0];
        permQueue = permQueue.slice(1);
        permCard.show();
    }
    function answerPermission(yes) {
        var r = permCard.req;
        permCard.req = null;
        if (r && r.perm) { if (yes) r.perm.grant(); else r.perm.deny(); }
        else if (r && r.tab && r.tab.view) r.tab.view.grantFeaturePermission(r.legacy.origin, r.legacy.feature, yes);
        nextPermission();
    }
    // a tab is closing: nobody is waiting for its questions any more
    function dropQuestions(t) {
        permQueue = permQueue.filter(r => r.tab !== t);
        jsQueue = jsQueue.filter(r => r.tab !== t);
        if (permCard.req && permCard.req.tab === t) { permCard.req = null; nextPermission(); }
        if (jsCard.from === t) { jsCard.req = null; jsCard.from = null; nextDialog(); }
    }

    // ---------------------------------------------------------------- javascript alert/confirm/prompt
    property var jsQueue: []            // each page waits for its answer, so none may be skipped
    function jsDialog(t, req) {
        jsQueue = jsQueue.concat([{ tab: t, req: req }]);
        if (!jsCard.req) nextDialog();
    }
    function nextDialog() {
        if (!jsQueue.length) { jsCard.hide(); return; }
        var t = jsQueue[0].tab, req = jsQueue[0].req;
        jsQueue = jsQueue.slice(1);
        jsCard.req = req;
        jsCard.from = t;
        jsCard.title = Store.hostOf(t.url) + " says";
        jsCard.body = req.message;
        jsInput.text = req.defaultText || "";
        jsCard.show();
        if (req.type === JavaScriptDialogRequest.DialogTypePrompt) jsInput.forceActiveFocus();
    }
    function jsAnswer(ok) {
        var r = jsCard.req;
        jsCard.req = null;
        jsCard.from = null;
        if (r) { if (ok) r.dialogAccept(jsInput.text); else r.dialogReject(); }
        if (!jsCard.req) nextDialog();
    }

    // ---------------------------------------------------------------- downloads, find, PDF, toasts
    function downloadStarted(item) {
        if (!active) return;
        dlFlyout.show();
        dlHide.restart();
    }
    function downloadFinished(item) { if (active && item.state === "done") { dlFlyout.show(); dlHide.restart(); } }
    Timer { id: dlHide; interval: 5000; onTriggered: if (!dlFlyout.hovered) dlFlyout.hide() }
    function toast(t, m) { toastCard.title = t; toastCard.body = m; toastCard.show(); toastTimer.restart(); }
    Timer { id: toastTimer; interval: 6000; onTriggered: toastCard.hide() }
    function openFind() {
        if (!tab || tab.page !== "") return;
        findBar.visible = true;
        findField.forceActiveFocus();
        findField.selectAll();
    }
    function findNext(back) {
        if (!tab || !tab.view) return;
        tab.view.findText(findField.text, back ? WebEngineView.FindBackward : 0);
    }
    function closeFind() {
        findBar.visible = false;
        if (tab && tab.view) tab.view.findText("");
        findResult = null;
        contentFocus();
    }
    function savePdf() {
        if (!tab || !tab.view) return;
        var name = (tab.title || "page").replace(/[^A-Za-z0-9 ._-]+/g, " ").trim().slice(0, 80) || "page";
        tab.view.printToPdf(Host.freePath(Host.downloadsDir, name + ".pdf"));
    }
    function pdfSaved(path, ok) {
        if (ok) toast("Saved as PDF", path.slice(path.lastIndexOf("/") + 1) + " is in Downloads.");
        else toast("Couldn't save the PDF", "There may be no room left in Downloads.");
    }

    // ================================================================ the frame
    Item {
        id: frame
        anchors.fill: parent

        // window body: navy with the top-left corner cut (square when maximised)
        CutRect {
            anchors.fill: parent
            cut: bw.cornerCut
            cutBottomRight: false
            fill: Theme.frame
            stroke: bw.maxed ? "transparent" : Qt.rgba(1, 1, 1, 0.10)
            lit: !bw.maxed
            litAlpha: 0.7
        }
        // faint facets behind the tabs, like the taskbar's texture
        Shape {
            anchors.left: parent.left
            anchors.right: parent.right
            height: titleBar.height
            visible: !bw.contentFullScreen
            opacity: 0.6
            ShapePath {
                strokeWidth: 1
                strokeColor: Theme.lit(0.05)
                fillColor: "transparent"
                startX: frame.width * 0.55; startY: 0
                PathLine { x: frame.width * 0.55 + 46; y: 46 }
                PathMove { x: frame.width * 0.72; y: 0 }
                PathLine { x: frame.width * 0.72 - 40; y: 46 }
                PathMove { x: frame.width * 0.86; y: 0 }
                PathLine { x: frame.width * 0.86 + 30; y: 46 }
            }
        }

        // ---------------------------------------------------- title bar with tabs
        Item {
            id: titleBar
            visible: !bw.contentFullScreen
            anchors.left: parent.left
            anchors.right: parent.right
            height: visible ? 46 : 0

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                onPressed: m => { if (m.button === Qt.LeftButton) bw.startSystemMove(); }
                onDoubleClicked: bw.maxed ? bw.showNormal() : bw.showMaximized()
                onClicked: m => { if (m.button === Qt.MiddleButton) bw.newTab("vertex://newtab", { focus: true }); }
            }

            Image {
                id: logo
                x: bw.cornerCut > 0 ? 22 : 14
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 2
                source: Qt.resolvedUrl("logo.svg")
                width: 20; height: 20
                sourceSize: Qt.size(40, 40)
            }
            Rectangle {
                visible: bw.isPrivate
                anchors.left: logo.right
                anchors.leftMargin: 8
                anchors.verticalCenter: logo.verticalCenter
                width: privText.implicitWidth + 16; height: 22
                color: Qt.rgba(0.55, 0.36, 0.96, 0.25)
                border.color: Qt.rgba(0.64, 0.55, 0.98, 0.5)
                Text { id: privText; anchors.centerIn: parent; text: "Private"; color: "#d9ccff"; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold }
            }

            Item {
                id: strip
                anchors.left: logo.right
                anchors.leftMargin: bw.isPrivate ? 86 : 12
                anchors.right: winBtns.left
                anchors.rightMargin: 40
                anchors.bottom: parent.bottom
                height: 38
                readonly property int pinnedCount: bw.tabs.filter(t => t.pinned).length
                readonly property real tabW: Math.max(60, Math.min(236, (width - 44 - pinnedCount * 46) / Math.max(1, bw.tabs.length - pinnedCount)))
                function xFor(i) {
                    var x = 0;
                    for (var k = 0; k < i; k++) x += bw.tabs[k].pinned ? 46 : tabW;
                    return x;
                }
                Repeater {
                    model: bw.tabs
                    delegate: TabChip {
                        id: chipD
                        required property var modelData
                        required property int index
                        tab: modelData
                        win: bw
                        tabIndex: chipD.index
                        active: bw.current === chipD.index
                        width: modelData.pinned ? 46 : strip.tabW
                        x: dragging ? dragX : strip.xFor(chipD.index)
                        z: active ? 2 : 1
                        property bool dragging: false
                        property real dragX: 0
                        onDragMoved: dx => {
                            if (!dragging) { dragging = true; dragX = strip.xFor(chipD.index); }
                            dragX = Math.max(0, Math.min(strip.xFor(bw.tabs.length - 1), strip.xFor(chipD.index) + dx));
                        }
                        // the move waits until you let go: it rebuilds the strip, which would end the drag
                        onDragEnded: {
                            var target = chipD.index, best = Math.abs(dragX - strip.xFor(target));
                            for (var k = 0; k < bw.tabs.length; k++) {
                                var d = Math.abs(dragX - strip.xFor(k));
                                if (bw.tabs[k].pinned === modelData.pinned && d < best) { best = d; target = k; }
                            }
                            dragging = false;
                            if (target !== chipD.index) bw.moveTab(chipD.index, target);
                        }
                    }
                }
                IconBtn {
                    x: strip.xFor(bw.tabs.length) + 6
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -2
                    width: 32; height: 32
                    icon: "plus"
                    iconSize: 16
                    tip: "New tab (Ctrl+T)"
                    onClicked: bw.newTab("vertex://newtab", { focus: true })
                }
            }

            Row {
                id: winBtns
                anchors.right: parent.right
                anchors.top: parent.top
                height: 40
                Repeater {
                    model: [["win-min", "Minimise"], [bw.maxed ? "win-restore" : "win-max", bw.maxed ? "Restore" : "Maximise"], ["close", "Close"]]
                    delegate: Item {
                        required property var modelData
                        required property int index
                        width: 50; height: 40
                        Rectangle {
                            anchors.fill: parent
                            color: wm.containsMouse ? (index === 2 ? "#e5484d" : Theme.hover) : "transparent"
                        }
                        VIcon { anchors.centerIn: parent; name: modelData[0]; size: 15; opacity: wm.containsMouse ? 1 : 0.8 }
                        MouseArea {
                            id: wm
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                if (index === 0) bw.showMinimized();
                                else if (index === 1) { if (bw.maxed) bw.showNormal(); else bw.showMaximized(); }
                                else bw.close();
                            }
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------- toolbar
        Rectangle {
            id: toolbar
            visible: !bw.contentFullScreen
            anchors.top: titleBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 1
            anchors.rightMargin: bw.maxed ? 0 : 1
            height: visible ? 50 + (bookmarksBar.visible ? bookmarksBar.height : 0) : 0
            color: bw.isPrivate ? Theme.barPrivate : Theme.bar
            z: 10

            Row {
                id: navBtns
                x: 10
                y: 7
                spacing: 2
                IconBtn { icon: "back"; tip: "Back (Alt+←)"; on: !!bw.tab && bw.tab.canBack; onClicked: bw.tab.back() }
                IconBtn { icon: "forward"; tip: "Forward (Alt+→)"; on: !!bw.tab && bw.tab.canForward; onClicked: bw.tab.forward() }
                IconBtn {
                    icon: bw.tab && bw.tab.loading ? "close" : "restart"
                    tip: bw.tab && bw.tab.loading ? "Stop (Esc)" : "Reload (Ctrl+R)"
                    on: !!bw.tab && bw.tab.page === ""
                    onClicked: bw.tab.loading ? bw.tab.stop() : bw.tab.reload()
                }
            }

            AddressBar {
                id: addr
                z: 5
                win: bw
                anchors.left: navBtns.right
                anchors.leftMargin: 10
                anchors.right: rightBtns.left
                anchors.rightMargin: 10
                y: 6
            }

            Row {
                id: rightBtns
                anchors.right: parent.right
                anchors.rightMargin: 10
                y: 7
                spacing: 2
                // 2.2.3: ad blocker shield, with how many ads it stopped on this site
                IconBtn {
                    id: adBtn
                    readonly property string url: bw.tab && !bw.tab.page ? bw.tab.url : ""
                    readonly property bool web: url.indexOf("http") === 0
                    readonly property string site: web ? Host.adblockSite(url) : ""
                    readonly property bool on: bw.browser.adblock && site !== "" && !bw.browser.adAllowedOn(site)
                    readonly property int count: { bw.browser.adTick; return web ? Host.adblockCount(url) : 0; }
                    visible: web
                    icon: on ? "shield-ok" : "shield-warn"
                    tip: on ? (count > 0 ? count + " ads and trackers blocked on this site" : "Ad blocker is on") : "Ad blocker is off for this site"
                    Rectangle {
                        visible: adBtn.on && adBtn.count > 0
                        anchors.right: parent.right; anchors.rightMargin: 1
                        anchors.top: parent.top; anchors.topMargin: 2
                        width: Math.max(16, adCount.implicitWidth + 8); height: 15; radius: 3
                        gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Theme.accent } GradientStop { position: 1; color: Theme.accent2 } }
                        Text { id: adCount; anchors.centerIn: parent; text: adBtn.count > 99 ? "99+" : adBtn.count; color: "white"; font.family: Theme.font; font.pixelSize: 10; font.weight: Font.DemiBold }
                    }
                    onClicked: {
                        var p = adBtn.mapToItem(bw.contentItem, adBtn.width - 300, adBtn.height + 6);
                        var site = adBtn.site;
                        var items = [
                            { text: adBtn.on ? (adBtn.count + " ads and trackers blocked here") : "Not blocking ads on this site", icon: "shield-ok", on: false },
                            { sep: true },
                            { text: "Block ads on " + site, icon: "shield-ok", checked: !bw.browser.adAllowedOn(site),
                              action: function () { bw.browser.setAdsAllowed(site, !bw.browser.adAllowedOn(site)); if (bw.tab) bw.tab.reload(); } },
                            { text: "Block ads everywhere", icon: "shield-ok", checked: bw.browser.adblock,
                              action: function () { bw.browser.adblock = !bw.browser.adblock; if (bw.tab) bw.tab.reload(); } }
                        ];
                        bw.menu.open(items, "Ad blocker", p.x, p.y);
                    }
                }
                IconBtn {
                    id: extBtn
                    visible: bw.browser.extensions.length > 0
                    icon: "puzzle"
                    tip: "Extensions"
                    onClicked: {
                        var p = extBtn.mapToItem(bw.contentItem, extBtn.width - 300, extBtn.height + 6);
                        var items = bw.browser.extensions.map(e => ({
                            text: e.name, icon: "puzzle", on: e.enabled && e.loaded,
                            shortcut: e.popup ? "" : "on pages",
                            action: function () {
                                if (!e.popup) { bw.openPage("extensions"); return; }
                                extPopup.x = Math.max(8, Math.min(p.x + 300 - extPopup.width, bw.width - extPopup.width - 8));
                                extPopup.y = p.y;
                                extPopup.url = e.popup;
                                extPopup.visible = true;
                            } }));
                        items.push({ sep: true });
                        items.push({ text: "Manage extensions", icon: "settings", action: function () { bw.openPage("extensions"); } });
                        bw.menu.open(items, "Extensions", p.x, p.y);
                    }
                }
                IconBtn {
                    id: dlBtn
                    visible: bw.browser.downloads.length > 0
                    icon: "download"
                    tip: "Downloads (Ctrl+J)"
                    active: dlFlyout.visible
                    onClicked: dlFlyout.visible ? dlFlyout.hide() : dlFlyout.show()
                    Rectangle {
                        visible: bw.browser.downloads.some(d => d.state === "progress")
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 18; height: 2
                        gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Theme.accent } GradientStop { position: 1; color: Theme.accent2 } }
                    }
                }
                IconBtn {
                    id: menuBtn
                    icon: "more"
                    tip: "Menu"
                    active: menuItem.visible
                    onClicked: bw.mainMenu()
                }
            }

            BookmarksBar {
                id: bookmarksBar
                win: bw
                visible: bw.showBookmarks
                anchors.left: parent.left
                anchors.right: parent.right
                y: 50
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.rgba(0, 0, 0, 0.35) }

            // page loading: a thin blue-to-violet line under the toolbar
            Rectangle {
                anchors.bottom: parent.bottom
                height: 2
                visible: !!bw.tab && bw.tab.loading
                width: parent.width * Math.max(0.05, bw.tab ? bw.tab.progress : 0)
                Behavior on width { NumberAnimation { duration: 200 } }
                gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Theme.accent } GradientStop { position: 1; color: Theme.accent2 } }
            }
        }

        // ---------------------------------------------------- the pages
        FocusScope {
            id: pages
            anchors.top: toolbar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: bw.maxed || bw.contentFullScreen ? 0 : 1
            anchors.rightMargin: bw.maxed || bw.contentFullScreen ? 0 : 1
            anchors.bottomMargin: bw.maxed || bw.contentFullScreen ? 0 : 1
            clip: true
            // each Tab is created in here and shows itself when it's the current one
        }

        // link you're pointing at
        Rectangle {
            visible: bw.hoverLink !== ""
            anchors.left: pages.left
            anchors.bottom: pages.bottom
            anchors.margins: 6
            width: Math.min(linkText.implicitWidth + 20, pages.width * 0.6)
            height: 26
            color: Theme.panelStrong
            border.color: Theme.edge
            Text {
                id: linkText
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: Text.AlignVCenter
                text: bw.hoverLink
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 14
            }
        }

        // ---------------------------------------------------- find on page
        Item {
            id: findBar
            visible: false
            anchors.top: pages.top
            anchors.right: pages.right
            anchors.margins: 10
            width: 420; height: 48
            z: 60
            Prism { anchors.fill: parent; strong: true; cut: 12 }
            TextInput {
                id: findField
                x: 16
                width: 220
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 16
                selectByMouse: true
                clip: true
                onTextEdited: bw.findNext(false)
                Keys.onPressed: e => {
                    if (e.key === Qt.Key_Escape) { bw.closeFind(); e.accepted = true; }
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { bw.findNext(e.modifiers & Qt.ShiftModifier); e.accepted = true; }
                }
                Text { visible: parent.text === ""; text: "Find on this page"; color: Theme.faint; font: parent.font }
            }
            Text {
                anchors.right: findBtns.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                text: bw.findResult && findField.text !== "" ? (bw.findResult.numberOfMatches ? bw.findResult.activeMatch + " of " + bw.findResult.numberOfMatches : "No matches") : ""
                color: bw.findResult && !bw.findResult.numberOfMatches ? Theme.bad : Theme.dim
                font.family: Theme.font
                font.pixelSize: 14
            }
            Row {
                id: findBtns
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                IconBtn { width: 30; height: 30; icon: "chevron-down"; rotation: 180; iconSize: 15; tip: "Previous (Shift+Enter)"; onClicked: bw.findNext(true) }
                IconBtn { width: 30; height: 30; icon: "chevron-down"; iconSize: 15; tip: "Next (Enter)"; onClicked: bw.findNext(false) }
                IconBtn { width: 30; height: 30; icon: "close"; iconSize: 13; onClicked: bw.closeFind() }
            }
        }

        // ---------------------------------------------------- pop-in cards (top right, under the toolbar)
        Column {
            id: cards
            anchors.top: pages.top
            anchors.right: pages.right
            anchors.topMargin: 8
            anchors.rightMargin: 12
            spacing: 10
            z: 900

            Card {
                id: signInCard
                property var logins: []
                property string shownFor: ""
                icon: "key"
                title: "Sign in with a saved password?"
                body: bw.tab ? Store.hostOf(bw.tab.url) : ""
                Repeater {
                    model: signInCard.logins.slice(0, 5)
                    delegate: Item {
                        required property var modelData
                        width: parent.width
                        height: 40
                        CutRect { anchors.fill: parent; cut: 8; fill: lm.containsMouse ? Theme.acc(0.18) : Theme.field; stroke: Theme.edge }
                        VIcon { x: 12; name: "key"; size: 15; anchors.verticalCenter: parent.verticalCenter; opacity: 0.7 }
                        Column {
                            x: 38; anchors.verticalCenter: parent.verticalCenter
                            Text { text: modelData.username || "(no user name)"; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 15 }
                            Text { text: "••••••••  ·  " + modelData.host; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12 }
                        }
                        MouseArea { id: lm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bw.fillLogin(bw.tab, modelData) }
                    }
                }
                buttons: [
                    VButton { text: "Manage passwords"; onClicked: { signInCard.hide(); bw.openPage("passwords"); } }
                ]
            }

            Card {
                id: saveCard
                property var cred: null
                property bool isUpdate: false
                property bool reveal: false
                icon: "key"
                title: isUpdate ? "Update saved password?" : "Save password?"
                body: cred ? Store.hostOf(cred.origin) : ""
                Item {
                    width: parent.width; height: 38
                    CutRect { anchors.fill: parent; cut: 8; fill: Theme.field; stroke: Theme.edge }
                    Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: saveCard.cred ? (saveCard.cred.username || "(no user name)") : ""; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 15; width: parent.width - 24; elide: Text.ElideRight }
                }
                Item {
                    width: parent.width; height: 38
                    CutRect { anchors.fill: parent; cut: 8; fill: Theme.field; stroke: Theme.edge }
                    Text {
                        x: 12; anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 60; elide: Text.ElideRight
                        text: saveCard.cred ? (saveCard.reveal ? saveCard.cred.password : "•".repeat(Math.min(16, saveCard.cred.password.length))) : ""
                        textFormat: Text.PlainText
                        color: Theme.text; font.family: saveCard.reveal ? Theme.mono : Theme.font; font.pixelSize: 15
                    }
                    IconBtn { anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; iconSize: 15; icon: saveCard.reveal ? "eye-off" : "eye"; onClicked: saveCard.reveal = !saveCard.reveal }
                }
                buttons: [
                    VButton {
                        primary: true
                        text: saveCard.isUpdate ? "Update" : "Save"
                        onClicked: {
                            var c = saveCard.cred;
                            saveCard.hide();
                            saveCard.reveal = false;
                            bw.browser.call(["password-save"], JSON.stringify({ origin: c.origin, username: c.username, password: c.password }), function (r) {
                                if (!r.ok) bw.toast("Password not saved", r.message || "");
                                addr.refresh();
                            });
                        }
                    },
                    VButton {
                        text: "Never for this site"
                        visible: !saveCard.isUpdate
                        onClicked: { Store.addNever(saveCard.cred.origin); saveCard.hide(); }
                    }
                ]
                onDismissed: reveal = false
            }

            Card {
                id: permCard
                property var req: null
                icon: req ? permissionIcon() : ""
                function permissionIcon() { return req.what[1]; }
                title: req ? Store.hostOf(req.origin) + " wants to " + req.what[0] : ""
                buttons: [
                    VButton { primary: true; text: "Allow"; onClicked: bw.answerPermission(true) },
                    VButton { text: "Block"; onClicked: bw.answerPermission(false) }
                ]
                onDismissed: bw.answerPermission(false)
            }

            Card {
                id: jsCard
                property var req: null
                property var from: null
                icon: "internet"
                Item {
                    visible: !!jsCard.req && jsCard.req.type === JavaScriptDialogRequest.DialogTypePrompt
                    width: parent.width; height: visible ? 38 : 0
                    CutRect { anchors.fill: parent; cut: 8; fill: Theme.field; stroke: Theme.edge }
                    TextInput {
                        id: jsInput
                        x: 12; width: parent.width - 24
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.text; font.family: Theme.font; font.pixelSize: 15; clip: true
                        onAccepted: bw.jsAnswer(true)
                    }
                }
                buttons: [
                    VButton { primary: true; text: "OK"; onClicked: bw.jsAnswer(true) },
                    VButton {
                        text: "Cancel"
                        visible: !!jsCard.req && jsCard.req.type !== JavaScriptDialogRequest.DialogTypeAlert
                        onClicked: bw.jsAnswer(false)
                    }
                ]
                onDismissed: bw.jsAnswer(false)
            }

            Card {
                id: bmCard
                property var bm: null
                property bool isNew: false
                icon: "star-filled"
                title: isNew ? "Bookmark added" : "Edit bookmark"
                Item {
                    width: parent.width; height: 38
                    CutRect { anchors.fill: parent; cut: 8; fill: Theme.field; stroke: bmName.activeFocus ? Theme.edgeLit : Theme.edge }
                    TextInput { id: bmName; x: 12; width: parent.width - 24; anchors.verticalCenter: parent.verticalCenter; color: Theme.text; font.family: Theme.font; font.pixelSize: 15; clip: true; selectByMouse: true }
                }
                Item {
                    width: parent.width; height: 38
                    visible: !!bmCard.bm && !bmCard.bm.folder
                    CutRect { anchors.fill: parent; cut: 8; fill: Theme.field; stroke: bmUrl.activeFocus ? Theme.edgeLit : Theme.edge }
                    TextInput { id: bmUrl; x: 12; width: parent.width - 24; anchors.verticalCenter: parent.verticalCenter; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14; clip: true; selectByMouse: true }
                }
                Flow {
                    width: parent.width
                    spacing: 6
                    visible: !!bmCard.bm && !bmCard.bm.folder
                    Repeater {
                        model: bmCard.visible ? Store.folders().filter(f => f.id !== 3 && f.depth < 2) : []
                        delegate: VButton {
                            required property var modelData
                            height: 28
                            fontSize: 11
                            text: modelData.title
                            primary: bmCard.bm && bmCard.bm.parent === modelData.id
                            onClicked: { Store.moveBookmark(bmCard.bm.id, modelData.id); bmCard.bm = Object.assign({}, bmCard.bm, { parent: modelData.id }); bw.reloadBookmarks(); }
                        }
                    }
                }
                buttons: [
                    VButton {
                        primary: true; text: "Done"
                        onClicked: {
                            if (bmCard.bm.folder) Store.renameBookmark(bmCard.bm.id, bmName.text);
                            else Store.renameBookmark(bmCard.bm.id, bmName.text, bmUrl.text);
                            bmCard.hide(); bw.reloadBookmarks();
                        }
                    },
                    VButton { text: "Remove"; danger: true; onClicked: { Store.removeBookmark(bmCard.bm.id); bmCard.hide(); bw.reloadBookmarks(); } }
                ]
            }

            Card {
                id: toastCard
                icon: "internet"
            }
        }

        // ---------------------------------------------------- downloads flyout
        Item {
            id: dlFlyout
            visible: false
            property bool hovered: dlHover.containsMouse
            x: parent.width - width - 12
            y: toolbar.y + 52
            width: 400
            height: Math.min(dlCol.implicitHeight + 24, 460)
            z: 920
            function show() { visible = true; dp.revealed = false; dp.revealed = true; }
            function hide() { visible = false; }
            Prism { id: dp; anchors.fill: parent; strong: true; cut: 16; revealOrigin: Item.TopRight }
            MouseArea { id: dlHover; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
            Column {
                id: dlCol
                x: 12; y: 12
                width: parent.width - 24
                spacing: 4
                Row {
                    width: parent.width
                    Text { text: "Downloads"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold; width: parent.width - 90; topPadding: 6; leftPadding: 6 }
                    VButton { height: 26; fontSize: 11; text: "See all"; onClicked: { dlFlyout.hide(); bw.openPage("downloads"); } }
                }
                Repeater {
                    model: bw.browser.downloads.slice(0, 6)
                    delegate: DownloadRow { required property var modelData; item: modelData; width: dlCol.width }
                }
            }
        }

        // ---------------------------------------------------- extension popup
        Item {
            id: extPopup
            visible: false
            property string url: ""
            width: 380; height: 520
            z: 930
            Prism { anchors.fill: parent; strong: true; cut: 14 }
            Loader {
                anchors.fill: parent
                anchors.margins: 6
                active: extPopup.visible && extPopup.url !== ""
                sourceComponent: WebEngineView { profile: bw.profile; url: extPopup.url; backgroundColor: "white" }
            }
        }

        // ---------------------------------------------------- import panel
        ImportPanel {
            id: importPanel
            win: bw
            anchors.horizontalCenter: pages.horizontalCenter
            y: pages.y + 40
        }

        // ---------------------------------------------------- tooltip
        Item {
            id: tip
            visible: false
            width: Math.min(tipText.implicitWidth + 20, 360)
            height: tipText.implicitHeight + 12
            z: 2000
            CutRect { anchors.fill: parent; cut: 6; fill: "#1b2240"; stroke: Theme.edge }
            Text {
                id: tipText
                x: 10; y: 6
                width: Math.min(implicitWidth, 340)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 14
            }
        }

        // clicking outside closes menus and fly-outs
        MouseArea {
            anchors.fill: parent
            z: 990
            visible: menuItem.visible || dlFlyout.visible || extPopup.visible
            onPressed: m => { menuItem.close(); dlFlyout.hide(); extPopup.visible = false; m.accepted = true; }
        }
        VMenu {
            id: menuItem
            z: 1000
            onZoomStep: dir => {
                if (!bw.tab) return;
                if (dir === 0) { bw.toggleFullScreen(); return; }
                var steps = [0.25, 0.33, 0.5, 0.67, 0.75, 0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2, 2.5, 3, 4, 5];
                var z = bw.tab.zoom, i = 0;
                while (i < steps.length - 1 && steps[i] < z - 0.001) i++;
                if (dir > 0 && steps[i] <= z + 0.001) i = Math.min(steps.length - 1, i + 1);
                if (dir < 0) i = Math.max(0, i - 1);
                bw.tab.setZoom(steps[i]);
                menuItem.zoomValue = bw.tab.zoom;
            }
            onClosed: bw.contentFocus()
        }

        // window edges: drag to resize
        Repeater {
            model: bw.maxed ? [] : [
                { e: Qt.LeftEdge, x: 0, y: 8, w: 5, h: -16, c: Qt.SizeHorCursor },
                { e: Qt.RightEdge, x: -5, y: 8, w: 5, h: -16, c: Qt.SizeHorCursor },
                { e: Qt.BottomEdge, x: 8, y: -5, w: -16, h: 5, c: Qt.SizeVerCursor },
                { e: Qt.TopEdge, x: 8, y: 0, w: -16, h: 4, c: Qt.SizeVerCursor },
                { e: Qt.TopEdge | Qt.LeftEdge, x: 0, y: 0, w: 10, h: 10, c: Qt.SizeFDiagCursor },
                { e: Qt.TopEdge | Qt.RightEdge, x: -10, y: 0, w: 10, h: 10, c: Qt.SizeBDiagCursor },
                { e: Qt.BottomEdge | Qt.LeftEdge, x: 0, y: -10, w: 10, h: 10, c: Qt.SizeBDiagCursor },
                { e: Qt.BottomEdge | Qt.RightEdge, x: -10, y: -10, w: 10, h: 10, c: Qt.SizeFDiagCursor }
            ]
            delegate: MouseArea {
                required property var modelData
                z: 3000
                x: modelData.x < 0 ? frame.width + modelData.x : modelData.x
                y: modelData.y < 0 ? frame.height + modelData.y : modelData.y
                width: modelData.w <= 0 ? frame.width + modelData.w : modelData.w
                height: modelData.h <= 0 ? frame.height + modelData.h : modelData.h
                cursorShape: modelData.c
                onPressed: bw.startSystemResize(modelData.e)
            }
        }
    }

    // ================================================================ keyboard
    Shortcut { sequences: [StandardKey.AddTab, "Ctrl+T"]; onActivated: bw.newTab("vertex://newtab", { focus: true }) }
    Shortcut { sequences: ["Ctrl+W", "Ctrl+F4"]; onActivated: if (bw.tab) bw.closeTab(bw.tab) }
    Shortcut { sequence: "Ctrl+Shift+W"; onActivated: bw.close() }
    Shortcut { sequence: "Ctrl+Shift+T"; onActivated: bw.reopenClosed() }
    Shortcut { sequence: "Ctrl+N"; onActivated: bw.browser.openWindow([], false) }
    Shortcut { sequence: "Ctrl+Shift+N"; onActivated: bw.browser.openWindow([], true) }
    Shortcut { sequences: ["Ctrl+L", "F6", "Alt+D"]; onActivated: addr.focusAndSelect() }
    Shortcut { sequences: ["Ctrl+K", "Ctrl+E"]; onActivated: { addr.focusAndSelect(); } }
    Shortcut { sequences: ["Ctrl+Tab", "Ctrl+PgDown"]; onActivated: bw.current = (bw.current + 1) % bw.tabs.length }
    Shortcut { sequences: ["Ctrl+Shift+Tab", "Ctrl+PgUp"]; onActivated: bw.current = (bw.current - 1 + bw.tabs.length) % bw.tabs.length }
    Shortcut { sequence: "Ctrl+9"; onActivated: bw.current = bw.tabs.length - 1 }
    Repeater {
        model: 8
        delegate: Item {
            required property int index
            Shortcut { sequence: "Ctrl+" + (index + 1); onActivated: if (index < bw.tabs.length) bw.current = index }
        }
    }
    Shortcut { sequences: ["Ctrl+R", "F5"]; onActivated: if (bw.tab) bw.tab.reload() }
    Shortcut { sequences: ["Ctrl+Shift+R", "Shift+F5", "Ctrl+F5"]; onActivated: if (bw.tab) bw.tab.reload(true) }
    Shortcut { sequences: ["Alt+Left", "Back"]; onActivated: if (bw.tab) bw.tab.back() }
    Shortcut { sequences: ["Alt+Right", "Forward"]; onActivated: if (bw.tab) bw.tab.forward() }
    Shortcut { sequence: "Alt+Home"; onActivated: if (bw.tab) bw.tab.load("vertex://newtab") }
    Shortcut { sequences: ["Ctrl+F", "F3"]; onActivated: bw.openFind() }
    Shortcut { sequence: "Ctrl+D"; onActivated: bw.bookmarkCurrent(addr) }
    Shortcut { sequence: "Ctrl+Shift+B"; onActivated: bw.toggleBookmarksBar() }
    Shortcut { sequence: "Ctrl+Shift+O"; onActivated: bw.openPage("bookmarks") }
    Shortcut { sequence: "Ctrl+H"; onActivated: bw.openPage("history") }
    Shortcut { sequence: "Ctrl+J"; onActivated: bw.openPage("downloads") }
    Shortcut { sequence: "Ctrl+P"; onActivated: bw.savePdf() }
    Shortcut { sequence: "Ctrl+U"; onActivated: if (bw.tab && bw.tab.page === "") bw.newTab("view-source:" + bw.tab.url, { focus: true }) }
    Shortcut { sequences: ["Ctrl++", "Ctrl+="]; onActivated: menuItem.zoomStep(1) }
    Shortcut { sequence: "Ctrl+-"; onActivated: menuItem.zoomStep(-1) }
    Shortcut { sequence: "Ctrl+0"; onActivated: if (bw.tab) bw.tab.setZoom(1) }
    Shortcut { sequence: "F11"; onActivated: bw.toggleFullScreen() }
    Shortcut { sequence: "F12"; onActivated: {} }
    Shortcut {
        sequence: "Esc"
        enabled: bw.contentFullScreen || (!!bw.tab && bw.tab.loading)
        onActivated: { if (bw.contentFullScreen) bw.toggleFullScreen(); else bw.tab.stop(); }
    }
}
