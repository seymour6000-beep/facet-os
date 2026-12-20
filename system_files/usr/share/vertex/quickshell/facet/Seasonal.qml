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
    Emitter { id: burstGold; width: 6; height: 6; emitRate: 0; maximumEmitted: 600;   system: sys; group: "gold";   enabled: fx.fireworks; lifeSpan: 1900; lifeSpanVariation: 500; size: 22 * fx.s; endSize: 6 * fx.s; sizeVariation: 6 * fx.s; velocity: AngleDirection { angle: 0; angleVariation: 180; magnitude: 260 * fx.s; magnitudeVariation: 110 * fx.s } }
    Emitter { id: burstSilver; width: 6; height: 6; emitRate: 0; maximumEmitted: 600; system: sys; group: "silver"; enabled: fx.fireworks; lifeSpan: 1900; lifeSpanVariation: 500; size: 22 * fx.s; endSize: 6 * fx.s; sizeVariation: 6 * fx.s; velocity: AngleDirection { angle: 0; angleVariation: 180; magnitude: 260 * fx.s; magnitudeVariation: 110 * fx.s } }
    Emitter { id: burstViolet; width: 6; height: 6; emitRate: 0; maximumEmitted: 600; system: sys; group: "violet"; enabled: fx.fireworks; lifeSpan: 1900; lifeSpanVariation: 500; size: 22 * fx.s; endSize: 6 * fx.s; sizeVariation: 6 * fx.s; velocity: AngleDirection { angle: 0; angleVariation: 180; magnitude: 260 * fx.s; magnitudeVariation: 110 * fx.s } }
    // A burst: the emitter jumps to a spot high on the screen and sprays for a
    // fraction of a second (~150 sparks), then goes quiet again.
    function spray(e, x, y, ms) {
        e.x = x; e.y = y;
        e.emitRate = 1100;
        var t = Qt.createQmlObject('import QtQuick; Timer { repeat: false }', fx);
        t.interval = ms;
        t.triggered.connect(function () { e.emitRate = 0; t.destroy(); });
        t.start();
    }
    function burst() {
        var all = [burstGold, burstSilver, burstViolet];
        var e = all[Math.floor(Math.random() * 3)];
        var x = fx.width * (0.08 + Math.random() * 0.84);
        var y = fx.height * (0.08 + Math.random() * 0.34);
        spray(e, x, y, 140);
        // a second colour mixed into some bursts
        if (Math.random() < 0.45) {
            var e2 = all[Math.floor(Math.random() * 3)];
            if (e2 !== e) spray(e2, x, y, 60);
        }
        if (Quickshell.env("FACET_SMOKE") === "1") console.log("vertex-fireworks: burst at", Math.round(x), Math.round(y));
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
    // the show: a burst, a pause of 1-3 seconds, again (only while New Year is
    // on and nothing pauses it)
    property real gap: 1500
    SequentialAnimation {
        running: fx.fireworks && fx.running && !Theme.reduceMotion && fx.visible
        loops: Animation.Infinite
        ScriptAction { script: { fx.burst(); fx.gap = 900 + Math.random() * 2000; } }
        PauseAnimation { duration: fx.gap }
    }
    Component.onCompleted: if (Quickshell.env("FACET_SMOKE") === "1") console.log("vertex-fireworks: ready", fx.season, fx.running, Theme.reduceMotion)
    onFireworksChanged: if (Quickshell.env("FACET_SMOKE") === "1") console.log("vertex-fireworks: fireworks", fireworks, fx.running, Theme.reduceMotion, fx.visible)
}
