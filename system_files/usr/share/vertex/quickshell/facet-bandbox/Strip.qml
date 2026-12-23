import QtQuick
import QtQuick.Layouts

// One player in the band: on/off, solo, volume and which instrument they play.
Rectangle {
    id: s
    property string name: ""
    property bool active: true
    property bool solo: false
    property real vol: 0.8
    property string instrument: ""
    property bool dimmed: false          // another part is soloed
    signal toggled(bool active)
    signal soloToggled(bool solo)
    signal volMoved(real v)
    signal pickInstrument(Item from)

    implicitHeight: 84
    radius: Theme.cornerR(12, 4)
    color: Theme.field
    border.width: 1
    border.color: Theme.edge
    opacity: s.active && !s.dimmed ? 1 : 0.6

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            FSwitch {
                checked: s.active
                onToggled: c => s.toggled(c)
            }
            Text {
                text: s.name
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 14
                font.weight: Font.DemiBold
                Layout.preferredWidth: 62
            }
            Pick {
                id: inst
                Layout.fillWidth: true
                implicitHeight: 28
                label: s.instrument
                onClicked: s.pickInstrument(inst)
            }
            Rectangle {
                implicitWidth: 28
                implicitHeight: 28
                radius: Theme.cornerR(8, 2)
                color: s.solo ? Theme.warn : (soloMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Theme.field)
                border.width: 1
                border.color: s.solo ? Theme.warn : Theme.edge
                Text {
                    anchors.centerIn: parent
                    text: "S"
                    color: s.solo ? "#1a1300" : Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 12
                    font.weight: Font.Bold
                }
                MouseArea {
                    id: soloMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: s.soloToggled(!s.solo)
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text {
                text: "Volume"
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 11
            }
            FSlider {
                Layout.fillWidth: true
                value: s.vol
                onMoved: v => s.volMoved(v)
            }
            Text {
                text: Math.round(s.vol * 100)
                color: Theme.dim
                font.family: Theme.mono
                font.pixelSize: 11
                Layout.preferredWidth: 26
                horizontalAlignment: Text.AlignRight
            }
        }
    }
}
