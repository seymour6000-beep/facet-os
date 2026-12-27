import QtQuick
import QtQuick.Layouts

// 4.0: Settings > Sound: one volume (a device or an app): mute button, slider, percent.
Rectangle {
    id: vr
    function audioOf(n) { return n && n.audio ? n.audio : null; }
    function vol(n) { var a = audioOf(n); return a ? a.volume : 0; }
    function setVol(n, v) {
        var a = audioOf(n);
        if (!a) return;
        a.muted = false;
        a.volume = Math.max(0, Math.min(1, v));
    }
    function toggleMute(n) { var a = audioOf(n); if (a) a.muted = !a.muted; }
    function isMuted(n) { var a = audioOf(n); return a ? a.muted : false; }
    property var node: null
    property string title: ""
    property var icons: []
    property string facetIcon: ""
    Layout.fillWidth: true
    implicitHeight: 64
    radius: Theme.halo ? 0 : Theme.cornerR(16, 4)
    color: Theme.halo ? "transparent" : Theme.field
    border.width: Theme.halo ? 0 : 1
    border.color: Theme.edge
    Rectangle { visible: Theme.halo; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.rule }
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 16
        spacing: 12
        IconButton {
            implicitWidth: 38
            implicitHeight: 38
            facet: vr.facetIcon !== "" ? (vr.isMuted(vr.node) ? "vol-muted" : vr.facetIcon) : ""
            icons: vr.facetIcon === "" ? vr.icons : []
            iconSize: vr.facetIcon !== "" ? 19 : 24
            tint: vr.facetIcon !== "" ? (vr.isMuted(vr.node) ? Theme.bad : Theme.text) : "transparent"
            opacity: vr.facetIcon === "" && vr.isMuted(vr.node) ? 0.45 : 1
            onClicked: vr.toggleMute(vr.node)
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: vr.title
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 16
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            FSlider {
                Layout.fillWidth: true
                value: vr.vol(vr.node)
                opacity: vr.isMuted(vr.node) ? 0.45 : 1
                onMoved: v => vr.setVol(vr.node, v)
            }
        }
        Text {
            Layout.preferredWidth: 44
            horizontalAlignment: Text.AlignRight
            text: vr.isMuted(vr.node) ? "Muted" : Math.round(vr.vol(vr.node) * 100) + "%"
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 15
            font.features: { "tnum": 1 }
        }
    }
}
