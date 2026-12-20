import QtQuick
import QtQuick.Particles
import Quickshell

// Vertex 3.2.0: the holiday touches drawn over the background (desktop, sign-in
// and lock screens). Nothing is drawn outside the holidays.
//   christmas  gentle snow drifting down, with the odd bigger, softer flake
//   newyear    gold, champagne and violet fireworks bursting now and then high
//              up on the screen, with a soft glitter falling through
// `running` false (a maximised window or a game on top, or Reduce motion)
// freezes it where it is, so it never costs anything while you play.
Item {
    id: fx

    property string season: ""
    property bool running: true
    readonly property bool snow: season === "christmas"
    readonly property bool fireworks: season === "newyear"
    readonly property real s: Math.max(0.5, height / 1440)

    visible: season !== ""
    enabled: false          // never takes clicks
    // a new holiday starts clean (no Christmas snow left falling at New Year)
    onSeasonChanged: sys.reset()

    ParticleSystem {
        id: sys
        anchors.fill: parent
        running: fx.visible
        paused: !fx.running || Theme.reduceMotion
    }

    // ---------------------------------------------------------------- snow
    ImageParticle {
        system: sys
        groups: ["snow"]
        source: "qrc:///particleresources/glowdot.png"
        color: "#ffffff"
        alpha: 0.75
        alphaVariation: 0.2
        entryEffect: ImageParticle.Fade
    }
    Emitter {
        system: sys
        group: "snow"
        enabled: fx.snow
        x: 0
        y: -20
        width: fx.width
        height: 10
        emitRate: Math.round(fx.width / 55)
        lifeSpan: 22000
        lifeSpanVariation: 4000
        size: 9 * fx.s
        sizeVariation: 6 * fx.s
        velocity: AngleDirection { angle: 90; angleVariation: 12; magnitude: 70 * fx.s; magnitudeVariation: 30 * fx.s }
    }
    // a few big, slow, out-of-focus flakes in front
    Emitter {
        system: sys
        group: "snow"
        enabled: fx.snow
        x: 0
        y: -40
        width: fx.width
        height: 10
        emitRate: Math.max(1, Math.round(fx.width / 900))
        lifeSpan: 26000
        size: 26 * fx.s
        sizeVariation: 10 * fx.s
        velocity: AngleDirection { angle: 90; angleVariation: 8; magnitude: 55 * fx.s; magnitudeVariation: 15 * fx.s }
    }
    Wander {
        system: sys
        groups: ["snow"]
        xVariance: 60 * fx.s
        pace: 40
    }

    // glitter drifting down after the bursts
    Emitter {
        system: sys
        group: "gold"
        enabled: fx.fireworks
        x: 0
        y: 0
        width: fx.width
        height: fx.height * 0.4
        emitRate: Math.round(fx.width / 220)
        lifeSpan: 4000
        size: 7 * fx.s
        sizeVariation: 3 * fx.s
        velocity: AngleDirection { angle: 90; magnitude: 25 * fx.s; magnitudeVariation: 10 * fx.s }
    }
    // ---------------------------------------------------------------- fireworks
    // Each burst is a ring of glowing sparks flying out from one spot, slowing,
    // dropping a little and fading, then removed. Drawn as plain shapes (no
    // particle system), so it looks the same on every graphics card.
    readonly property var burstColours: [["#ffcf4a", "#ffe9a8"], ["#fff6e0", "#ffffff"], ["#b69cff", "#e2d8ff"], ["#ffcf4a", "#c4b5fd"]]
    Component {
        id: burstComp
        Item {
            id: b
            property var colours: ["#ffcf4a", "#ffe9a8"]
            property int count: 64
            property real radius: 240
            property real t: 0
            width: 1
            height: 1
            opacity: 1 - Math.pow(t, 2.2)
            Repeater {
                model: b.count
                delegate: Rectangle {
                    required property int index
                    readonly property real ang: (index / b.count) * Math.PI * 2 + (index % 3) * 0.07
                    readonly property real reach: b.radius * (0.55 + 0.45 * ((index * 37) % 11) / 10)
                    readonly property real ease: 1 - Math.pow(1 - b.t, 3)
                    width: (index % 4 === 0 ? 7 : 5) * fx.s * (1 - 0.5 * b.t)
                    height: width
                    radius: width / 2
                    color: index % 2 ? b.colours[0] : b.colours[1]
                    x: Math.cos(ang) * reach * ease - width / 2
                    y: Math.sin(ang) * reach * ease + 110 * fx.s * b.t * b.t - height / 2
                    // a soft glow around each spark
                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width * 3.2
                        height: width
                        radius: width / 2
                        color: parent.color
                        opacity: 0.18
                    }
                }
            }
            // the bright flash where it bursts
            Rectangle {
                anchors.centerIn: parent
                width: 90 * fx.s * (0.4 + b.t)
                height: width
                radius: width / 2
                color: b.colours[1]
                opacity: Math.max(0, 0.5 - b.t * 2.5)
            }
            NumberAnimation on t {
                from: 0
                to: 1
                duration: 2000
                running: true
                onFinished: b.destroy()
            }
        }
    }
    function burst() {
        var x = fx.width * (0.08 + Math.random() * 0.84);
        var y = fx.height * (0.10 + Math.random() * 0.32);
        burstComp.createObject(fx, {
            x: x, y: y,
            colours: burstColours[Math.floor(Math.random() * burstColours.length)],
            count: 48 + Math.floor(Math.random() * 28),
            radius: (170 + Math.random() * 130) * fx.s
        });
    }

    // the show: a burst, then a pause of 1-3 seconds, again (only while New Year
    // is on and nothing pauses it)
    SequentialAnimation {
        running: fx.fireworks && fx.running && !Theme.reduceMotion && fx.visible
        loops: Animation.Infinite
        ScriptAction { script: fx.burst() }
        PauseAnimation { duration: 1100 }
        ScriptAction { script: if (Math.random() < 0.6) fx.burst() }
        PauseAnimation { duration: 1700 }
    }
}
