import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Weather flyout (1.6.0): springs up from the taskbar's weather item. Now,
// feels-like, wind and rain/snow chance; the next 12 hours; the next 5 days.
PanelWindow {
    id: win

    visible: Ui.weatherOpen && (Weather.has || Weather.alerts.length > 0)
    screen: Ui.flyoutScreen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    BackgroundEffect.blurRegion: Theme.glass && visible ? card.glassArea : null
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-weather"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    readonly property var d: Weather.data
    readonly property var cur: d ? d.current : null
    // the coldest and warmest of the days shown
    readonly property var week: {
        var l = d && d.daily ? d.daily : [], lo = 99, hi = -99;
        for (var i = 0; i < l.length; i++) { lo = Math.min(lo, l[i].lo); hi = Math.max(hi, l[i].hi); }
        return { min: lo, max: hi };
    }

    onVisibleChanged: if (visible) keys.forceActiveFocus()

    // Click anywhere else to close (no darkening).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: Ui.weatherOpen = false
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Ui.weatherOpen = false
    }

    LiftCard {          // 5.0: rises out of the taskbar's line of light
        id: card
        standoff: 10
        strong: true
        revealed: win.visible
        revealOrigin: Item.BottomRight
        radius: Theme.radius
        width: 520
        height: body.implicitHeight + 40
        x: Math.max(Theme.gap, Math.min(win.width - width - (lifted ? 34 : Theme.gap), (Ui.weatherRight > 0 ? Ui.weatherRight : win.width) - width + 8))
        y: win.height - Theme.barHeight - Theme.gap - height - gap

        MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }

        ColumnLayout {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 20
            spacing: 16

            // Place + updated
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Icon { facet: "place"; size: 16; tint: Theme.dim }
                Text {
                    Layout.fillWidth: true
                    text: win.d ? win.d.place + (win.d.region !== "" ? ", " + win.d.region : "") : ""
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 15
                    elide: Text.ElideRight
                }
                Text {
                    text: (Weather.stale ? "Offline · updated " : "Updated ") + Weather.updatedText
                    color: Weather.stale ? Theme.warn : Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 14
                }
            }

            // 4.4.1: warnings for your town, worst first. Click one for all of it.
            Repeater {
                model: Weather.alerts.slice(0, 3)
                delegate: Rectangle {
                    id: al
                    required property var modelData
                    required property int index
                    readonly property color ink: Weather.alertColor(modelData)
                    property bool all: false
                    Layout.fillWidth: true
                    implicitHeight: alCol.implicitHeight + 24
                    radius: Theme.cornerR(12)
                    color: Qt.rgba(ink.r, ink.g, ink.b, 0.12)
                    border.width: 1
                    border.color: Qt.rgba(ink.r, ink.g, ink.b, 0.5)
                    Rectangle { x: 0; y: 10; width: 3; height: parent.height - 20; radius: 1.5; color: al.ink }
                    ColumnLayout {
                        id: alCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        anchors.leftMargin: 16
                        spacing: 4
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Icon { facet: "warning"; size: 18; tint: al.ink; exact: true }
                            Text { Layout.fillWidth: true; text: al.modelData.title; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold; elide: Text.ElideRight }
                            Text { text: al.modelData.when || ""; textFormat: Text.PlainText; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: al.all ? al.modelData.text : String(al.modelData.text || "").replace(/\s*\n\s*/g, " ")
                            textFormat: Text.PlainText
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 15
                            wrapMode: Text.WordWrap
                            maximumLineCount: al.all ? 10 : 3
                            elide: Text.ElideRight
                        }
                        Text {
                            visible: al.all
                            text: "Open on weather.gc.ca ›"
                            color: Theme.accentLight
                            font.family: Theme.font
                            font.pixelSize: 14
                            MouseArea { anchors.fill: parent; anchors.margins: -6; z: 2; cursorShape: Qt.PointingHandCursor; onClicked: { Ui.weatherOpen = false; Ui.run(["facet-chrome", String(Weather.alertInfo.url)]); } }
                        }
                    }
                    MouseArea { anchors.fill: parent; z: -1; cursorShape: Qt.PointingHandCursor; onClicked: al.all = !al.all }
                }
            }
            Text {
                visible: Weather.alertsUnknown
                Layout.fillWidth: true
                text: "Couldn't check for storm warnings. See weather.gc.ca."
                color: Theme.warn
                font.family: Theme.font
                font.pixelSize: 14
                wrapMode: Text.WordWrap
            }

            // Now
            RowLayout {
                Layout.fillWidth: true
                spacing: 18
                Icon {
                    facet: win.cur ? "weather-" + win.cur.icon : "weather-cloudy"
                    size: 72
                    tint: win.cur ? Weather.tintOf(win.cur.icon) : Theme.text
                }
                ColumnLayout {
                    spacing: 0
                    Text {
                        text: win.cur ? win.cur.temp + Weather.unitMark : ""
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 44
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                    }
                    Text {
                        text: win.cur ? win.cur.word + "  ·  H " + win.d.high + "°  L " + win.d.low + "°" : ""
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 16
                    }
                }
                Item { Layout.fillWidth: true }
                ColumnLayout {
                    spacing: 7
                    Repeater {
                        model: win.cur ? [
                            { icon: "feels", text: "Feels like " + win.cur.feels + "°" },
                            { icon: "wind", text: win.cur.wind + " " + win.cur.windUnit + (win.cur.windDir !== "" ? " " + win.cur.windDir : "") },
                            { icon: "droplet", text: win.cur.pop + "% chance of " + (/snow|sleet/.test(win.cur.icon) || win.cur.temp <= (win.d.unit === "f" ? 28 : -2) ? "snow" : "rain") }
                        ] : []
                        delegate: RowLayout {
                            required property var modelData
                            spacing: 7
                            Icon { facet: modelData.icon; size: 15; tint: Theme.dim }
                            Text {
                                text: modelData.text
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 15
                            }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.edge }

            // Next 12 hours
            Text {
                text: "Next 12 hours"
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }
            Row {
                Layout.fillWidth: true
                spacing: 0
                Repeater {
                    model: win.d ? win.d.hourly : []
                    delegate: Column {
                        required property var modelData
                        width: (card.width - 40) / Math.max(1, win.d.hourly.length)
                        spacing: 5
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.label
                            color: modelData.label === "Now" ? Theme.text : Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                        Icon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            facet: "weather-" + modelData.icon
                            size: 22
                            tint: Weather.tintOf(modelData.icon)
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.temp + "°"
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.pop >= 20 ? modelData.pop + "%" : " "
                            color: Theme.accentLight
                            font.family: Theme.font
                            font.pixelSize: 11
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.edge }

            // Next 5 days
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Repeater {
                    model: win.d ? win.d.daily : []
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 12
                        Text {
                            Layout.preferredWidth: 58
                            text: modelData.label
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 15
                            font.weight: modelData.label === "Today" ? Font.DemiBold : Font.Normal
                        }
                        Icon { facet: "weather-" + modelData.icon; size: 20; tint: Weather.tintOf(modelData.icon) }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.word + (modelData.pop >= 20 ? "  ·  " + modelData.pop + "%" : "")
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 15
                            elide: Text.ElideRight
                        }
                        // 4.0: the day's low to high, on one scale for the five days
                        Text {
                            Layout.preferredWidth: 30
                            horizontalAlignment: Text.AlignRight
                            text: modelData.lo + "°"
                            color: Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 15
                            font.features: { "tnum": 1 }
                        }
                        Item {
                            id: span
                            implicitWidth: 110
                            implicitHeight: 6
                            readonly property real per: width / Math.max(1, win.week.max - win.week.min)
                            Rectangle { anchors.fill: parent; radius: Theme.cornerR(3); color: Theme.over(0.07) }
                            Rectangle {
                                x: (modelData.lo - win.week.min) * span.per
                                width: Math.max(6, (modelData.hi - modelData.lo) * span.per)
                                height: parent.height
                                radius: Theme.cornerR(3)
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: Theme.accent }
                                    GradientStop { position: 1; color: Theme.accent2 }
                                }
                            }
                        }
                        Text {
                            Layout.preferredWidth: 30
                            horizontalAlignment: Text.AlignRight
                            text: modelData.hi + "°"
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                    }
                }
            }

            Text {
                Layout.alignment: Qt.AlignRight
                text: "Weather settings"
                color: setMouse.containsMouse ? Theme.text : Theme.accentLight
                font.family: Theme.font
                font.pixelSize: 14
                MouseArea {
                    id: setMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Ui.openSettings("weather")
                }
            }
        }
    }
}
