import QtQuick

// The clock in the curve of the line of light (BarBridge.qml, and StartSheet.qml when Start
// has lifted it): the time, with the day and the weather under it. It stands `rise` above the
// bar on an open desktop, and comes down level with it when a window or a panel needs the room
// (Taskbar.qml decides).
Item {
    id: block
    property string side: "center"       // "left", "center" or "right"
    property int barH: 80
    property real rise: 0
    property bool compact: false         // a narrow screen: just the time
    property date now: new Date()
    signal timeHit()
    signal timeMenu()
    signal weatherHit()
    signal weatherMenu()
    signal hint(var item, string text)   // "" when the pointer leaves
    readonly property alias timeItem: timeArea
    readonly property alias weatherItem: weatherArea

    readonly property real lean: 84                      // one side of the curve (LightLine's slope)
    property bool floats: false          // on a piece that floats: a little smaller, so it clears the edge
    readonly property real k: Math.min(1, barH / 80) * (floats ? 0.88 : 1)     // small taskbars
    readonly property bool sky: !compact && Weather.enabled && Weather.has
    readonly property bool day: !compact && Theme.barOption("date") === "on"
    // one width whatever the time says, so it never jiggles
    readonly property real timeW: Math.ceil(widest.width) + (half.visible ? half.implicitWidth + 7 * k : 0)
    readonly property real inner: Math.max(timeW, under.width)
    width: Math.max(300 * k, inner + 28) + lean * 2 * (compact ? 0.3 : 0.86)
    height: barH + rise
    readonly property real mid: width / 2

    TextMetrics { id: widest; font: clock.font; text: "00:00" }
    component Word: Text { color: Theme.plateText; font.family: Theme.font; font.weight: Font.DemiBold; textFormat: Text.PlainText }

    Column {
        id: face
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round((block.height - height) / 2 + (block.rise > 4 ? 1 : floats ? 0 : 2))
        spacing: Math.round(block.rise * 0.06) - 2
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: block.timeW
            height: clock.implicitHeight
            Word {
                id: clock
                x: (Math.ceil(widest.width) - implicitWidth) / 2
                // the AM or PM is beside it, small
                text: Theme.clock24 ? Qt.formatDateTime(block.now, "HH:mm") : ((block.now.getHours() + 11) % 12 + 1) + Qt.formatDateTime(block.now, ":mm")
                font.pixelSize: Math.round(39 * block.k + Math.min(block.rise, 44) * 0.24)
                font.letterSpacing: -0.5
                font.features: { "tnum": 1 }
            }
            Word {
                id: half
                visible: !Theme.clock24
                x: clock.x + clock.implicitWidth + 7 * block.k
                anchors.baseline: clock.baseline
                text: block.now.getHours() < 12 ? "AM" : "PM"
                color: Theme.plateDim
                font.pixelSize: Math.round(17 * block.k)
            }
            // a dot when there are notifications you haven't seen
            Rectangle {
                visible: Ui.notifyUnseen > 0
                x: clock.x - 17
                y: clock.y + clock.height / 2 - 4
                width: 9
                height: 9
                radius: 4.5
                color: Theme.accentMid
            }
        }
        Row {
            id: under
            visible: block.day || block.sky
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 9 * block.k
            Word { visible: block.day; anchors.verticalCenter: parent.verticalCenter; text: Qt.formatDateTime(block.now, "dddd, MMMM d"); color: Theme.plateDim; font.weight: Font.Medium; font.pixelSize: Math.round(17 * block.k) }
            Row {
                id: skyRow
                visible: block.sky
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5 * block.k
                opacity: Weather.stale ? 0.6 : 1
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    facet: Weather.has ? "weather-" + Weather.data.current.icon : "weather-cloudy"
                    size: Math.round(19 * block.k)
                    tint: Weather.has ? Weather.tintOf(Weather.data.current.icon, true) : Theme.plateText
                }
                Word { anchors.verticalCenter: parent.verticalCenter; text: Weather.has ? Weather.data.current.temp + "°" : ""; font.pixelSize: Math.round(17 * block.k) }
                Word {
                    visible: Theme.barOption("weather") === "full" && text !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: Weather.has && Weather.data.place ? Weather.data.place : ""
                    width: Math.min(implicitWidth, 120 * block.k)
                    elide: Text.ElideRight
                    color: Theme.plateDim
                    font.weight: Font.Medium
                    font.pixelSize: Math.round(17 * block.k)
                }
            }
        }
    }

    component Area: MouseArea {
        id: a
        property string words: ""
        signal opened()
        signal menu()
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => { if (mouse.button === Qt.RightButton) menu(); else opened(); }
        onContainsMouseChanged: block.hint(a, containsMouse ? words : "")
    }
    Area {
        id: timeArea
        x: block.lean * 0.5
        width: parent.width - x * 2
        height: parent.height
        words: Qt.formatDateTime(block.now, "dddd, MMMM d, yyyy")
        onOpened: block.timeHit()
        onMenu: block.timeMenu()
    }
    Area {
        id: weatherArea
        visible: block.sky
        x: face.x + under.x + skyRow.x - 6
        y: face.y + under.y - 6
        width: skyRow.width + 16
        height: parent.height - y
        words: Weather.has ? Weather.data.current.word + " · H " + Weather.data.high + "°  L " + Weather.data.low + "°" : ""
        onOpened: block.weatherHit()
        onMenu: block.weatherMenu()
    }
}
