import QtQuick
import Quickshell
import Quickshell.Wayland

// 4.0: taskbar hover previews. Hover an open app (or click one with several
// windows) and a glass card rises with one preview per window: a live picture,
// the window's title and an × to close it. Click a preview to bring that window
// to the front.
// The live picture: Niri (25.11, 26.04) can't yet hand out a picture of one
// window, so the preview shows the window's spot on your screen, live, scaled
// down. Minimised windows and windows on another desktop show the app's icon.
// (When Niri ships per-window capture, ScreencopyView can take the window itself.)
BarPopup {
    id: peek

    property string pinId: ""
    property string appName: ""
    property var appIcons: []
    readonly property var wins: pinId === "" ? [] : Windows.windowsFor(pinId)
    signal picked()
    // One card per window id, so a title that keeps changing changes the words on the
    // card and doesn't make a new card (which would flicker, and could lose a click).
    property var ids: []
    onWinsChanged: {
        var now = wins.map(w => w.id);
        if (now.join() !== ids.join()) ids = now;
    }
    function windowById(id) {
        for (var i = 0; i < wins.length; i++) if (wins[i].id === id) return wins[i];
        return { id: id, title: "", min: true, active: false, here: true, desk: 0 };
    }

    readonly property int cardW: wins.length > 4 ? 200 : 248
    readonly property int thumbH: Math.round(cardW * 9 / 16)

    VCard {
        width: row.implicitWidth + 20
        height: row.implicitHeight + 20
        strong: true
        facets: true
        cut: Theme.cutFor(Theme.cornerStyle, false) > 0 ? 14 : 0
        radius: 16

        Row {
            id: row
            x: 10
            y: 10
            spacing: 8

            Repeater {
                model: peek.ids
                delegate: Item {
                    id: card
                    required property var modelData      // the window's id
                    readonly property var w: peek.windowById(modelData)
                    readonly property var g: card.w.g || null
                    readonly property bool live: g !== null && !card.w.min && card.w.here !== false
                    width: peek.cardW
                    height: peek.thumbH + 40

                    Rectangle {
                        id: bg
                        anchors.fill: parent
                        color: cardMouse.pressed ? Theme.pressed : cardMouse.containsMouse ? Theme.hover : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                    }
                    // the name sits on a slanted plate, dark for the window you're in
                    SlantBox {
                        x: 8
                        y: 4
                        width: parent.width - 16
                        height: 30
                        flatLeft: true
                        color: card.w.active && !card.w.min ? Theme.plateTop : "transparent"
                        color2: card.w.active && !card.w.min ? Theme.plateBottom : "transparent"
                    }

                    // title row: icon, title, close
                    Row {
                        id: head
                        x: 8
                        y: 8
                        width: parent.width - 16
                        spacing: 8
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            names: peek.appIcons
                            size: 16
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: head.width - 16 - 26 - 16
                            textFormat: Text.PlainText
                            text: card.w.title !== "" ? card.w.title : peek.appName
                            color: card.w.active && !card.w.min ? Theme.plateText : Theme.text
                            font.family: Theme.font
                            font.pixelSize: 14
                            font.weight: card.w.active ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22
                            height: 22
                            radius: Theme.cornerR(11, 2)
                            opacity: cardMouse.containsMouse || closeMouse.containsMouse ? 1 : 0
                            color: closeMouse.containsMouse ? Qt.rgba(0.97, 0.44, 0.44, 0.85) : Theme.hover
                            Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
                            Icon {
                                anchors.centerIn: parent
                                facet: "close"
                                size: 12
                                tint: Theme.text
                            }
                            MouseArea {
                                id: closeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Windows.closeWindow(card.w.id)
                            }
                        }
                    }

                    // the picture
                    Rectangle {
                        id: thumb
                        x: 8
                        y: 34
                        width: parent.width - 16
                        height: peek.thumbH - 2
                        radius: Theme.cornerR(8, 2)
                        clip: true
                        color: Qt.rgba(0, 0, 0, 0.28)
                        border.width: 1
                        border.color: Theme.edge

                        // live: the window's part of the screen, scaled to fit
                        Item {
                            id: crop
                            visible: card.live && shot.hasContent
                            readonly property real k: card.g ? Math.min(thumb.width / card.g[2], thumb.height / card.g[3]) : 1
                            width: card.g ? card.g[2] * k : 0
                            height: card.g ? card.g[3] * k : 0
                            anchors.centerIn: parent
                            clip: true
                            ScreencopyView {
                                id: shot
                                captureSource: card.live && peek.want ? peek.screen : null
                                live: true
                                paintCursor: false
                                x: card.g ? -card.g[0] * crop.k : 0
                                y: card.g ? -card.g[1] * crop.k : 0
                                width: (peek.screen ? peek.screen.width : 3440) * crop.k
                                height: (peek.screen ? peek.screen.height : 1440) * crop.k
                            }
                        }
                        // otherwise the app's icon on a soft accent glow
                        Rectangle {
                            anchors.fill: parent
                            visible: !crop.visible
                            color: "transparent"
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: Theme.lit(0.10) }
                                GradientStop { position: 1.0; color: Theme.lit2(0.04) }
                            }
                            Icon {
                                anchors.centerIn: parent
                                names: peek.appIcons
                                size: 48
                                opacity: card.w.min ? 0.7 : 1
                            }
                            Text {
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 6
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: card.w.min || card.w.here === false
                                text: card.w.min ? "Minimised" : "On desktop " + card.w.desk
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 12
                            }
                        }
                    }

                    MouseArea {
                        id: cardMouse
                        anchors.fill: parent
                        z: -1
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.MiddleButton) Windows.closeWindow(card.w.id);
                            else {
                                // a window that's already in front comes forward, not down
                                if (card.w.active && !card.w.min) peek.picked();
                                else { Windows.activateWindow(card.w.id); peek.picked(); }
                            }
                        }
                    }
                }
            }
        }
    }
}
