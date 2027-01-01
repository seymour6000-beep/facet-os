import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// Settings > Window snapping (2.4). facet-look keeps the choices in snap-options; vertex-snap
// reads them every time a window snaps.
ColumnLayout {
    id: sec
    spacing: 12
    property var picks: ({})
    function pick(k, first) { return picks[k] === undefined ? first : picks[k]; }
    function set(k, v) {
        var o = Object.assign({}, picks);
        o[k] = v;
        picks = o;
        Ui.run(["facet-look", "snap", k, v]);
    }
    FileView {
        path: Theme.stateDir + "/snap-options"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            var o = {};
            text().split("\n").forEach(l => { var i = l.indexOf("="); if (i > 0) o[l.substring(0, i)] = l.substring(i + 1).trim(); });
            sec.picks = o;
        }
        onLoadFailed: sec.picks = ({})
    }

    SettingRow {
        title: "Snap at the edges"
        detail: "Drag a window to the left or right side for half the screen, into a corner for a quarter, or to the top to fill it. Drag it away again and it gets its own size back."
        switchable: true
        checked: sec.pick("edges", "on") === "on"
        onToggled: on => sec.set("edges", on ? "on" : "off")
    }
    SettingRow {
        title: "Layouts at the top"
        detail: "Drag a window to the top of the screen and a row of layouts comes down: halves, thirds, a wide one in the middle and more. Drop it on the place you want."
        switchable: true
        checked: sec.pick("top", "on") === "on"
        onToggled: on => sec.set("top", on ? "on" : "off")
    }
    SettingRow {
        title: "Layouts from the maximise button"
        detail: "Rest the pointer on it for a moment. In Aphelion's own apps and others with the same buttons; Chrome and Steam draw their own, so use Super+Z there."
        switchable: true
        checked: sec.pick("hover", "on") === "on"
        onToggled: on => sec.set("hover", on ? "on" : "off")
    }
    SettingRow {
        title: "Ask what goes beside it"
        detail: "After a window snaps, your other open windows show in the empty space, to pick one."
        switchable: true
        checked: sec.pick("assist", "on") === "on"
        onToggled: on => sec.set("assist", on ? "on" : "off")
    }
    SettingRow {
        title: "Resize them together"
        detail: "Make one snapped window wider and the one beside it makes room."
        switchable: true
        checked: sec.pick("together", "on") === "on"
        onToggled: on => sec.set("together", on ? "on" : "off")
    }
    SettingRow {
        title: "Space between windows"
        choices: [["0", "None"], ["8", "Small"], ["16", "Wide"]]
        current: sec.pick("gap", "0")
        onPicked: v => sec.set("gap", v)
    }
    SettingRow {
        title: "With the keyboard"
        detail: "Super+Left and Right fill half the screen, then Up and Down a corner of it. Up fills the screen. Down gives the window its own size back, then puts it away. Super+Z shows every layout."
    }
}
