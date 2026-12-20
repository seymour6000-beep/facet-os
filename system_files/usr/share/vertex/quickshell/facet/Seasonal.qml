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

    // ---------------------------------------------------------------- fireworks
    ImageParticle {
        system: sys
        groups: ["gold"]
        source: "qrc:///particleresources/glowdot.png"
        color: "#ffcf4a"
        colorVariation: 0.06
        alpha: 1
        entryEffect: ImageParticle.Fade
    }
    ImageParticle {
        system: sys
        groups: ["silver"]
        source: "qrc:///particleresources/glowdot.png"
        color: "#fff6e0"
        colorVariation: 0.04
        alpha: 1
        entryEffect: ImageParticle.Fade
    }
    ImageParticle {
        system: sys
        groups: ["violet"]
        source: "qrc:///particleresources/glowdot.png"
        color: "#b69cff"
        colorVariation: 0.06
        alpha: 1
        entryEffect: ImageParticle.Fade
    }
    Gravity {
        system: sys
        groups: ["gold", "silver", "violet"]
        magnitude: 60 * fx.s
        angle: 90
    }
    Emitter { id: burstGold; width: 4; height: 4; emitRate: 900; maximumEmitted: 400;   system: sys; group: "gold";   enabled: false; lifeSpan: 1900; lifeSpanVariation: 500; size: 22 * fx.s; endSize: 6 * fx.s; sizeVariation: 6 * fx.s; velocity: AngleDirection { angle: 0; angleVariation: 180; magnitude: 260 * fx.s; magnitudeVariation: 110 * fx.s } }
    Emitter { id: burstSilver; width: 4; height: 4; emitRate: 900; maximumEmitted: 400; system: sys; group: "silver"; enabled: false; lifeSpan: 1900; lifeSpanVariation: 500; size: 22 * fx.s; endSize: 6 * fx.s; sizeVariation: 6 * fx.s; velocity: AngleDirection { angle: 0; angleVariation: 180; magnitude: 260 * fx.s; magnitudeVariation: 110 * fx.s } }
    Emitter { id: burstViolet; width: 4; height: 4; emitRate: 900; maximumEmitted: 400; system: sys; group: "violet"; enabled: false; lifeSpan: 1900; lifeSpanVariation: 500; size: 22 * fx.s; endSize: 6 * fx.s; sizeVariation: 6 * fx.s; velocity: AngleDirection { angle: 0; angleVariation: 180; magnitude: 260 * fx.s; magnitudeVariation: 110 * fx.s } }
    function burst() {
        var e = [burstGold, burstSilver, burstViolet][Math.floor(Math.random() * 3)];
        var x = fx.width * (0.08 + Math.random() * 0.84);
        var y = fx.height * (0.08 + Math.random() * 0.34);
        // move the emitter to the spot and switch it on for a moment (~150 sparks)
        e.x = x; e.y = y;
        e.pulse(150 + Math.random() * 80);
        // a second colour mixed into some bursts
        if (Math.random() < 0.45) {
            var e2 = [burstGold, burstSilver, burstViolet][Math.floor(Math.random() * 3)];
            if (e2 !== e) { e2.x = x; e2.y = y; e2.pulse(70); }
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
        size: 7 * fx.s
        sizeVariation: 3 * fx.s
        velocity: AngleDirection { angle: 90; magnitude: 25 * fx.s; magnitudeVariation: 10 * fx.s }
    }
    Timer {
        running: fx.fireworks && fx.running && !Theme.reduceMotion && fx.visible
        repeat: true
        triggeredOnStart: true
        interval: 1400
        onTriggered: {
            interval = 900 + Math.random() * 2000;
            fx.burst();
        }
    }
}
