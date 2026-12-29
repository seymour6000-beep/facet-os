import QtQuick
import QtWebEngine
import "store.js" as Store

// Vertex Browser (started by /usr/bin/vertex-browser through vertex-browser-host).
// Owns the shared things: the web profile (cookies, cache, sign-ins), downloads,
// extensions, the helper process and the windows.
QtObject {
    id: browser

    property var windows: []
    property var downloads: []
    property var extensions: []
    property bool importing: false
    property var lastImport: Store.setting("imported", null)
    readonly property bool imported: lastImport !== null
    // Secret prefix the sign-in script uses to talk to the browser (pages can't see it).
    readonly property string token: "__vx_" + Host.randomToken() + ":"
    readonly property string version: Host.env("VERTEX_VERSION") || "1.0"
    readonly property bool extensionsSupported: profile.extensionManager !== undefined && profile.extensionManager !== null

    property var _calls: ({})

    // ---- ad blocker (2.2.3): on by default; off everywhere or for single sites
    property int adTick: 0
    property bool adblock: Store.setting("adblock", true) !== false
    property var adAllowed: Store.setting("adblockAllow", [])
    onAdblockChanged: { Host.adblockSetEnabled(adblock); Store.setSetting("adblock", adblock); adTick++; refreshScripts(); }
    function adAllowedOn(site) { return adAllowed.indexOf(site) >= 0; }
    function setAdsAllowed(site, allow) {
        var a = adAllowed.filter(x => x !== site);
        if (allow) a.push(site);
        adAllowed = a;
        Store.setSetting("adblockAllow", a);
        Host.adblockSetAllowed(a);
        adTick++;
        refreshScripts();
    }
    // the YouTube ad skipper is a script in the pages: takes effect from the next page load
    function refreshScripts() {
        var ps = [profile];
        for (var i = 0; i < windows.length; i++) if (ps.indexOf(windows[i].profile) < 0) ps.push(windows[i].profile);
        for (var j = 0; j < ps.length; j++) { ps[j].userScripts.clear(); addScripts(ps[j]); }
    }

    // The profile that keeps cookies, sign-ins and the cache on disk. From Qt 6.9 a
    // profile declared straight in QML is always "off the record" (nothing kept), so
    // it has to come from a WebEngineProfilePrototype; older Qt takes the old way.
    property var profile: makeProfile()
    function makeProfile() {
        var props = "storageName: \"Vertex\"; persistentStoragePath: " + JSON.stringify(Host.dataDir + "/engine") +
                    "; cachePath: " + JSON.stringify(Host.cacheDir) +
                    "; httpCacheType: WebEngineProfile.DiskHttpCache; persistentCookiesPolicy: WebEngineProfile.ForcePersistentCookies";
        var p = null;
        try {
            var proto = Qt.createQmlObject("import QtWebEngine; WebEngineProfilePrototype { " + props + " }", browser, "profile");
            p = proto.instance();
        } catch (e) {
            p = Qt.createQmlObject("import QtWebEngine; WebEngineProfile { offTheRecord: false; " + props + " }", browser, "profile");
        }
        p.downloadPath = Host.downloadsDir;
        p.spellCheckLanguages = ["en-US"];
        p.spellCheckEnabled = true;
        p.downloadRequested.connect(function (d) { browser.startDownload(d); });
        p.presentNotification.connect(function (n) { browser.notify(n); });
        Host.adblockAttach(p);
        return p;
    }

    property Component windowComp: Component { BrowserWindow {} }
    property Component privateProfile: Component {
        WebEngineProfile {
            offTheRecord: true
            httpCacheType: WebEngineProfile.MemoryHttpCache
            downloadPath: Host.downloadsDir
            onDownloadRequested: d => browser.startDownload(d, true)
            Component.onCompleted: Host.adblockAttach(this)
        }
    }

    property Connections hostConn: Connections {
        target: Host
        function onFinished(id, output) {
            var cb = browser._calls[id];
            delete browser._calls[id];
            var r;
            try { r = JSON.parse(output); } catch (e) { r = { ok: false, message: "Something went wrong." }; }
            if (cb) cb(r);
        }
        // 2.2.3: the shield on the toolbar counts what the ad blocker stopped
        function onAdBlocked(site, count) { browser.adTick++; }
        function onOpenRequested(urls, priv) {
            if (priv) { browser.openWindow(urls, true); return; }
            var w = browser.lastWindow(true);
            if (!w) { browser.startNormal(urls); return; }       // only private windows are open
            if (urls.length === 0) { browser.openWindow([], false); return; }
            for (var i = 0; i < urls.length; i++) w.newTab(urls[i], { focus: true });
            w.raise(); w.requestActivate();
        }
    }

    property Timer sessionTimer: Timer {
        interval: 1500
        onTriggered: browser.saveSession()
    }

    function call(args, input, done) {
        var id = Host.call(args, input || "");
        _calls[id] = done;
    }

    // ---- the user script that notices sign-in forms, remembers what was typed into
    // them (to offer to save it) and fills saved ones in. It runs in its own world,
    // so the page's scripts can't see or call it.
    function signInScript() {
        return "(function(){if(window.__vx)return;window.__vx=1;var T=" + JSON.stringify(token) + ";" +
        "function send(o){try{console.log(T+JSON.stringify(o))}catch(e){}}" +
        "function vis(e){if(!e)return false;var r=e.getBoundingClientRect();var s=getComputedStyle(e);return r.width>2&&r.height>2&&s.visibility!=='hidden'&&s.display!=='none'}" +
        "function pws(){return Array.prototype.filter.call(document.querySelectorAll('input[type=password]'),vis)}" +
        "var USER='input[autocomplete~=username],input[autocomplete=email],input[type=email],input[name*=user i],input[name*=email i],input[name*=login i],input[id*=user i],input[id*=email i],input[id*=login i]';" +
        "function userFor(p){var scope=(p&&p.form)||document;var list=scope.querySelectorAll('input[type=email],input[type=text],input[type=tel],input:not([type])');var best=null;" +
        "for(var i=0;i<list.length;i++){var e=list[i];if(!vis(e))continue;if(!p||(e.compareDocumentPosition(p)&4))best=e}" +
        "if(!best){var u=document.querySelector(USER);if(vis(u))best=u}return best}" +
        "var seen=null;function check(){var ps=pws();var u=document.querySelector(USER);" +
        "var has=ps.length>0||(vis(u)&&/log.?in|sign.?in|auth|account/i.test(location.href+' '+document.title));" +
        "var key=has+':'+(ps.length>0);if(key!==seen){seen=key;send({t:'form',on:has,pw:ps.length>0})}}" +
        "function grab(){var ps=pws();for(var i=0;i<ps.length;i++){if(ps[i].value){var u=userFor(ps[i]);send({t:'cred',u:u?u.value:'',p:ps[i].value});return}}" +
        "var u2=document.querySelector(USER);if(vis(u2)&&u2.value)send({t:'user',u:u2.value})}" +
        "document.addEventListener('submit',grab,true);" +
        "document.addEventListener('keydown',function(e){if(e.key==='Enter'&&e.target&&e.target.tagName==='INPUT')grab()},true);" +
        "document.addEventListener('click',function(e){var b=e.target&&e.target.closest&&e.target.closest('button,input[type=submit],input[type=button],[role=button],a');if(b)grab()},true);" +
        "window.__vxFill=function(u,p){var ps=pws();function set(el,v){var d=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value');d.set.call(el,v);" +
        "el.dispatchEvent(new Event('input',{bubbles:true}));el.dispatchEvent(new Event('change',{bubbles:true}))}" +
        "var uf=ps.length?userFor(ps[0]):document.querySelector(USER);if(uf&&u&&vis(uf))set(uf,u);if(ps.length&&p)set(ps[0],p);return !!(uf||ps.length)};" +
        "check();var tm=0;new MutationObserver(function(){clearTimeout(tm);tm=setTimeout(check,350)}).observe(document.documentElement,{childList:true,subtree:true,attributes:true,attributeFilter:['style','class','hidden','type']});" +
        "})();";
    }
    // 2.2.3: YouTube serves its ads from its own servers, so the domain list can't
    // stop them. This skips them instead: mutes and jumps to the end of an ad,
    // presses "Skip", and hides ad boxes on the page.
    // 3.9.3: Google's sign-in page also looks at what the page's own scripts see.
    // On accounts.google.com only, they see the same Firefox the request header
    // names (main.cpp), so sign-in for Gmail and YouTube isn't turned away.
    readonly property string googleSignInAgent: "Mozilla/5.0 (X11; Linux x86_64; rv:146.0) Gecko/20100101 Firefox/146.0"
    function googleSignInScript() {
        return "(function(){if(location.hostname!=='accounts.google.com')return;" +
        "var ua=" + JSON.stringify(googleSignInAgent) + ";" +
        "function def(o,k,v){try{Object.defineProperty(o,k,{get:function(){return v},configurable:true})}catch(e){}}" +
        "var N=Navigator.prototype;def(N,'userAgent',ua);def(N,'appVersion','5.0 (X11)');def(N,'vendor','');" +
        "def(N,'platform','Linux x86_64');def(N,'oscpu','Linux x86_64');def(N,'productSub','20100101');" +
        "def(N,'userAgentData',undefined);try{delete window.chrome}catch(e){}})();";
    }
    function youtubeAdScript() {
        return "(function(){if(!/(^|\.)youtube\.com$/.test(location.hostname))return;" +
        "var css=document.createElement('style');css.textContent='#player-ads,#masthead-ad,ytd-ad-slot-renderer,ytd-in-feed-ad-layout-renderer,ytd-banner-promo-renderer,ytd-promoted-sparkles-web-renderer,ytd-display-ad-renderer,ytd-companion-slot-renderer,.ytd-merch-shelf-renderer,.ytp-ad-overlay-container{display:none!important}';" +
        "(document.head||document.documentElement).appendChild(css);" +
        "var was=null;function tick(){var p=document.querySelector('.ad-showing');var v=document.querySelector('.html5-video-player video');" +
        "if(!p&&was!==null){if(v)v.muted=was;was=null}" +
        "if(p){v=p.querySelector('video');if(v){if(was===null)was=v.muted;v.muted=true;if(isFinite(v.duration)&&v.duration>0)v.currentTime=v.duration;}}" +
        "var b=document.querySelector('.ytp-skip-ad-button,.ytp-ad-skip-button,.ytp-ad-skip-button-modern');if(b)b.click();}" +
        "setInterval(tick,300);})();";
    }
    function addScripts(p) {
        var list = [{
            name: "vertex-google-sign-in",
            sourceCode: googleSignInScript(),
            injectionPoint: WebEngineScript.DocumentCreation,
            worldId: WebEngineScript.MainWorld,
            runsOnSubFrames: true
        }, {
            name: "vertex-sign-in",
            sourceCode: signInScript(),
            injectionPoint: WebEngineScript.DocumentReady,
            worldId: WebEngineScript.ApplicationWorld,
            runsOnSubFrames: false
        }];
        if (adblock && !adAllowedOn("youtube.com"))
            list.push({ name: "vertex-youtube-ads", sourceCode: youtubeAdScript(), injectionPoint: WebEngineScript.DocumentReady,
                        worldId: WebEngineScript.MainWorld, runsOnSubFrames: false });
        if (p.userScripts.insert && typeof WebEngine !== "undefined" && WebEngine.script) {
            for (var i = 0; i < list.length; i++) {
                var s = list[i];
                var o = WebEngine.script();
                o.name = s.name; o.sourceCode = s.sourceCode; o.injectionPoint = s.injectionPoint;
                o.worldId = s.worldId; o.runsOnSubFrames = s.runsOnSubFrames;
                p.userScripts.insert(o);
            }
        } else {
            p.userScripts.collection = list;
        }
    }
    // Sites see an ordinary Chrome (some, like Google sign-in, turn away anything else).
    function plainAgent(p) { p.httpUserAgent = p.httpUserAgent.replace(/QtWebEngine\/[\d.]+ /, ""); }

    // ---- windows
    function openWindow(urls, priv, restore) {
        var opts = { browser: browser, isPrivate: !!priv };
        opts.profile = priv ? privateProfile.createObject(browser) : profile;
        if (priv) { plainAgent(opts.profile); addScripts(opts.profile); }
        var w = windowComp.createObject(null, opts);
        windows = windows.concat([w]);
        var list = urls || [];
        if (restore && restore.length) {
            // Tabs from last time come back as they were, but only load when you go to them.
            for (var r = 0; r < restore.length; r++) {
                var t = w.newTab(restore[r].url, { focus: false, lazy: true, title: restore[r].title });
                t.pinned = !!restore[r].pinned;
            }
        } else if (list.length === 0) w.newTab("vertex://newtab", { focus: true });
        else for (var i = 0; i < list.length; i++) w.newTab(list[i], { focus: i === 0 });
        w.current = 0;
        if (w.tab) w.tab.wake();        // it was the current one all along, so nothing has loaded it yet
        w.show();
        if (Host.env("VERTEX_BROWSER_MAXIMIZED") !== "0" && windows.length === 1) w.showMaximized();
        return w;
    }
    function windowClosed(w) {
        if (!w.isPrivate) saveSession();
        windows = windows.filter(x => x !== w);
        if (windows.length === 0) return;       // the browser is quitting
        // a closed window's pages would go on playing; its profile has to outlive them
        var p = w.isPrivate && w.profile !== profile ? w.profile : null;
        Qt.callLater(function () { w.destroy(); if (p) p.destroy(5000); });
    }
    function lastWindow(normal) {
        var list = normal ? windows.filter(w => !w.isPrivate) : windows;
        for (var i = list.length - 1; i >= 0; i--) if (list[i].active) return list[i];
        return list[list.length - 1];
    }
    function sessionChanged() { sessionTimer.restart(); }
    function saveSession() {
        if (!lastWindow(true)) return;          // only private windows left: keep what was saved
        var list = [];
        for (var i = 0; i < windows.length; i++) {
            var w = windows[i];
            if (w.isPrivate) continue;
            for (var j = 0; j < w.tabs.length; j++) {
                var t = w.tabs[j];
                if (t.url && t.url !== "vertex://newtab") list.push({ url: t.url, title: t.title, pinned: t.pinned });
            }
        }
        Store.saveSession(list);
    }

    // ---- bringing everything over from Chrome
    signal importDone(var result)
    function importChrome(profileDir, openTabs, w) {
        if (importing) return;
        importing = true;
        call(profileDir ? ["import", profileDir] : ["import"], "", function (r) {
            importing = false;
            if (r.ok) {
                if (r.cookies && r.cookies.length) Host.importCookies(profile, JSON.stringify(r.cookies));
                r.cookies = [];
                if (r.engine) Store.setSetting("engine", r.engine);
                if (r.extensions && r.extensions.length && extensionsSupported) installExtensions(r.extensions);
                lastImport = Store.setting("imported", null);
                if (openTabs && r.tabs && r.tabs.length && w) {
                    for (var i = 0; i < r.tabs.length; i++) {
                        var t = w.newTab(r.tabs[i].url, { focus: false, lazy: true, title: r.tabs[i].title });
                        t.pinned = !!r.tabs[i].pinned;
                    }
                    w.sortPinned();
                }
                for (var k = 0; k < windows.length; k++) windows[k].bookmarksChanged();
            }
            importDone(r);
        });
    }

    // ---- extensions (Qt WebEngine 6.10+; Chrome's own unpacked extensions are copied in)
    function refreshExtensions() {
        if (!extensionsSupported) { extensions = []; return; }
        var list = profile.extensionManager.extensions || [];
        var out = [];
        for (var i = 0; i < list.length; i++) {
            var e = list[i];
            if (!e.isInstalled) continue;       // Qt's own built-in ones (PDF viewer…)
            out.push({ id: e.id, name: e.name, enabled: e.isEnabled, loaded: e.isLoaded, popup: e.actionPopupUrl ? e.actionPopupUrl.toString() : "",
                       error: e.error || "", info: e });
        }
        extensions = out;
    }
    function installExtensions(list) {
        var have = {};
        for (var i = 0; i < extensions.length; i++) have[extensions[i].id] = true;
        for (var j = 0; j < list.length; j++) {
            // Chrome's ids aren't kept when copied, so match on the name too
            var dupe = false;
            for (var k = 0; k < extensions.length; k++) if (extensions[k].name === list[j].name) dupe = true;
            if (!dupe) profile.extensionManager.installExtension(list[j].path);
        }
    }
    property Connections extConn: Connections {
        target: browser.extensionsSupported ? browser.profile.extensionManager : null
        ignoreUnknownSignals: true
        function onInstallFinished(extension) {
            // Qt installs extensions switched off; the ones from Chrome were on there.
            if (extension && !extension.error && !extension.isEnabled) browser.profile.extensionManager.setExtensionEnabled(extension, true);
            browser.refreshExtensions();
        }
        function onLoadFinished() { browser.refreshExtensions(); }
        function onUninstallFinished() { browser.refreshExtensions(); }
        function onUnloadFinished() { browser.refreshExtensions(); }
    }

    // ---- downloads (shared by every window)
    function startDownload(d, priv) {
        var w = lastWindow();
        if (!d.downloadDirectory) d.downloadDirectory = Host.downloadsDir;
        d.accept();
        var item = { id: 0, download: d, name: d.downloadFileName, path: d.downloadDirectory + "/" + d.downloadFileName, url: d.url.toString(), state: "progress", total: d.totalBytes };
        // from a private window: shown while the browser is open, not written down
        if (!d.isSavePageDownload && !priv) item.id = Store.addDownload({ url: item.url, path: item.path, name: item.name, state: "progress" });
        downloads = [item].concat(downloads);
        d.isFinishedChanged.connect(function () {
            item.state = d.state === WebEngineDownloadRequest.DownloadCompleted ? "done"
                       : d.state === WebEngineDownloadRequest.DownloadCancelled ? "cancelled" : "failed";
            item.path = d.downloadDirectory + "/" + d.downloadFileName;
            if (item.id) Store.updateDownload(item.id, item.state, d.receivedBytes);
            downloads = downloads.slice();
            for (var i = 0; i < windows.length; i++) windows[i].downloadFinished(item);
        });
        if (w) w.downloadStarted(item);
    }
    function notify(n) {
        var w = lastWindow();
        if (w) w.toast(n.title, n.message);
        n.show();
    }

    // 2.2.2: Chrome's bookmarks come across by themselves every time Alloy Browser
    // opens (bookmarks only, quietly; Settings > "Bring bookmarks from Chrome").
    function syncBookmarks() {
        if (Store.setting("chromeBookmarks", true) === false) return;
        call(["bookmarks"], "", function (r) {
            if (r.ok && r.bookmarks > 0)
                for (var k = 0; k < windows.length; k++) windows[k].bookmarksChanged();
        });
    }

    Component.onCompleted: {
        Store.db();
        Store.endDownloads();
        Host.adblockSetEnabled(adblock);
        Host.adblockSetAllowed(adAllowed);
        syncBookmarks();
        addScripts(profile);
        plainAgent(profile);
        refreshExtensions();
        var urls = Host.startUrls;
        if (Host.startPrivate) openWindow(urls, true); else startNormal(urls);
    }
    // the first normal window: your tabs from last time, plus any address you opened
    function startNormal(urls) {
        var restore = Store.setting("startup", "continue") === "continue" ? Store.loadSession() : [];
        if (restore.length) {
            var w = openWindow([], false, restore);
            for (var i = 0; i < urls.length; i++) w.newTab(urls[i], { focus: true });
        } else {
            openWindow(urls, false);
        }
    }
}
