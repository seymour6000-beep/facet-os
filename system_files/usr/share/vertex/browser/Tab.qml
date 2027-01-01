import QtQuick
import QtWebEngine
import "store.js" as Store

// One tab: a web page (Qt WebEngine / Chromium), or one of the browser's own
// pages (vertex://newtab, history, bookmarks, passwords, downloads, settings).
// The web view is only created once the tab first goes to a website.
Item {
    id: tab
    property var win
    property var openerOf: null
    anchors.fill: parent
    visible: !!win && win.tab === tab
    property string page: "newtab"
    property bool pinned: false
    property bool everWeb: false
    property string pendingUrl: ""
    property bool typedNav: false
    property bool crashed: false
    property var certError: null
    property real zoom: 1
    property string lastVisit: ""
    property string lazyUrl: ""          // restored tab, loads when you first go to it
    property string lazyTitle: ""

    // sign-in forms on the page (see the user script in Browser.qml)
    property bool loginForm: false
    property bool loginHasPassword: false
    property string typedUser: ""
    property var pendingCred: null

    readonly property var view: webLoader.item
    readonly property string url: lazyUrl !== "" ? lazyUrl : page !== "" ? "vertex://" + page : (view && view.url.toString() !== "" ? view.url.toString() : pendingUrl)
    readonly property string title: lazyUrl !== "" ? (lazyTitle || Store.prettyUrl(lazyUrl)) : page !== "" ? pageTitle(page) : (view && view.title !== "" && view.title !== view.url.toString() ? view.title : (Store.prettyUrl(url) || "Loading…"))
    readonly property url icon: page === "" && view ? view.icon : (lazyUrl.indexOf("http") === 0 ? "image://favicon/" + lazyUrl : "")
    readonly property bool loading: page === "" && !!view && view.loading
    readonly property real progress: view ? view.loadProgress / 100 : 0
    readonly property bool audible: !!view && view.recentlyAudible
    readonly property bool muted: !!view && view.audioMuted
    readonly property bool secure: /^https:/.test(url)
    readonly property bool canBack: page === "" ? (!!view && view.canGoBack) : everWeb
    readonly property bool canForward: !!view && view.canGoForward && page === ""

    function pageTitle(p) {
        return ({ newtab: "New tab", history: "History", bookmarks: "Bookmarks", passwords: "Passwords",
                  downloads: "Downloads", settings: "Settings", extensions: "Extensions" })[p] || "Aphelion";
    }

    function wake() {
        if (lazyUrl === "") return;
        var u = lazyUrl;
        lazyUrl = "";
        load(u);
    }
    function load(u, typed) {
        if (!u) return;
        lazyUrl = "";
        var m = /^vertex:\/\/([a-z]+)/i.exec(u);
        if (m) {
            page = m[1].toLowerCase();
            return;
        }
        crashed = false;
        certError = null;
        typedNav = !!typed;
        pendingUrl = u;
        everWeb = true;
        page = "";
        view.url = u;
    }
    function back() {
        if (page !== "" && everWeb) { page = ""; return; }
        if (view) view.goBack();
    }
    function forward() { if (view) view.goForward(); }
    function reload(hard) {
        crashed = false;
        if (page !== "" || !view) return;
        if (hard) view.reloadAndBypassCache(); else view.reload();
    }
    function stop() { if (view) view.stop(); }
    function setZoom(z) {
        zoom = Math.max(0.25, Math.min(5, z));
        if (view) view.zoomFactor = zoom;
    }

    // Saved sign-ins: fill the form on this page (only the page's own site).
    function fill(username, password) {
        if (!view) return;
        view.runJavaScript("window.__vxFill && window.__vxFill(" + JSON.stringify(username) + "," + JSON.stringify(password) + ")",
                           WebEngineScript.ApplicationWorld);
    }
    function onScriptMessage(msg) {
        var o;
        try { o = JSON.parse(msg); } catch (e) { return; }
        if (o.t === "form") {
            loginForm = !!o.on;
            loginHasPassword = !!o.pw;
            if (o.on) win.offerSignIn(tab);
            else if (pendingCred) win.offerSave(tab);
        } else if (o.t === "user") {
            typedUser = String(o.u || "").slice(0, 300);
        } else if (o.t === "cred" && o.p) {
            pendingCred = { origin: (/^https?:\/\/[^\/?#]+/i.exec(url) || [""])[0], username: String(o.u || typedUser).slice(0, 300),
                            password: String(o.p).slice(0, 1000), at: Date.now(), from: url };
            credTimer.restart();
        }
    }
    Timer {
        id: credTimer
        interval: 2500
        onTriggered: if (tab.pendingCred && (tab.url !== tab.pendingCred.from || !tab.loginHasPassword)) tab.win.offerSave(tab)
    }

    // ---- the browser's own pages
    Loader {
        anchors.fill: parent
        active: tab.page !== ""
        visible: active
        source: tab.page === "" ? "" : ({ newtab: "NewTabPage.qml", history: "HistoryPage.qml", bookmarks: "BookmarksPage.qml",
                                           passwords: "PasswordsPage.qml", downloads: "DownloadsPage.qml",
                                           settings: "SettingsPage.qml", extensions: "SettingsPage.qml" })[tab.page] || "NewTabPage.qml"
        onLoaded: { item.tab = tab; item.win = tab.win; }
    }

    // ---- the web page
    Loader {
        id: webLoader
        anchors.fill: parent
        active: tab.everWeb
        visible: tab.page === ""
        sourceComponent: WebEngineView {
            id: v
            profile: tab.win.profile
            backgroundColor: Theme.page
            zoomFactor: tab.zoom
            settings.fullScreenSupportEnabled: true
            settings.focusOnNavigationEnabled: true
            settings.playbackRequiresUserGesture: false
            settings.pluginsEnabled: true
            settings.pdfViewerEnabled: true
            settings.dnsPrefetchEnabled: true
            settings.scrollAnimatorEnabled: true
            settings.screenCaptureEnabled: true
            settings.javascriptCanAccessClipboard: false
            settings.javascriptCanPaste: false

            onLoadingChanged: info => {
                if (info.status === WebEngineView.LoadSucceededStatus) {
                    var u = info.url.toString();
                    if (!tab.win.isPrivate && u !== tab.lastVisit) Store.addVisit(u, v.title, tab.typedNav);
                    tab.lastVisit = u;
                    tab.typedNav = false;
                    if (tab.pendingCred && u !== tab.pendingCred.from) tab.win.offerSave(tab);
                    tab.win.sessionChanged();
                }
                if (info.status === WebEngineView.LoadStartedStatus) {
                    tab.loginForm = false;
                    tab.loginHasPassword = false;
                }
            }
            onTitleChanged: if (!tab.win.isPrivate && title) Store.setTitle(url.toString(), title)
            onUrlChanged: tab.win.sessionChanged()
            onNewWindowRequested: request => tab.win.adoptNewWindow(tab, request)
            onFullScreenRequested: request => { request.accept(); tab.win.setContentFullScreen(request.toggleOn); }
            onContextMenuRequested: request => { request.accepted = true; tab.win.pageMenu(tab, request); }
            onJavaScriptDialogRequested: request => { request.accepted = true; tab.win.jsDialog(tab, request); }
            onLinkHovered: hoveredUrl => tab.win.hoverLink = hoveredUrl.toString()
            onFindTextFinished: result => tab.win.findResult = result
            onPdfPrintingFinished: (path, ok) => tab.win.pdfSaved(path, ok)
            onWindowCloseRequested: tab.win.closeTab(tab)
            onRenderProcessTerminated: (status, code) => { if (status !== WebEngineView.NormalTerminationStatus) tab.crashed = true; }
            onCertificateError: error => { error.defer(); tab.certError = error; }
            onJavaScriptConsoleMessage: (level, message, line, source) => {
                var t = tab.win.browser.token;
                if (message.indexOf(t) === 0) tab.onScriptMessage(message.slice(t.length));
            }
            Connections {
                target: v
                ignoreUnknownSignals: true
                // Qt 6.8+
                function onPermissionRequested(permission) { tab.win.askPermission(tab, permission, null); }
                // older Qt
                function onFeaturePermissionRequested(origin, feature) {
                    if (v.permissionRequested !== undefined) return;
                    tab.win.askPermission(tab, null, { origin: origin, feature: feature });
                }
            }
        }
        onLoaded: if (tab.pendingUrl) item.url = tab.pendingUrl
    }

    // ---- page crashed / connection not private
    Rectangle {
        anchors.fill: parent
        visible: tab.page === "" && (tab.crashed || tab.certError !== null)
        color: Theme.page
        Column {
            anchors.centerIn: parent
            spacing: 14
            width: Math.min(560, parent.width - 80)
            VIcon { name: tab.crashed ? "bug" : "shield-warn"; size: 44 }
            Text {
                text: tab.crashed ? "This page stopped working" : "This connection isn't private"
                color: Theme.text; font.family: Theme.font; font.pixelSize: 26; font.weight: Font.Bold
            }
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                color: Theme.dim; font.family: Theme.font; font.pixelSize: 16
                text: tab.crashed ? "Something on the page made it close. Reloading usually brings it back."
                                  : (Store.hostOf(tab.certError ? tab.certError.url.toString() : tab.url) + " didn't prove it's the real site (" + (tab.certError ? tab.certError.description : "") +
                                     "). Someone could be trying to read what you send it, like passwords or card numbers.")
            }
            Row {
                spacing: 10
                VButton {
                    primary: true
                    text: tab.crashed ? "Reload" : "Back to safety"
                    onClicked: {
                        if (tab.crashed) { tab.reload(); return; }
                        var e = tab.certError; tab.certError = null;
                        e.rejectCertificate();
                        if (tab.canBack) tab.back(); else tab.load("vertex://newtab");
                    }
                }
                VButton {
                    visible: !tab.crashed && tab.certError !== null && tab.certError.overridable
                    text: "Go on anyway (unsafe)"
                    danger: true
                    onClicked: { var e = tab.certError; tab.certError = null; e.acceptCertificate(); }
                }
            }
        }
    }
}
