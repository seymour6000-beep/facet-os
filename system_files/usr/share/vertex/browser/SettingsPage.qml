import QtQuick
import "store.js" as Store

PageShell {
    id: sp
    eyebrow: tab && tab.page === "extensions" ? "Extensions" : "Browser"
    heading: tab && tab.page === "extensions" ? "Extensions" : "Make the web yours"
    sub: tab && tab.page === "extensions" ? "The ones you had in Chrome, working here too." : "Search, start-up, what came over from Chrome, and your privacy."
    property var engine: Store.engine()
    property string startup: Store.setting("startup", "continue")
    property var lastImport: win ? win.browser.lastImport : null
    property bool isDefault: false
    property string confirmWhat: ""
    readonly property string chromium: (/Chrome\/([\d.]+)/.exec(win ? win.profile.httpUserAgent : "") || ["", "?"])[1]

    Component.onCompleted: {
        if (win) win.browser.call(["is-default"], "", function (r) { sp.isDefault = !!r.isDefault; });
        if (tab && tab.page === "extensions") Qt.callLater(function () { sp.children[0].contentY = 0; });
    }

    Column {
        width: parent.width
        spacing: 0

        // ---- everyday
        Column {
            visible: sp.tab && sp.tab.page !== "extensions"
            width: parent.width
            SettingRow {
                title: "Default browser"
                sub: sp.isDefault ? "Links you click in other apps open here." : "Links from other apps open in another browser."
                VButton {
                    text: sp.isDefault ? "It's the default" : "Make Vertex Browser the default"
                    primary: !sp.isDefault
                    on: !sp.isDefault
                    onClicked: sp.win.browser.call(["make-default"], "", function (r) { sp.isDefault = !!r.isDefault; })
                }
            }
            SettingRow {
                title: "Search engine"
                sub: "Used when you type something that isn't an address."
                VButton {
                    id: engBtn
                    text: sp.engine.name + "  ▾"
                    onClicked: {
                        var p = engBtn.mapToItem(sp.win.contentItem, engBtn.width - 300, engBtn.height + 4);
                        sp.win.menu.open(Store.engines().map(e => ({ text: e.name, checked: e.url === sp.engine.url,
                            action: function () { Store.setSetting("engine", e); sp.engine = e; } })), "Search with", p.x, p.y);
                    }
                }
            }
            SettingRow {
                title: "When Vertex Browser starts"
                sub: sp.startup === "continue" ? "Your tabs from last time come back (they load when you go to them)." : "A new tab, every time."
                Row {
                    spacing: 6
                    VButton { text: "Continue where I left off"; primary: sp.startup === "continue"; onClicked: { sp.startup = "continue"; Store.setSetting("startup", "continue"); } }
                    VButton { text: "New tab"; primary: sp.startup === "newtab"; onClicked: { sp.startup = "newtab"; Store.setSetting("startup", "newtab"); } }
                }
            }
            SettingRow {
                title: "Bookmarks bar"
                sub: "Under the address bar. Ctrl+Shift+B shows or hides it."
                VSwitch { checked: sp.win ? sp.win.showBookmarks : true; onToggled: v => { if (sp.win.showBookmarks !== v) sp.win.toggleBookmarksBar(); } }
            }
            SettingRow {
                title: "Bring bookmarks from Chrome"
                sub: "Every time Vertex Browser opens, your Chrome bookmarks come across by themselves. Your own Vertex bookmarks stay as they are."
                VSwitch { checked: Store.setting("chromeBookmarks", true) !== false; onToggled: v => { Store.setSetting("chromeBookmarks", v); if (v && sp.win) sp.win.browser.syncBookmarks(); } }
            }
            SettingRow {
                title: "Bring everything from Chrome"
                sub: {
                    if (!sp.lastImport) return "Bookmarks, passwords, sign-ins, history, open tabs, search engine and extensions.";
                    var c = sp.lastImport.counts || {};
                    return "Brought over " + new Date(sp.lastImport.time).toLocaleDateString(Qt.locale(), "MMMM d") + ": " +
                           (c.bookmarks || 0) + " bookmarks, " + (c.passwords || 0) + " passwords, " + (c.history || 0) + " pages of history. " +
                           "Do it again any time to top up; nothing is doubled.";
                }
                VButton { text: sp.lastImport ? "Bring it over again" : "Bring it over"; icon: "import"; primary: !sp.lastImport; onClicked: sp.win.openImport() }
            }
            SettingRow {
                title: "Passwords"
                sub: "Saved in your PC's keyring. Vertex offers to save new ones when you sign in."
                VButton { text: "Manage passwords"; icon: "key"; onClicked: sp.win.openPage("passwords") }
            }

            Text { topPadding: 34; bottomPadding: 4; text: "PRIVACY"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 1.3 }
            SettingRow {
                title: "Block ads and trackers"
                sub: sp.win ? (Host.adblockListSize() + " known ad and tracker sites are blocked. Turn it off for one site with the shield next to the address bar.") : ""
                VSwitch { checked: sp.win ? sp.win.browser.adblock : true; onToggled: v => { if (sp.win) sp.win.browser.adblock = v; } }
            }
            SettingRow {
                title: "Clear browsing history"
                sub: "The list of pages you've visited."
                VButton { text: "Clear history"; danger: true; onClicked: sp.confirmWhat = "history" }
            }
            SettingRow {
                title: "Clear cookies and site data"
                sub: "Signs you out of websites, including the sign-ins that came from Chrome."
                VButton { text: "Clear cookies"; danger: true; onClicked: sp.confirmWhat = "cookies" }
            }
            SettingRow {
                title: "Clear cached pictures and files"
                sub: "Frees up space. Pages may load a little slower the first time after."
                VButton { text: "Clear cache"; onClicked: { sp.win.profile.clearHttpCache(); sp.win.toast("Cache cleared", ""); } }
            }
            Item {
                visible: sp.confirmWhat !== ""
                width: parent.width; height: 64
                CutRect { anchors.fill: parent; cut: 12; fill: Qt.rgba(0.97, 0.44, 0.44, 0.10); stroke: Qt.rgba(0.97, 0.44, 0.44, 0.4) }
                Text {
                    x: 20; anchors.verticalCenter: parent.verticalCenter
                    text: sp.confirmWhat === "cookies" ? "Sign out of every website and clear their data?" : "Clear all browsing history?"
                    color: Theme.text; font.family: Theme.font; font.pixelSize: 14
                }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                    VButton { text: "Cancel"; onClicked: sp.confirmWhat = "" }
                    VButton {
                        primary: true
                        text: "Clear"
                        onClicked: {
                            if (sp.confirmWhat === "cookies") Host.clearCookies(sp.win.profile); else Store.clearHistory();
                            sp.win.toast(sp.confirmWhat === "cookies" ? "Cookies cleared" : "History cleared", "");
                            sp.confirmWhat = "";
                        }
                    }
                }
            }
        }

        // ---- extensions
        Text { visible: sp.tab && sp.tab.page !== "extensions"; topPadding: 34; bottomPadding: 4; text: "EXTENSIONS"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 1.3 }
        Text {
            visible: !!sp.win && !sp.win.browser.extensionsSupported
            width: parent.width
            wrapMode: Text.Wrap
            topPadding: 12
            text: "Extensions need a newer web engine (Qt WebEngine 6.10) than this PC has right now. They'll switch on by themselves after a Bazzite update brings it."
            color: Theme.dim; font.family: Theme.font; font.pixelSize: 13
        }
        Text {
            visible: !!sp.win && sp.win.browser.extensionsSupported && sp.win.browser.extensions.length === 0
            width: parent.width
            wrapMode: Text.Wrap
            topPadding: 12
            text: "No extensions yet. Bring them over from Chrome in one go with \"Bring everything from Chrome\"."
            color: Theme.dim; font.family: Theme.font; font.pixelSize: 13
        }
        Repeater {
            model: sp.win ? sp.win.browser.extensions : []
            delegate: SettingRow {
                required property var modelData
                title: modelData.name
                sub: modelData.error ? "Didn't load: " + modelData.error : (modelData.popup ? "Has a button in the toolbar." : "Works in the background on pages.")
                Row {
                    spacing: 12
                    VSwitch {
                        anchors.verticalCenter: parent.verticalCenter
                        checked: modelData.enabled
                        onToggled: v => { sp.win.profile.extensionManager.setExtensionEnabled(modelData.info, v); sp.win.browser.refreshExtensions(); }
                    }
                    VButton { text: "Remove"; danger: true; onClicked: sp.win.profile.extensionManager.uninstallExtension(modelData.info) }
                }
            }
        }
        Text {
            visible: !!sp.win && sp.win.browser.extensionsSupported
            width: parent.width
            wrapMode: Text.Wrap
            topPadding: 14
            text: "Extensions here run on the same engine as Chrome, but a few of Chrome's extension features aren't there yet, so the odd one may only partly work."
            color: Theme.faint; font.family: Theme.font; font.pixelSize: 12
        }

        Text { visible: sp.tab && sp.tab.page !== "extensions"; topPadding: 34; bottomPadding: 8; text: "ABOUT"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 1.3 }
        Text {
            visible: sp.tab && sp.tab.page !== "extensions"
            text: "Vertex Browser " + (sp.win ? sp.win.browser.version : "") + "  ·  Chromium " + sp.chromium + " (Qt WebEngine)"
            color: Theme.dim; font.family: Theme.font; font.pixelSize: 13
        }
    }
}
