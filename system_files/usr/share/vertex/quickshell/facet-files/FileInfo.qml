pragma Singleton
import QtQuick
import Quickshell

// What a file is, for Vertex Files and the Open and Save windows (5.1: they share it).
Singleton {
    readonly property string home: Quickshell.env("HOME") || "/"
    readonly property string trash: home + "/.local/share/Trash/files"
    readonly property var places: [
        { name: "Home", path: home, icons: ["user-home", "folder-home", "folder"] },
        { name: "Desktop", path: home + "/Desktop", icons: ["user-desktop", "folder-desktop", "folder"] },
        { name: "Documents", path: home + "/Documents", icons: ["folder-documents", "folder"] },
        { name: "Downloads", path: home + "/Downloads", icons: ["folder-download", "folder-downloads", "folder"] },
        { name: "Pictures", path: home + "/Pictures", icons: ["folder-pictures", "folder-images", "folder"] },
        { name: "Music", path: home + "/Music", icons: ["folder-music", "folder-sound", "folder"] },
        { name: "Videos", path: home + "/Videos", icons: ["folder-videos", "folder-video", "folder"] },
        { name: "Trash", path: trash, icons: ["user-trash", "trash-empty", "folder"] }
    ]

    function fileUrl(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/"); }
    // the parts of a path you can click: [{ label, path }]
    function crumbs(p) {
        var out = [];
        var start = p === home || p.indexOf(home + "/") === 0 ? home : "";
        out.push(start === home ? { label: "Home", path: home } : { label: "This PC", path: "/" });
        var rest = p.substring(start.length).split("/").filter(s => s !== "");
        var acc = start;
        for (var i = 0; i < rest.length; i++) { acc += "/" + rest[i]; out.push({ label: rest[i], path: acc }); }
        return out;
    }
    function kindOf(name, isDir) {
        if (isDir) return "Folder";
        var e = ext(name);
        var k = { jpg: "Picture", jpeg: "Picture", png: "Picture", webp: "Picture", gif: "Picture", bmp: "Picture", svg: "Picture", heic: "Picture", avif: "Picture",
                  mp4: "Video", mkv: "Video", webm: "Video", mov: "Video", avi: "Video",
                  mp3: "Music", flac: "Music", ogg: "Music", wav: "Music", m4a: "Music", opus: "Music",
                  pdf: "PDF document", doc: "Word document", docx: "Word document", odt: "Document", rtf: "Document", txt: "Text",
                  xls: "Spreadsheet", xlsx: "Spreadsheet", ods: "Spreadsheet", csv: "Spreadsheet", ppt: "Presentation", pptx: "Presentation",
                  zip: "Archive", tar: "Archive", gz: "Archive", xz: "Archive", "7z": "Archive", rar: "Archive",
                  sh: "Script", py: "Script", desktop: "App shortcut", exe: "Windows program", iso: "Disc image", bbox: "BandBox song" }[e];
        return k || (e ? e.toUpperCase() + " file" : "File");
    }
    function ext(name) { var i = name.lastIndexOf("."); return i > 0 ? name.substring(i + 1).toLowerCase() : ""; }
    function iconsFor(name, isDir, p) {
        if (isDir) {
            for (var i = 0; i < places.length; i++) if (places[i].path === p) return places[i].icons;
            return ["folder"];
        }
        var k = kindOf(name, false);
        var m = { "Picture": ["image-x-generic"], "Video": ["video-x-generic"], "Music": ["audio-x-generic"],
                  "PDF document": ["application-pdf", "x-office-document"], "Word document": ["x-office-document"], "Document": ["x-office-document"],
                  "Text": ["text-x-generic"], "Spreadsheet": ["x-office-spreadsheet"], "Presentation": ["x-office-presentation"],
                  "Archive": ["package-x-generic", "application-x-archive"], "Script": ["text-x-script", "text-x-generic"],
                  "Disc image": ["media-optical", "application-x-cd-image"], "BandBox song": ["application-x-bandbox", "audio-x-generic"] }[k];
        return (m || []).concat(["text-x-generic", "unknown"]);
    }
    function isPicture(name) { return kindOf(name, false) === "Picture" && ext(name) !== "heic"; }
    function human(n) {
        if (n < 1024) return n + " B";
        var u = ["KB", "MB", "GB", "TB"], i = -1;
        do { n /= 1024; i++; } while (n >= 1024 && i < u.length - 1);
        return (n >= 100 ? Math.round(n) : n.toFixed(1)) + " " + u[i];
    }
    function when(d) {
        var t = d instanceof Date ? d : new Date(d * 1000);
        var now = new Date();
        if (t.toDateString() === now.toDateString()) return "Today " + Qt.formatTime(t, Theme.timeFormat);
        return Qt.formatDate(t, t.getFullYear() === now.getFullYear() ? "MMM d" : "MMM d, yyyy");
    }
}
