import QtQuick
import QtQuick.Effects
import Quickshell.Services.Notifications

// One notification in the deck of cards (2.7, Greg picked "Cards" from six mock-ups). `depth`
// is its place. Aphelion: upright, and the line of light along the top of the front one runs out with
// its time. 0 is the front one, dark glass with its picture, words, buttons and a box to
// answer in; 1, 2, 3 stand behind it with their top edge showing. It moves between the two
// by itself. Notifications.qml decides who's where, and for how long.
Item {
    id: card
    property var n: null
    property int place: 0
    property int depth: 0
    onPlaceChanged: if (place >= 0) depth = place        // (one that's leaving, -1, stays where it was)
    property bool going: false               // on its way out
    property int extra: 0                    // how many more are behind the last one you can see
    property real part: 1                    // how much of its 5 seconds is left
    property bool reading: false             // the pointer is on the deck: more of a long message
    property real full: 760                  // the front card's width
    property real frontH: height             // how tall the front one is
    readonly property bool front: depth === 0
    readonly property bool typing: front && field.activeFocus
    readonly property bool closing: front ? shutBtn.containsMouse : tabShut.containsMouse
    readonly property bool answers: !!n && n.hasInlineReply === true
    readonly property var acts: n && n.actions ? n.actions.filter(function (a) { return a.identifier !== "default" && a.identifier !== "inline-reply"; }).slice(0, answers ? 1 : 3) : []
    readonly property bool soft: GraphicsInfo.api === GraphicsInfo.Software
    readonly property string mark: look === "warning" ? "warning" : look === "update" ? "update" : NotifyPics.facet(n)
    // someone wrote to you: their first letter
    readonly property string letter: { var m = look === "person" && n ? String(n.summary).match(/[A-Za-z\u00c0-\u024f\u0370-\u04ff]/) : null; return m ? m[0].toUpperCase() : ""; }
    signal picked()                          // a waiting one was clicked
    signal opened()                          // the front one was clicked
    signal shut()
    signal pressed(var action)
    signal answered(string text)
    function write() { field.forceActiveFocus(); }

    // ── what it's about sets its colour ──
    readonly property string look: {
        if (!n) return "";
        var t = ((n.appIcon || "") + " " + (n.image || "")).toLowerCase();
        // (Environment Canada's warnings come from facet-weather, urgent or not)
        return n.urgency === NotificationUrgency.Critical || n.appName === "Weather" ? "warning" : /batter/.test(t) ? "battery" : /update/.test(t) ? "update" : answers ? "person" : "";
    }
    readonly property color tone: look === "warning" ? "#e0bd3a" : look === "battery" ? "#b9532c" : look === "update" ? Theme.accentOnDark : look === "person" ? Theme.glow : Theme.metalTop
    readonly property color tone2: look === "warning" ? "#b8941f" : look === "battery" ? "#87351a" : look === "update" ? Qt.darker(Theme.accentOnDark, 1.3) : look === "person" ? Theme.accentMid : Theme.metalBottom
    readonly property color toneInk: look === "warning" ? "#1c2328" : look === "person" ? "#04202c" : look === "" ? Theme.text : "#ffffff"

    // ── where it stands: x and y are from the front card's bottom left corner ──
    readonly property int tab: 46
    readonly property real needs: Math.max(140, 18 + words.implicitHeight + (keys.visible ? 80 : 30))
    readonly property bool leans: Theme.leanBy > 0
    readonly property real slope: leans ? Math.min(128, Math.round(needs * 0.55)) : 0
    readonly property real frontSlope: leans ? Math.min(128, Math.round(frontH * 0.55)) : 0
    width: front ? full : leans ? full - 22 - 14 * (depth - 1) : full - 36 * depth
    height: front ? needs : leans ? 120 : 66
    x: front ? 0 : leans ? frontSlope - 100 + 22 + 28 * depth : 18 * depth
    y: front ? -needs : -frontH - tab * depth
    z: 10 - depth
    opacity: going || depth > 3 ? 0 : 1
    visible: opacity > 0
    property real slant: !leans ? 0 : front ? slope : 66
    property real away: going ? 420 : 0      // in from the side and out again, dropping a little on the slant
    transform: Translate { x: card.away; y: -card.away / 4 * Theme.leanBy }
    property bool ready: false
    Behavior on x { enabled: card.ready; NumberAnimation { duration: Theme.motionNormal + 60; easing.type: Easing.OutCubic } }
    Behavior on y { enabled: card.ready; NumberAnimation { duration: Theme.motionNormal + 60; easing.type: Easing.OutCubic } }
    Behavior on width { enabled: card.ready; NumberAnimation { duration: Theme.motionNormal + 60; easing.type: Easing.OutCubic } }
    Behavior on height { enabled: card.ready; NumberAnimation { duration: Theme.motionNormal + 60; easing.type: Easing.OutCubic } }
    Behavior on slant { enabled: card.ready; NumberAnimation { duration: Theme.motionNormal + 60; easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
    Behavior on away { enabled: card.going; NumberAnimation { duration: Theme.motionNormal - 40; easing.type: Easing.InCubic } }
    NumberAnimation { id: arrive; target: card; property: "away"; from: 460; to: 0; duration: 360; easing.type: Easing.OutQuint }
    function enter() { if (!Theme.reduceMotion && !going) arrive.restart(); }
    Component.onCompleted: { enter(); Qt.callLater(function () { card.ready = true; }); }

    // a soft shadow
    Repeater {
        model: 6
        SlantBox {
            required property int index
            readonly property int d: 3 + index * 5
            x: -d; y: -d + 9
            width: card.width + d * 2
            height: card.height + d * 2
            slant: card.slant
            loose: true
            round: 16 + d
            metal: false
            color: Qt.rgba(0.02, 0.05, 0.07, 0.045)
        }
    }

    // ── waiting: a metal (or yellow, rust, petrol) card with its name on the edge ──
    Item {
        anchors.fill: parent
        opacity: card.front ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.motionNormal } }
        SlantBox {
            anchors.fill: parent
            slant: card.slant
            round: 16
            metal: false
            edge: Theme.light ? Qt.rgba(1, 1, 1, 0.9) : Theme.glint
            color: tabArea.containsMouse ? Qt.lighter(card.tone, 1.05) : card.tone
            color2: card.tone2
        }
        NotifyPic {
            id: tabPic
            x: card.slant + (card.leans ? 8 : 18)
            y: 12
            width: 22
            height: 22
            sourceSize: Qt.size(44, 44)
            fillMode: Image.PreserveAspectCrop
            sources: card.look === "warning" ? [] : NotifyPics.candidates(card.n)
        }
        Icon { x: card.slant + (card.leans ? 8 : 18); y: 12; visible: !tabPic.ok; facet: card.mark; size: 21; tint: card.toneInk; exact: true }
        Text {
            id: tabText
            x: card.slant + (card.leans ? 42 : 54)
            y: 23 - height / 2
            width: card.width - x - 70 - (more.visible ? more.width + 14 : 0)
            text: card.n ? (card.n.summary || card.n.appName || "") : ""
            textFormat: Text.PlainText
            color: card.toneInk
            font.family: Theme.font
            font.pixelSize: 18
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            id: more
            visible: card.extra > 0
            anchors.right: parent.right
            anchors.rightMargin: 64
            y: 23 - height / 2
            text: "+" + card.extra
            textFormat: Text.PlainText
            color: card.toneInk
            font.family: Theme.font
            font.pixelSize: 17
            font.weight: Font.DemiBold
        }
        MouseArea { id: tabArea; width: parent.width; height: card.tab; enabled: !card.front && !card.going; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: card.picked() }
        MouseArea {
            id: tabShut
            x: parent.width - 60
            width: 40
            height: card.tab
            enabled: tabArea.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: card.shut()
            Icon { anchors.centerIn: parent; facet: "close"; size: 13; tint: card.toneInk; opacity: tabShut.containsMouse ? 1 : 0.6 }
        }
    }

    // ── the front one ──
    Item {
        id: face
        anchors.fill: parent
        opacity: card.front ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.motionNormal } }
        // how far right the picture reaches at a height
        function edgeAt(at) { return card.leans ? 134 + card.slant * (1 - at / Math.max(1, card.height)) : words.x - 20; }

        SlantBox {
            anchors.fill: parent
            slant: card.slant
            round: 16
            metal: false
            edge: Theme.glint
            // (nearly solid: the ones behind mustn't show through the words)
            color: Qt.rgba(Theme.glassDeep.r, Theme.glassDeep.g, Theme.glassDeep.b, card.leans ? Theme.glassDeep.a : 0.97)
            color2: Qt.rgba(Theme.glassDeep2.r, Theme.glassDeep2.g, Theme.glassDeep2.b, card.leans ? Theme.glassDeep2.a : 0.97)
        }
        MouseArea {
            anchors.fill: parent
            enabled: card.front && !card.going
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => { if (mouse.button === Qt.LeftButton) card.opened(); else card.shut(); }
        }
        // its picture, right to the card's edges; or the app's icon on a plate in the colour of what it's about
        Item {
            id: art
            readonly property real k: card.slant / Math.max(1, card.height)
            // a photo, a thumbnail or an album cover fills it; a small picture (a phone app's icon) sits in the middle
            readonly property bool wide: pic.ok && pic.picture && (pic.implicitWidth > pic.implicitHeight * 1.2 || Math.min(pic.implicitWidth, pic.implicitHeight) >= 200)
            readonly property bool small: !card.leans && !wide        // upright: a square beside the words
            x: small ? 20 : 4 + 4 * k
            y: small ? 22 : 4
            width: small ? 84 : 134 + slant - 8 * k - 4
            height: small ? 84 : card.height - 8
            readonly property real slant: height * k
            SlantBox {
                id: plate
                anchors.fill: parent
                slant: art.slant
                round: art.small ? 18 : 13
                metal: false
                color: card.tone
                color2: card.tone2
            }
            SlantBox { id: cut; anchors.fill: parent; slant: art.slant; round: 13; metal: false; color: "#ffffff"; visible: false; layer.enabled: art.wide && !card.soft }
            NotifyPic {
                id: pic
                readonly property bool spread: art.wide && !card.soft
                anchors.centerIn: parent
                width: art.wide ? (card.soft ? 92 : parent.width) : art.small ? (picture ? 56 : 48) : picture ? 70 : 60
                height: art.wide ? (card.soft ? 60 : parent.height) : width
                visible: ok && !spread && card.look !== "warning"
                // (an icon is drawn at the size it's asked for: at a photo's, only its corner would show)
                sourceSize.width: picture ? 0 : 120
                sourceSize.height: picture ? 460 : 120
                fillMode: Image.PreserveAspectCrop       // (always: changing it would load the picture again, round and round)
                sources: NotifyPics.candidates(card.n)
            }
            MultiEffect {
                anchors.fill: parent
                visible: pic.spread && card.look !== "warning"
                source: pic.spread ? pic : null
                maskEnabled: true
                maskSource: cut
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
            Icon { anchors.centerIn: parent; visible: card.letter === "" && (!pic.ok || card.look === "warning"); facet: card.mark; size: art.small ? 42 : 52; tint: card.toneInk; exact: true }
            Text {
                anchors.centerIn: parent
                visible: card.letter !== "" && !pic.ok
                text: card.letter
                textFormat: Text.PlainText
                color: card.toneInk
                font.family: Theme.font
                font.pixelSize: art.small ? 46 : 82
                font.weight: Font.DemiBold
            }
        }
        Column {
            id: words
            x: card.leans ? card.slope + 156 : art.wide ? 158 : 124                                // (clear of the picture where it reaches furthest)
            y: 18
            width: card.full - x - 24 - card.slope * 0.62     // (and of the slant on the right, where the last line ends)
            spacing: 3
            Text {
                width: parent.width
                text: card.n ? (card.n.summary || card.n.appName || "") : ""
                textFormat: Text.PlainText
                color: Theme.plateText
                font.family: Theme.font
                font.pixelSize: 23
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                visible: text !== ""
                text: card.n ? (card.n.body || "") : ""
                textFormat: Text.PlainText
                color: Theme.plateText
                font.family: Theme.font
                font.pixelSize: 19
                wrapMode: Text.Wrap
                maximumLineCount: card.reading ? 5 : 2        // point at it to read more
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                text: (NotifyPics.app(card.n) || "Aphelion") + (NotifyPics.from(card.n) ? ", from " + NotifyPics.from(card.n) : "")
                textFormat: Text.PlainText
                color: Theme.plateDim
                font.family: Theme.font
                font.pixelSize: 16
                elide: Text.ElideRight
            }
        }
        // the answer box (apps that take one: messages from a phone…), then its buttons
        Row {
            id: keys
            visible: card.answers || card.acts.length > 0
            x: face.edgeAt(y + height / 2) + 20
            y: card.height - 62
            height: 44
            spacing: 6
            readonly property real room: card.width - card.slant * ((y + height / 2) / Math.max(1, card.height)) - x - 24
            // as wide as their words, and only the long ones give way when there isn't the room
            FontMetrics { id: keyFont; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.DemiBold }
            readonly property var wants: card.acts.map(function (a) { return Math.ceil(keyFont.advanceWidth(a.text || "")) + 54; })
            readonly property real cap: {
                var left = room - (card.answers ? box.width + spacing : 0) - spacing * (wants.length - 1);
                var sizes = wants.slice().sort(function (a, b) { return a - b; });
                for (var i = 0; i < sizes.length; i++) { var share = left / (sizes.length - i); if (sizes[i] > share) return Math.max(60, share); left -= sizes[i]; }
                return 10000;
            }
            Item {
                id: box
                visible: card.answers
                width: 320 - (card.acts.length > 0 ? 40 : 0)
                height: parent.height
                SlantBox { anchors.fill: parent; slant: card.leans ? 16 : 0; round: 11; metal: false; color: Qt.rgba(1, 1, 1, field.activeFocus ? 0.16 : 0.10); edge: field.activeFocus ? Theme.pal.light : Qt.rgba(1, 1, 1, 0.24) }
                TextInput {
                    id: field
                    anchors.fill: parent
                    anchors.leftMargin: 28
                    anchors.rightMargin: 58
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    color: Theme.plateText
                    selectionColor: Theme.accent
                    selectedTextColor: "#ffffff"
                    font.family: Theme.font
                    font.pixelSize: 18
                    maximumLength: 2000
                    Accessible.name: hintText.text
                    onAccepted: card.sendAnswer()
                    Keys.onEscapePressed: { text = ""; focus = false; }
                    property bool had: false
                    onActiveFocusChanged: { if (activeFocus) had = true; else if (had) { had = false; focus = false; } }      // clicked somewhere else
                }
                Text {
                    id: hintText
                    anchors.fill: field
                    verticalAlignment: Text.AlignVCenter
                    visible: field.text === ""
                    text: card.n && card.n.inlineReplyPlaceholder ? card.n.inlineReplyPlaceholder : "Reply"
                    textFormat: Text.PlainText
                    color: Theme.plateDim
                    font.family: Theme.font
                    font.pixelSize: 18
                    elide: Text.ElideRight
                }
                MouseArea { anchors.fill: parent; enabled: card.front && !card.going && !field.activeFocus; cursorShape: Qt.IBeamCursor; onClicked: field.forceActiveFocus() }
                MouseArea {
                    id: sendArea
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    width: 42
                    height: parent.height
                    enabled: field.text.trim() !== ""
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.sendAnswer()
                    Icon { anchors.centerIn: parent; facet: "send"; size: 20; tint: sendArea.containsMouse ? Theme.pal.light : Theme.plateText; opacity: sendArea.enabled ? 1 : 0.5 }
                }
            }
            Repeater {
                model: card.acts
                delegate: Item {
                    id: key
                    required property var modelData
                    required property int index
                    readonly property bool main: index === 0
                    width: Math.min(keys.wants[index] || 60, keys.cap)
                    height: keys.height
                    SlantBox {
                        anchors.fill: parent
                        slant: card.leans ? 16 : 0
                        round: 11
                        metal: false
                        edge: key.main ? "transparent" : Qt.rgba(1, 1, 1, 0.16)
                        color: key.main ? (keyArea.containsMouse ? Qt.lighter(Theme.glow, 1.08) : Theme.glow) : Qt.rgba(1, 1, 1, keyArea.containsMouse ? 0.22 : 0.13)
                        color2: key.main ? Theme.accentMid : color
                    }
                    Text {
                        id: keyText
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, key.width - 34)
                        text: key.modelData.text
                        textFormat: Text.PlainText
                        color: key.main ? "#04202c" : "#ffffff"
                        font.family: Theme.font
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    MouseArea { id: keyArea; anchors.fill: parent; enabled: card.front && !card.going; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: card.pressed(key.modelData) }
                }
            }
        }
        MouseArea {
            id: shutBtn
            x: parent.width - 54
            y: 8
            width: 44
            height: 42
            enabled: card.front && !card.going
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: card.shut()
            Icon { anchors.centerIn: parent; facet: "close"; size: 14; tint: Theme.plateText; opacity: shutBtn.containsMouse ? 1 : 0.65 }
        }
        // its 5 seconds: the line of light along the top, drawing in to the middle
        Repeater {
            model: [[9, 0.10], [5, 0.22], [2, 1]]
            Rectangle {
                required property var modelData
                anchors.horizontalCenter: parent.horizontalCenter
                y: 1 - height / 2
                width: (card.width - 44) * Math.max(0, Math.min(1, card.part))
                height: modelData[0]
                radius: height / 2
                opacity: modelData[1]
                visible: width > 6
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Theme.lineAt(0.3, 0) }
                    GradientStop { position: 0.25; color: Theme.lineAt(0.66, 1) }
                    GradientStop { position: 0.5; color: Theme.lineAt(1, 1) }
                    GradientStop { position: 0.75; color: Theme.lineAt(0.66, 1) }
                    GradientStop { position: 1; color: Theme.lineAt(0.3, 0) }
                }
                Behavior on width { NumberAnimation { duration: 200 } }
            }
        }
    }
    function sendAnswer() {
        var t = field.text.trim();
        if (t === "") return;
        field.text = "";
        field.focus = false;
        card.answered(t);
    }
}
