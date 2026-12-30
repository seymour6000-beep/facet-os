pragma Singleton

import QtQuick
import Quickshell

// 3.10.1: what picture a notification can show, best first. Fixes the black and
// pink "missing icon" squares (an icon name the icon theme doesn't have was
// still asked for) and finds the thumbnails Chrome and other Flatpak apps send:
// they may save them where only the app can see them, so the same file is also
// looked for in the app's folders the PC can see ($XDG_RUNTIME_DIR/app/<app id>
// and $XDG_RUNTIME_DIR/.flatpak/<app id>/tmp). Each entry: { src, picture } where
// picture means a real image (a video thumbnail…) rather than an app icon.
Singleton {
    id: pics

    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || ""

    function plainPath(s) {
        if (s.indexOf("file://") === 0) return decodeURIComponent(s.substring(7));
        return s.charAt(0) === "/" ? s : "";
    }
    function goodId(s) {
        // a Flatpak app id: letters, digits, dots, dashes and underscores only
        if (!s || s.length > 120 || s.indexOf(".") < 0) return false;
        for (var i = 0; i < s.length; i++) {
            var c = s.charAt(i);
            if (!((c >= "a" && c <= "z") || (c >= "A" && c <= "Z") || (c >= "0" && c <= "9") || c === "." || c === "-" || c === "_")) return false;
        }
        return true;
    }
    function iconOnly(name) {
        // an icon theme name, only if the theme really has it
        if (!name) return "";
        if (name.indexOf("image://icon/") === 0) name = name.substring(13);
        if (name.charAt(0) === "/" || name.indexOf("file:") === 0) return "";
        return Quickshell.iconPath(name, true) || "";
    }
    function sandboxed(add, id, p) {
        if (!runtime) return;
        var name = p.substring(p.lastIndexOf("/") + 1);
        add("file://" + runtime + "/app/" + id + "/" + name, true);
        add("file://" + runtime + "/.flatpak/" + id + p, true);
    }
    // 2.7: which app it's really from. A phone's come through KDE Connect, which says so in
    // hints: the app on the phone, and the phone's name.
    function hint(n, name) { var h = n && n.hints ? n.hints[name] : undefined; return h === undefined || h === null ? "" : String(h).trim(); }
    function app(n) { return n ? hint(n, "x-kde-display-appname") || n.appName || "" : ""; }
    function from(n) { return hint(n, "x-kde-origin-name"); }
    // one of Alloy's own icons, for an app that sent none
    function facet(n) {
        var t = (app(n) + " " + (n ? n.desktopEntry || "" : "")).toLowerCase();
        return /mail|outlook/.test(t) ? "mail" : /messag|sms|whatsapp|signal|telegram|discord|chat|slack|teams/.test(t) ? "chat" : /calendar/.test(t) ? "calendar"
             : /phone|dialer|call/.test(t) ? "phone" : /spotify|music/.test(t) ? "music" : /photo|camera/.test(t) ? "photo" : /steam|store|lutris/.test(t) ? "controller" : /youtube|video/.test(t) ? "video" : "bell";
    }
    function candidates(n) {
        var out = [], seen = {};
        function add(src, picture) {
            if (!src || seen[src]) return;
            seen[src] = true;
            out.push({ src: src, picture: picture });
        }
        if (!n) return out;
        var img = String(n.image || ""), appIcon = String(n.appIcon || ""), entry = String(n.desktopEntry || "");
        var ids = [entry, appIcon].filter(goodId);
        // 1. the picture the app sent (Chrome: the video thumbnail)
        if (img.indexOf("image://icon/") === 0) {
            var inner = img.substring(13);
            var p = plainPath(inner);
            if (p) {
                add("file://" + p, true);
                if (p.indexOf("/tmp/") === 0) for (var a = 0; a < ids.length; a++) sandboxed(add, ids[a], p);
            } else {
                add(iconOnly(inner), false);
            }
        } else if (img !== "") {
            var q = plainPath(img);
            if (q) {
                add("file://" + q, true);
                if (q.indexOf("/tmp/") === 0) for (var b = 0; b < ids.length; b++) sandboxed(add, ids[b], q);
            } else {
                add(img, true);   // image-data the app sent with the notification
            }
        }
        // 2. the app's own icon
        var ap = plainPath(appIcon);
        if (ap) add("file://" + ap, false);
        else add(iconOnly(appIcon), false);
        // 3. the icon of the app it says it is
        if (entry) {
            var de = DesktopEntries.byId(entry) || DesktopEntries.byId(entry + ".desktop");
            if (de && de.icon) add(iconOnly(de.icon), false);
            add(iconOnly(entry), false);
        }
        return out;
    }
}
