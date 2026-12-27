import QtQuick
import QtQuick.Layouts

// 4.0: Settings > About: what's inside this PC, in four tiles.
GridLayout {
    id: sec
    property bool shown: false
    onShownChanged: if (shown) q.load(["pc"])
    readonly property var pc: q.result || ({ cpu: "", threads: 0, gpu: "", memory: 0, disk: 0, free: 0 })
    readonly property var screenNow: Display.outputs.length > 0 ? Display.outputs[0].current : null

    columns: 2
    rowSpacing: 10
    columnSpacing: 10

    SysQuery { id: q; visible: false; Layout.preferredWidth: 0; Layout.preferredHeight: 0 }

    function size(b) { return b >= 1e12 ? (b / 1e12).toFixed(1) + " TB" : Math.round(b / 1e9) + " GB"; }

    Repeater {
        model: [
            { icon: "chip", label: "Processor", value: sec.pc.cpu, sub: sec.pc.threads > 0 ? sec.pc.threads + " threads" : "" },
            { icon: "gpu", label: "Graphics", value: sec.pc.gpu, sub: sec.screenNow ? sec.screenNow.w + " × " + sec.screenNow.h + " at " + Math.round(sec.screenNow.hz) + " Hz" : "" },
            { icon: "memory", label: "Memory", value: sec.pc.memory > 0 ? sec.pc.memory + " GB" : "", sub: "" },
            { icon: "drive", label: "Drive", value: sec.pc.disk > 0 ? sec.size(sec.pc.disk) : "", sub: sec.pc.disk > 0 ? sec.size(sec.pc.free) + " free" : "" }
        ]
        delegate: Rectangle {
            id: tile
            required property var modelData
            Layout.fillWidth: true
            Layout.preferredWidth: 100
            implicitHeight: 82
            radius: Theme.halo ? 0 : Theme.cornerR(16, 4)
            color: Theme.halo ? "transparent" : Theme.field
            border.width: Theme.halo ? 0 : 1
            border.color: Theme.edge
            Rectangle { visible: Theme.halo; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.rule }
            Rectangle {
                id: badge
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                width: 42
                height: 42
                radius: Theme.cornerR(12, 4)
                color: Theme.acc(0.16)
                border.width: 1
                border.color: Theme.lit(0.3)
                Icon { anchors.centerIn: parent; facet: tile.modelData.icon; size: 22; tint: Theme.accentLight }
            }
            Column {
                anchors.left: badge.right
                anchors.leftMargin: 14
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
                    text: tile.modelData.label
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 14
                }
                Text {
                    width: parent.width
                    text: tile.modelData.value || (q.busy ? "…" : "Not found")
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    visible: text !== ""
                    text: tile.modelData.sub
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 14
                    elide: Text.ElideRight
                }
            }
        }
    }
}
