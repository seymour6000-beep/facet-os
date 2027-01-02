import QtQuick
import Quickshell
import Quickshell.Wayland

// 3.1: the Logbook (Greg picked it from mock-ups): your last delivery on a big plate, this
// week beside it, and every trip under that. Click a trip to see it. Truck.qml keeps it.
PanelWindow {
    id: win
    visible: Truck.open
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-logbook"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property int fullW: 2874
    readonly property int fullH: 960
    readonly property real fit: Math.min(1, (width - 60) / fullW, (height - Theme.barHeight - 60) / fullH)
    readonly property var trips: Truck.book ? Truck.book.trips : []
    property int pick: 0
    readonly property var trip: trips[pick] || null
    readonly property var week: trip && Truck.book.week[trip.game] ? Truck.book.week[trip.game] : { far: 0, trips: 0, pay: 0 }
    property bool sure: false
    property bool tablet: false              // 3.3: the metal plate shows the dashboard's address
    Component.onCompleted: keys.forceActiveFocus()
    onVisibleChanged: if (visible) { pick = 0; sure = false; tablet = false; keys.forceActiveFocus(); }
    onTripsChanged: if (pick >= trips.length) pick = 0
    function go(by) { if (trips.length === 0) return; pick = Math.max(0, Math.min(trips.length - 1, pick + by)); list.positionViewAtIndex(pick, ListView.Contain); }

    component Words: Text { textFormat: Text.PlainText; color: "#ffffff"; font.family: Theme.font; font.pixelSize: 33; font.weight: Font.DemiBold; elide: Text.ElideRight }
    component Small: Words { font.pixelSize: 31; font.weight: Font.Medium; color: "#dfe7ea" }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0.03, 0.06, 0.08, 0.42) }
    MouseArea { anchors.fill: parent; onClicked: Truck.open = false }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Truck.open = false
        Keys.onUpPressed: win.go(-1)
        Keys.onDownPressed: win.go(1)
    }

    Item {
        width: win.fullW
        height: win.fullH
        scale: win.fit
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round((parent.height - Theme.barHeight - height) / 2)
        MouseArea { anchors.fill: parent }

        // ── one trip ──
        GlassPlate {
            id: face
            width: 1500; height: 960
            kind: "picture"
            SlantPic { anchors.fill: parent; anchors.margins: 3; shade: 0.97; source: Theme.wallpaperFile(win.trip ? Truck.picture(win.trip) : "redrock", 1920, 1080) }
            Small {
                x: face.west(y + 20) + 40; y: 236
                text: win.trip ? "Delivered " + Truck.day(win.trip.when) : Truck.game ? Truck.game.name : "Logbook"
            }
            Words {
                x: face.west(y + 40) + 40; y: 282
                width: 940
                text: win.trip ? win.trip.from + " to " + win.trip.to : Truck.on ? "Nothing delivered yet" : "Keep a logbook"
                font.pixelSize: 74; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 40
                font.weight: Font.Bold
            }
            Words { visible: win.trip !== null; x: face.west(y + 60) + 40; y: 414; text: win.trip ? Truck.money(win.trip) : ""; font.pixelSize: 110; font.weight: Font.Bold; color: Theme.pal.light }
            Repeater {
                model: win.trip ? [Truck.many(win.trip.far) + (win.trip.miles ? " miles" : " km") + (win.trip.minutes > 0 ? " in " + Truck.time(win.trip.minutes) : ""), Truck.what(win.trip), Truck.fuel(win.trip)].filter(s => s !== "")
                    : !Truck.book ? [] : !Truck.game ? ["For American Truck Simulator and Euro Truck Simulator 2.", "Neither is installed on this PC."]
                    : Truck.on ? ["Finish a job in the game, and it's written down here.", "This opens by itself when you quit the game."]
                    : ["Alloy writes down every delivery: pay, miles, damage and fuel.", "It adds one small file to the game's folder.", "The game may ask about it the first time. Say OK."]
                Words {
                    required property string modelData
                    required property int index
                    x: face.west(y + 20) + 40
                    y: (win.trip ? 584 : 430) + index * 62
                    width: 1000
                    text: modelData
                    font.weight: Font.Medium
                }
            }
            Words { visible: Truck.error !== ""; x: face.west(y + 20) + 40; y: 746; width: 900; text: Truck.error; font.pixelSize: 26; color: "#ff9d6b" }
            Row {
                x: face.west(y + 32) + 40
                y: 820
                spacing: -4
                SlantKey { height: 64; visible: Truck.game !== null && !Truck.on; enabled: !Truck.busy; main: true; icon: "check"; text: "Turn it on"; onClicked: Truck.turn(true) }
                SlantKey { height: 64; visible: Truck.game !== null && Truck.on; main: true; icon: "play"; text: win.trip ? "Drive again" : "Drive"; onClicked: Truck.start() }
                SlantKey { height: 64; dark: true; visible: Truck.on; enabled: !Truck.busy; icon: "close"; text: win.sure ? "Yes, stop writing trips down" : "Turn it off"; onClicked: { if (!win.sure) { win.sure = true; return; } win.sure = false; Truck.turn(false); } }
            }
        }

        // ── this week ──
        GlassPlate {
            id: sum
            x: 1292; width: 1582; height: 420
            kind: "metal"
            Words { x: sum.west(60) + 60; y: 34; text: win.tablet ? "Dashboard on a tablet" : "This week"; font.pixelSize: 44; font.weight: Font.Bold; color: Theme.text }
            SlantKey { visible: Truck.on; anchors.right: parent.right; anchors.rightMargin: 60; y: 30; height: 62; icon: win.tablet ? "back" : "display"; text: win.tablet ? "This week" : "Dashboard"; onClicked: win.tablet = !win.tablet }
            Words { visible: win.tablet; x: sum.west(170) + 60; y: 122; text: !Truck.dash ? "Speed, fuel and your next stop" : Truck.dashAt || "This PC isn't on a network"; font.pixelSize: Truck.dash ? 84 : 52; font.weight: Font.Bold; color: Truck.dash ? Theme.accentLight : Theme.text }
            Small { visible: win.tablet; x: sum.west(250) + 60; y: 226; width: 1180; color: Theme.dim; text: !Truck.dash ? "Open a page on your Surface or phone while you drive. It only shows, it can't change anything." : Phone.home ? "Type that into the browser on your Surface. Tap the page to fill the screen." : "This network isn't marked as home yet, so other devices can't reach it." }
            Row {
                visible: win.tablet
                x: sum.west(340) + 60; y: 308
                spacing: 4
                SlantKey { height: 68; main: !Truck.dash; icon: Truck.dash ? "close" : "check"; text: Truck.dash ? "Turn it off" : "Turn it on"; onClicked: Truck.setDash(!Truck.dash) }
                SlantKey { visible: Truck.dash && !Phone.home; height: 68; main: true; icon: "home"; text: "This is my home network"; onClicked: { Phone.act(["home", "on"]); homeSoon.restart(); } }
                Timer { id: homeSoon; interval: 2500; onTriggered: Phone.refresh() }
            }
            Repeater {
                model: win.tablet ? [] : [[Truck.many(win.week.far), win.trip && !win.trip.miles ? "km" : "miles"], [String(win.week.trips), win.week.trips === 1 ? "delivery" : "deliveries"], [(win.trip ? win.trip.money : "$") + Truck.many(win.week.pay), "earned"]]
                Item {
                    id: figure
                    required property var modelData
                    required property int index
                    x: sum.west(190) + 60 + [0, 380, 640][index]; y: 134
                    Words { text: figure.modelData[0]; font.pixelSize: 88; font.weight: Font.Bold; color: Theme.text }
                    Small { x: -56; y: 112; text: figure.modelData[1]; color: Theme.dim }
                }
            }
        }

        // ── every trip ──
        GlassPlate {
            id: all
            x: 996; y: 440; width: 1642; height: 520
            kind: "dark"
            Words { visible: win.trips.length === 0; anchors.centerIn: parent; text: "Your trips will be listed here"; color: Theme.plateDim; font.weight: Font.Medium }
            ListView {
                cacheBuffer: 0      // see Launcher.qml: rows made ahead, in the background, can take the desktop down
                id: list
                y: 26
                width: parent.width
                height: parent.height - 52
                clip: true
                model: win.trips
                spacing: 10
                boundsBehavior: Flickable.StopAtBounds
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool on: win.pick === index
                    width: list.width
                    height: 108
                    // each lies on the plate's slant, wherever it's scrolled to
                    readonly property real into: all.west(26 + y - list.contentY + height)
                    SlantBox { id: back; x: row.into + 24; width: 1290; height: parent.height; slant: Math.round(height * 0.55); round: 9; metal: false; color: row.on ? Theme.accentOnDark : Qt.rgba(1, 1, 1, rowArea.containsMouse ? 0.17 : 0.09) }
                    Words { x: back.x + 80; width: 650; anchors.verticalCenter: parent.verticalCenter; text: row.modelData.from + " to " + row.modelData.to }
                    Small { x: back.x + 750; anchors.verticalCenter: parent.verticalCenter; text: Truck.many(row.modelData.far) + (row.modelData.miles ? " mi" : " km") }
                    Words { x: back.x + back.width - 80 - width; anchors.verticalCenter: parent.verticalCenter; text: Truck.money(row.modelData); color: row.on ? "#ffffff" : Theme.pal.light }
                    Accessible.role: Accessible.ListItem
                    Accessible.name: modelData.from + " to " + modelData.to
                    MouseArea { id: rowArea; x: back.x + 30; width: back.width - 60; height: parent.height; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.pick = row.index }
                }
            }
        }
    }
}
