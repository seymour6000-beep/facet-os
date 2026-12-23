import QtQuick
import QtQuick.Layouts

// 3.6.0: Settings > Storage. How full each drive is, and things you can
// safely clean up, each with its size and a Clean button.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    onShownChanged: if (shown) q.load(["storage"])
    readonly property var st: q.result || ({ disks: [], clean: [] })
    property string cleaning: ""

    function gb(b) {
        if (b < 0) return "";
        if (b >= 1e12) return (b / 1e12).toFixed(1) + " TB";
        if (b >= 1e9) return (b / 1e9).toFixed(b >= 1e11 ? 0 : 1) + " GB";
        if (b >= 1e6) return Math.round(b / 1e6) + " MB";
        if (b > 0) return "Less than 1 MB";
        return "Nothing to clean";
    }

    SysQuery {
        id: q
        onDone: sec.cleaning = ""
    }

    SectionNote { visible: q.busy && !q.result; text: "Adding things up…" }
    Repeater {
        model: sec.st.disks
        delegate: Rectangle {
            id: disk
            required property var modelData
            readonly property real frac: modelData.size > 0 ? Math.min(1, modelData.used / modelData.size) : 0
            Layout.fillWidth: true
            implicitHeight: 74
            color: Qt.rgba(1, 1, 1, 0.035)
            radius: Theme.cornerR(8, 0)
            border.width: 1
            border.color: Theme.edge
            Text {
                x: 16; y: 12
                textFormat: Text.PlainText
                text: disk.modelData.label
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: 16; y: 13
                text: sec.gb(disk.modelData.free) + " free of " + sec.gb(disk.modelData.size)
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 12
            }
            Rectangle {
                x: 16; y: 44
                width: parent.width - 32
                height: 10
                radius: 5
                color: Qt.rgba(1, 1, 1, 0.08)
                Rectangle {
                    width: Math.max(10, parent.width * disk.frac)
                    height: parent.height
                    radius: 5
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: disk.frac > 0.9 ? Theme.bad : Theme.accent }
                        GradientStop { position: 1; color: disk.frac > 0.9 ? Theme.warn : Theme.accent2 }
                    }
                }
            }
        }
    }

    SectionHeading { visible: sec.st.clean.length > 0; text: "Free up space" }
    Repeater {
        model: sec.st.clean
        delegate: SettingRow {
            required property var modelData
            Layout.fillWidth: true
            title: modelData.label + (modelData.bytes > 0 ? "  ·  " + sec.gb(modelData.bytes) : "")
            detail: modelData.detail
            action: sec.cleaning === modelData.id ? "Cleaning…" : (modelData.bytes === 0 ? "" : "Clean")
            onActivated: {
                if (sec.cleaning !== "") return;
                sec.cleaning = modelData.id;
                q.act(["storage", "clean", modelData.id]);
            }
        }
    }
}
