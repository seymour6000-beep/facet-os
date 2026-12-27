import QtQuick
import QtQuick.Effects
import Quickshell

// Theme icon with fallbacks. Set `tint` to recolour monochrome (symbolic) icons.
Item {
    id: root

    property string name: ""
    property var names: []
    // Facet's own icon (1.2.0): a file in /usr/share/facet/icons, e.g. "power".
    // Falls back to the theme icons in name/names if it's missing.
    property string facet: ""
    property int size: 20
    property color tint: "transparent"
    property color ownInk: "transparent"     // Alloy: like tint, but only for our own line icons (other apps keep their colours)
    property string letter: ""
    property bool exact: false          // 4.4.1: this very colour (a warning's orange must not come out yellow)

    implicitWidth: size
    implicitHeight: size

    // 4.3: Alloy's own icons are drawn white: on a light theme they turn dark by themselves
    property bool overWall: false         // 5.0: on the desktop background: white on every theme, like the names under them
    readonly property bool own: (facet !== "" && facet !== failedFacet) || lined
    readonly property color paint: tint.a > 0 ? tint : ownInk.a > 0 && own ? ownInk : (Theme.light && !overWall && ((facet !== "" && facet !== failedFacet) || lined) ? Theme.text : "transparent")
    readonly property bool tinted: paint.a > 0
    // 4.0: an Alloy icon that fails to load falls back to the theme icon without
    // breaking the `facet` binding (3.x set facet to "", so an icon that changes,
    // like Wi-Fi strength, could stay stuck on the fallback for good).
    property string failedFacet: ""
    // 5.0: Alloy's own app, folder and file icons as bare lines (Settings > Theme &
    // colours > Icons): /usr/share/icons/Halo has the same names as the crystal ones.
    // Other apps keep their own icons.
    property bool noLine: false         // the line version didn't load: the crystal one then
    function lineOf(n) {
        var dir = Theme.iconStyle === "lines" && !noLine ? Theme.lineIcons[n] : undefined;
        return dir ? "file:///usr/share/icons/Halo/scalable/" + dir + "/" + n + ".svg" : "";
    }
    readonly property bool lined: String(resolved).indexOf("/icons/Halo/") > 0
    readonly property string resolved: {
        if (facet !== "" && facet !== failedFacet) return "file:///usr/share/facet/icons/" + facet + ".svg";
        var list = [];
        if (name) list.push(name);
        if (names) list = list.concat(names);
        for (var i = 0; i < list.length; i++) {
            var p = lineOf(list[i]);
            if (p) return p;
            try { p = Quickshell.iconPath(list[i], true); } catch (e) { p = ""; }
            if (p) return p;
        }
        // 3.0.1: an icon that can't be found shows a plain app icon, never the
        // black-and-pink "missing" square
        if (list.length > 0) {
            var generic = ["application-x-executable", "applications-other", "unknown"];
            for (var j = 0; j < generic.length; j++) {
                p = lineOf(generic[j]);
                if (p) return p;
                try { p = Quickshell.iconPath(generic[j], true); } catch (e2) { p = ""; }
                if (p) return p;
            }
        }
        return "";
    }

    Image {
        id: img
        anchors.fill: parent
        source: root.resolved
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        onStatusChanged: {
            if (status !== Image.Error) return;
            if (root.lined) root.noLine = true;
            else if (root.facet !== "") root.failedFacet = root.facet;
        }
        fillMode: Image.PreserveAspectFit
        smooth: true
        asynchronous: true
        visible: !root.tinted && status === Image.Ready
    }

    MultiEffect {
        anchors.fill: img
        source: img
        visible: root.tinted && img.status === Image.Ready
        colorization: 1.0
        colorizationColor: root.paint
        brightness: Theme.light || root.exact ? 0 : 1.0       // (it brightens the colour too: too pale on a light theme)
    }

    Text {
        anchors.centerIn: parent
        visible: img.status !== Image.Ready && root.letter !== ""
        text: root.letter
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: root.size * 0.6
        font.weight: Font.DemiBold
    }
}
