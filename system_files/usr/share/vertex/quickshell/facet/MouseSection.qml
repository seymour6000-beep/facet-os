import QtQuick
import QtQuick.Layouts
import Quickshell

// 4.2: Settings > Mouse: pointer speed, scroll speed and swapped buttons.
// (Acceleration is also in Settings > Gaming; SettingsWindow keeps the two the same.)
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    property bool accel: false
    signal accelAsked(bool on)
    onShownChanged: if (shown) q.load(["mouse"])
    readonly property var st: q.result || ({ speed: 0, scroll: 100, left: false })

    // a change made while the last one is still being saved goes right after it
    property var waiting: null
    function act(a) { if (q.acting) waiting = a; else q.act(a); }
    SysQuery {
        id: q
        visible: false
        onActingChanged: if (!acting && sec.waiting) { var a = sec.waiting; sec.waiting = null; Qt.callLater(() => sec.act(a)); }
    }

    // pointer: -100..100, 0 in the middle
    function speedOf(v) { var s = Math.round((v * 200 - 100) / 5) * 5; return Math.abs(s) < 8 ? 0 : s; }
    // scroll: 0.25x to 4x, 1x in the middle (each half of the slider is two doublings)
    function scrollOf(v) { var s = Math.round(100 * Math.pow(4, v * 2 - 1) / 5) * 5; return Math.abs(s - 100) <= 5 ? 100 : Math.max(25, Math.min(400, s)); }

    SliderRow {
        id: speed
        title: "Pointer speed"
        detail: "How far the pointer goes when you move the mouse. The middle is your mouse's own speed."
        value: (sec.st.speed + 100) / 200
        reading: { var s = sec.speedOf(live); return s === 0 ? "Normal" : (s > 0 ? "+" : "−") + Math.abs(s); }
        resettable: sec.st.speed !== 0
        onPicked: v => sec.act(["mouse", "speed", String(sec.speedOf(v))])
        onResetAsked: sec.act(["mouse", "speed", "0"])
    }
    SliderRow {
        id: scroll
        title: "Scroll speed"
        detail: "How far a page moves with each turn of the wheel."
        value: (Math.log(sec.st.scroll / 100) / Math.log(4) + 1) / 2
        reading: { var s = sec.scrollOf(live); return s === 100 ? "Normal" : (s / 100).toFixed(2).replace(/0$/, "") + "×"; }
        resettable: sec.st.scroll !== 100
        onPicked: v => sec.act(["mouse", "scroll", String(sec.scrollOf(v))])
        onResetAsked: sec.act(["mouse", "scroll", "100"])
    }
    SettingRow {
        title: "Swap the buttons"
        detail: "For your left hand: the right button clicks, and the left one opens menus."
        switchable: true
        checked: sec.st.left
        onToggled: on => sec.act(["mouse", "buttons", on ? "left" : "right"])
    }
    SettingRow {
        title: "Mouse acceleration"
        detail: "Off: the pointer moves exactly as far as your mouse (best for aiming)."
        switchable: true
        checked: sec.accel
        onToggled: on => sec.accelAsked(on)
    }
    SectionNote {
        text: Quickshell.env("VERTEX_COMPOSITOR") === "niri"
            ? "Changes work straight away. Games that read the mouse directly use their own speed."
            : "Speed, scrolling and buttons work on Aphelion's new desktop. On KDE, use KDE's mouse settings."
    }
}
