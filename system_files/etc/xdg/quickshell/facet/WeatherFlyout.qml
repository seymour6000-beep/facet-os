import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Weather flyout (1.6.0): springs up from the taskbar's weather item. Now,
// feels-like, wind and rain/snow chance; the next 12 hours; the next 5 days.
PanelWindow {
    id: win

    visible: Ui.weatherOpen && Weather.has
    screen: Ui.flyoutScreen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-weather"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    readonly property var d: Weather.data
    readonly property var cur: d ? d.current : null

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

    Glass {
        id: card
        strong: true
        revealed: win.visible
        revealOrigin: Item.BottomRight
        radius: Theme.radius
        width: 520
        height: body.implicitHeight + 40
        x: Math.max(Theme.gap, Math.min(win.width - width - Theme.gap, (Ui.weatherRight > 0 ? Ui.weatherRight : win.width) - width + 8))
        y: win.height - Theme.barHeight - Theme.gap - height - 10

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
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
                Text {
                    text: (Weather.stale ? "Offline · updated " : "Updated ") + Weather.updatedText
                    color: Weather.stale ? Theme.warn : Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 12
                }
            }

            // Now
            RowLayout {
                Layout.fillWidth: true
                spacing: 18
                Icon {
                    facet: win.cur ? "weather-" + win.cur.icon : "weather-cloudy"
                    size: 64
                    tint: Theme.text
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
                        font.pixelSize: 14
                    }
                }
                Item { Layout.fillWidth: true }
                ColumnLayout {
                    spacing: 7
                    Repeater {
                        model: win.cur ? [
                            { icon: "feels", text: "Feels like " + win.cur.feels + "°" },
                            { icon: "wind", text: win.cur.wind + " " + win.cur.windUnit + (win.cur.windDir !== "" ? " " + win.cur.windDir : "") },
                            { icon: "droplet", text: win.cur.pop + "% chance" }
                        ] : []
                        delegate: RowLayout {
                            required property var modelData
                            spacing: 7
                            Icon { facet: modelData.icon; size: 15; tint: Theme.dim }
                            Text {
                                text: modelData.text
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 13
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
                font.pixelSize: 12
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
                            font.pixelSize: 11
                        }
                        Icon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            facet: "weather-" + modelData.icon
                            size: 20
                            tint: Theme.text
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.temp + "°"
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.pop >= 20 ? modelData.pop + "%" : " "
                            color: Theme.accent
                            font.family: Theme.font
                            font.pixelSize: 10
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
                            font.pixelSize: 13
                            font.weight: modelData.label === "Today" ? Font.DemiBold : Font.Normal
                        }
                        Icon { facet: "weather-" + modelData.icon; size: 20; tint: Theme.text }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.word + (modelData.pop >= 20 ? "  ·  " + modelData.pop + "%" : "")
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 13
                            elide: Text.ElideRight
                        }
                        Text {
                            text: modelData.hi + "°"
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                        Text {
                            Layout.preferredWidth: 34
                            horizontalAlignment: Text.AlignRight
                            text: modelData.lo + "°"
                            color: Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.features: { "tnum": 1 }
                        }
                    }
                }
            }

            Text {
                Layout.alignment: Qt.AlignRight
                text: "Weather settings"
                color: setMouse.containsMouse ? Theme.text : Theme.accent
                font.family: Theme.font
                font.pixelSize: 12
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

    // Test-only preview picture of this window (FACET_SHOTS, 1.6.0).
    Connections {
        target: Ui
        function onShotRequested(name) {
            if (name === "weather" && Ui.shotDir !== "")
                { var p = card.mapToItem(null, 0, 0); console.info("FACET-SHOTPOS weather " + Math.round(p.x) + " " + Math.round(p.y) + " " + Math.round(card.width) + " " + Math.round(card.height)); var ok = card.grabToImage(function (r) { console.info("FACET-SHOTSAVE weather " + r.saveToFile(Ui.shotDir + "/weather.png")); }); console.info("FACET-SHOTGRAB weather " + ok); }
        }
    }
}
