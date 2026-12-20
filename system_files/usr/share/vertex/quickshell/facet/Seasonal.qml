import QtQuick
import QtQuick.Particles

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

    // ---------------------------------------------------------------- fireworks
    Repeater {
        model: [
            { group: "gold",   color: "#fcd667" },
            { group: "silver", color: "#f3efe4" },
            { group: "violet", color: "#c4b5fd" }
        ]
        delegate: ImageParticle {
            required property var modelData
            system: sys
            groups: [modelData.group]
            source: "qrc:///particleresources/glowdot.png"
            color: modelData.color
            colorVariation: 0.08
            alpha: 0.95
            entryEffect: ImageParticle.Fade
        }
    }
    Gravity {
        system: sys
        groups: ["gold", "silver", "violet"]
        magnitude: 70 * fx.s
        angle: 90
    }
    Repeater {
        id: bursts
        model: ["gold", "silver", "violet"]
        delegate: Emitter {
            required property string modelData
            system: sys
            group: modelData
            enabled: false
            lifeSpan: 1700
            lifeSpanVariation: 500
            size: 12 * fx.s
            endSize: 3 * fx.s
            sizeVariation: 4 * fx.s
            velocity: AngleDirection { angle: 0; angleVariation: 180; magnitude: 230 * fx.s; magnitudeVariation: 90 * fx.s }
        }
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
        size: 4 * fx.s
        sizeVariation: 2 * fx.s
        velocity: AngleDirection { angle: 90; magnitude: 25 * fx.s; magnitudeVariation: 10 * fx.s }
    }
    Timer {
        running: fx.fireworks && fx.running && !Theme.reduceMotion && fx.visible
        repeat: true
        interval: 1400
        onTriggered: {
            interval = 1100 + Math.random() * 2400;
            var e = bursts.itemAt(Math.floor(Math.random() * 3));
            if (!e) return;
            var x = fx.width * (0.08 + Math.random() * 0.84);
            var y = fx.height * (0.08 + Math.random() * 0.34);
            e.burst(90 + Math.floor(Math.random() * 60), x, y);
        }
    }
}
