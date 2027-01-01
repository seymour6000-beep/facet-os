import QtQuick
import QtQuick.Shapes

// The metal block on the Bridge taskbar: the time in the middle, the day on its left, the
// weather on its right. It stands `rise` above the bar on an open desktop, and comes down
// level with it when a window or a panel needs the room (Taskbar.qml decides).
Item {
    id: block
    property string side: "center"       // "left", "center" or "right"
    property int barH: 62
    property real rise: 0
    property bool compact: false         // a narrow screen: just the time
    property date now: new Date()
    property bool warm: false            // the weather or the calendar is open
    signal timeHit()
    signal timeMenu()
    signal weatherHit()
    signal weatherMenu()
    signal hint(var item, string text)   // "" when the pointer leaves
    readonly property alias timeItem: timeArea
    readonly property alias weatherItem: weatherArea

    readonly property bool flatRight: side === "right"
    readonly property real lean: Math.round(barH * Theme.leanBy) + Math.round(rise * 0.5)        // one side's slope, at the foot
    readonly property real k: barH / 62                                      // small and large taskbars
    readonly property bool sky: !compact && Weather.enabled && Weather.has
    readonly property bool day: !compact && Theme.barOption("date") === "on"
    // one width whatever the time says, so it never jiggles
    readonly property real timeW: Math.ceil(widest.width) + (half.visible ? half.implicitWidth + 6 * k : 0)
    readonly property real wing: Math.max(day ? dayCol.width : 0, sky ? skyRow.width : 0)
    readonly property real gapW: 24 * k
    readonly property real inner: timeW + (day ? wing + gapW : 0) + (sky ? wing + gapW : 0)
    width: inner + lean + (flatRight ? 30 : lean) + 26 * k
    height: barH + rise
    readonly property real mid: (flatRight ? (width + lean - 14 * k) / 2 : width / 2) + ((day ? wing + gapW : 0) - (sky ? wing + gapW : 0)) / 2

    readonly property bool soft: GraphicsInfo.api === GraphicsInfo.Software
    function shape(o) {          // o: how much bigger, for the shadow
        var r = Theme.leanBy > 0 ? 9 : 26, w = width + o, h = height, l = lean, top = -o;
        var d = Math.hypot(l, h), ux = l / d, uy = h / d;
        var s = "M" + (-o) + " " + h + "L" + (l - ux * r - o).toFixed(1) + " " + (top + uy * r).toFixed(1) + "Q" + (l - o) + " " + top + " " + (l + r - o).toFixed(1) + " " + top;
        if (flatRight) return s + "H" + w + "V" + h + "Z";
        return s + "H" + (w - l - r).toFixed(1) + "Q" + (w - l) + " " + top + " " + (w - l + ux * r).toFixed(1) + " " + (top + uy * r).toFixed(1) + "L" + w + " " + h + "Z";
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: Qt.rgba(0.02, 0.05, 0.07, 0.10); PathSvg { path: block.shape(9) } }
        ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: Qt.rgba(0.02, 0.05, 0.07, 0.16); PathSvg { path: block.shape(5) } }
        ShapePath {
            strokeWidth: 1
            strokeColor: Theme.light ? "#ffffff" : Theme.glint
            fillGradient: LinearGradient {
                y1: 0
                y2: block.height
                GradientStop { position: 0; color: Theme.metalTop }
                GradientStop { position: 1; color: Theme.metalBottom }
            }
            PathSvg { path: block.shape(0) }
        }
    }
    // the brushing
    Grain { visible: !block.soft; anchors.fill: parent; slantLeft: block.lean; slantRight: block.flatRight ? 0 : -block.lean; strength: Theme.grain * 0.8; sheen: Theme.sheen * 0.6 }

    TextMetrics {
        id: widest
        font: clock.font
        text: Theme.clock24 ? "00:00" : "00:00"
    }
    component Word: Text { color: Theme.text; font.family: Theme.font; font.weight: Font.DemiBold; textFormat: Text.PlainText }

    // the day, then the time, then the weather
    Column {
        id: dayCol
        visible: block.day
        x: block.mid - block.timeW / 2 - block.gapW - width
        anchors.verticalCenter: parent.verticalCenter
        spacing: -1
        Word { anchors.right: parent.right; text: Qt.formatDateTime(block.now, "dddd"); font.pixelSize: Math.round(17 * block.k) }
        Word { anchors.right: parent.right; text: Qt.formatDateTime(block.now, "MMMM d"); color: Theme.dim; font.weight: Font.Medium; font.pixelSize: Math.round(16 * block.k) }
    }
    Word {
        id: clock
        anchors.verticalCenter: parent.verticalCenter
        x: block.mid - block.timeW / 2 + (Math.ceil(widest.width) - implicitWidth) / 2
        // the AM or PM is beside it, small
        text: Theme.clock24 ? Qt.formatDateTime(block.now, "HH:mm") : ((block.now.getHours() + 11) % 12 + 1) + Qt.formatDateTime(block.now, ":mm")
        font.weight: Font.Bold
        font.pixelSize: Math.round(46 * block.k + Math.min(block.rise, 32) * 0.4)
        font.features: { "tnum": 1 }
    }
    Word {
        id: half
        visible: !Theme.clock24
        x: clock.x + clock.implicitWidth + 6 * block.k
        anchors.baseline: clock.baseline
        text: block.now.getHours() < 12 ? "AM" : "PM"
        color: Theme.dim
        font.pixelSize: Math.round(16 * block.k)
    }
    Row {
        id: skyRow
        visible: block.sky
        x: block.mid + block.timeW / 2 + block.gapW
        anchors.verticalCenter: parent.verticalCenter
        spacing: 9 * block.k
        opacity: Weather.stale ? 0.6 : 1
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            facet: Weather.has ? "weather-" + Weather.data.current.icon : "weather-cloudy"
            size: Math.round(30 * block.k)
            tint: Weather.has ? Weather.tintOf(Weather.data.current.icon, !Theme.light) : Theme.text
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: -1
            Word { text: Weather.has ? Weather.data.current.temp + "°" : ""; font.pixelSize: Math.round(17 * block.k) }
            Word {
                visible: Theme.barOption("weather") === "full" && text !== ""
                text: Weather.has && Weather.data.place ? Weather.data.place : ""
                width: Math.min(implicitWidth, 110 * block.k)
                elide: Text.ElideRight
                color: Theme.dim
                font.weight: Font.Medium
                font.pixelSize: Math.round(16 * block.k)
            }
        }
    }
    // 3.3.0: a dot when there are notifications you haven't seen
    Rectangle {
        visible: Ui.notifyUnseen > 0
        x: clock.x + clock.implicitWidth + 2
        y: clock.y + 6 * block.k
        width: 10
        height: 10
        radius: 5
        color: Theme.accent
        border.width: 1.5
        border.color: "#ffffff"
    }

    component Area: MouseArea {
        id: a
        property string words: ""
        signal opened()
        signal menu()
        height: parent.height
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => { if (mouse.button === Qt.RightButton) menu(); else opened(); }
        onContainsMouseChanged: block.hint(a, containsMouse ? words : "")
        SlantBox {
            visible: a.containsMouse
            anchors.fill: parent
            anchors.margins: 7
            slant: 0
            round: 8
            metal: false
            color: Theme.over(a.pressed ? 0.12 : 0.07)
        }
    }
    Area {
        id: timeArea
        x: block.mid - block.timeW / 2 - (block.day ? block.wing + block.gapW : 0) - 12 * block.k
        width: block.timeW + (block.day ? block.wing + block.gapW : 0) + 24 * block.k
        words: Qt.formatDateTime(block.now, "dddd, MMMM d, yyyy")
        onOpened: block.timeHit()
        onMenu: block.timeMenu()
    }
    Area {
        id: weatherArea
        visible: block.sky
        x: skyRow.x - 12 * block.k
        width: skyRow.width + 24 * block.k
        words: Weather.has ? Weather.data.current.word + " · H " + Weather.data.high + "°  L " + Weather.data.low + "°" : ""
        onOpened: block.weatherHit()
        onMenu: block.weatherMenu()
    }
}
