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
    property string letter: ""

    implicitWidth: size
    implicitHeight: size

    readonly property bool tinted: tint.a > 0
    // 4.0: a Vertex icon that fails to load falls back to the theme icon without
    // breaking the `facet` binding (3.x set facet to "", so an icon that changes,
    // like Wi-Fi strength, could stay stuck on the fallback for good).
    property string failedFacet: ""
    readonly property string resolved: {
        if (facet !== "" && facet !== failedFacet) return "file:///usr/share/facet/icons/" + facet + ".svg";
        var list = [];
        if (name) list.push(name);
        if (names) list = list.concat(names);
        for (var i = 0; i < list.length; i++) {
            var p = "";
            try { p = Quickshell.iconPath(list[i], true); } catch (e) { p = ""; }
            if (p) return p;
        }
        // 3.0.1: an icon that can't be found shows a plain app icon, never the
        // black-and-pink "missing" square
        if (list.length > 0) {
            var generic = ["application-x-executable", "applications-other", "unknown"];
            for (var j = 0; j < generic.length; j++) {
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
        onStatusChanged: if (status === Image.Error && root.facet !== "") root.failedFacet = root.facet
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
        colorizationColor: root.tint
        brightness: 1.0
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
