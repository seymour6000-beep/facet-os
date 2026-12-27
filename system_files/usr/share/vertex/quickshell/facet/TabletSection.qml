import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// 6.3: Settings > Touch & tablet (tablet.py).
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    property var st: null
    readonly property var cfg: st ? st.set : ({ mode: "auto", rotate: "on", keys: "auto", swipe: "on" })
    readonly property bool here: st !== null && st.touch
    onShownChanged: if (shown) ask(["status"])
    Connections { target: Theme; function onTabletChanged() { if (sec.shown) sec.ask(["status"]); } }
    function ask(a) { if (proc.running) return; proc.command = ["/usr/libexec/facet/tablet.py"].concat(a); proc.running = true; }
    Process {
        id: proc
        stdout: StdioCollector { onStreamFinished: { try { sec.st = JSON.parse(this.text); } catch (e) {} } }
    }
    function next(key, list) { ask(["set", key, list[(list.indexOf(cfg[key]) + 1) % list.length]]); }

    SectionNote { visible: sec.st !== null && !sec.here; text: "This PC has no touch screen, so none of this is switched on. You can still try tablet mode." }
    SettingRow {
        title: "Tablet mode"
        detail: (sec.st && sec.st.tablet ? "On now. " : "") + "Bigger buttons, apps fill the screen, and swipes from the edges. Automatic: whenever the keyboard is off or folded behind."
        action: ({ auto: "Automatic", on: "Always on", off: "Always off" })[sec.cfg.mode]
        onActivated: sec.next("mode", ["auto", "on", "off"])
    }
    SettingRow {
        title: "On-screen keyboard"
        detail: "Comes up by itself when you tap where you can type. Hold a letter for its accents, or the top row for digits."
        action: ({ auto: "In tablet mode", on: "Always", off: "Only by hand" })[sec.cfg.keys]
        onActivated: sec.next("keys", ["auto", "on", "off"])
    }
    FButton { text: "Show the keyboard"; onClicked: { Ui.settingsOpen = false; Ui.oskWanted = true; } }
    SettingRow {
        visible: sec.here
        title: "Turn the screen by itself"
        detail: sec.st && sec.st.tablet && !sec.st.sensor ? "No motion sensor found, so you'll have to turn it with the button below." : "Follows how you hold the tablet. Off keeps it the way it is now."
        switchable: true
        checked: sec.cfg.rotate === "on"
        onToggled: on => sec.ask(["set", "rotate", on ? "on" : "off"])
    }
    SettingRow { visible: sec.here; title: "Turn the screen now"; detail: "A quarter turn each time."; action: "Turn"; onActivated: Quickshell.execDetached(["/usr/libexec/facet/tablet.py", "turn"]) }
    SettingRow {
        title: "Swipe from the edges"
        detail: "In tablet mode: from the left for all your windows, from the right for the control deck, and up on the taskbar for Start."
        switchable: true
        checked: sec.cfg.swipe === "on"
        onToggled: on => sec.ask(["set", "swipe", on ? "on" : "off"])
    }
    SectionHeading { text: "Good to know" }
    SectionNote { text: "Hold a finger still for a right-click. Slide to scroll. Drag a window by its title bar. A pen works as a finger that can also point." }
}
