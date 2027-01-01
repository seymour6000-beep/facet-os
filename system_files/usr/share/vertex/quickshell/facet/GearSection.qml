import QtQuick
import QtQuick.Layouts

// 6.2: Settings > Corsair: lights, DPI, buttons, keys and macros of the Harpoon v2
// Wireless and the K70 Core.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    property string tab: "lights"
    property string button: ""               // the mouse button being changed
    property string key: ""                  // the key being changed, "?" while you press it
    property string macro: ""                // the macro that's open
    property string adding: ""               // "keys", "text" or "wait", in that macro
    onShownChanged: { reset(); Gear.open = shown; }
    Component.onDestruction: Gear.open = false
    function reset() { button = ""; key = ""; macro = ""; adding = ""; }
    readonly property var st: Gear.st || ({ use: false, together: true, dpi: [400, 800, 1200, 1600, 3200], aim: 200, buttons: [], keys: [], macros: [], plugged: [], problem: "", mouse: null, keyboard: null, over: { lights: "mine", dpi: "mine" } })
    readonly property bool hasMouse: st.plugged.indexOf("mouse") >= 0
    readonly property bool hasKeyboard: st.plugged.indexOf("keyboard") >= 0
    readonly property var m: st.mouse
    readonly property var open: st.macros.filter(x => x.id === macro)[0] || null
    readonly property var tabs: [{ id: "lights", name: "Lights" }].concat(hasMouse ? [{ id: "mouse", name: "Mouse" }] : []).concat(hasKeyboard ? [{ id: "keyboard", name: "Keyboard" }] : []).concat([{ id: "macros", name: "Macros" }])
    // DPI goes up in doublings, so a slider does too
    function dpiOf(v) { var d = 100 * Math.pow(260, v); var s = d < 1000 ? 50 : d < 5000 ? 100 : 500; return Math.max(100, Math.min(26000, Math.round(d / s) * s)); }
    function dpiAt(d) { return Math.log(d / 100) / Math.log(260); }
    function setDpi(i, d) { var l = st.dpi.slice(); l[i] = d; Gear.send({ set: { dpi: l } }); }

    // the button you press lights up its row, so you can see which is which
    property string lit: ""
    property int presses: -1
    onMChanged: {
        if (!m) return;
        if (presses >= 0 && m.presses !== presses) { lit = String(m.last); fade.restart(); }
        presses = m.presses;
    }
    Timer { id: fade; interval: 1500; onTriggered: sec.lit = "" }

    SectionNote { visible: Gear.st !== null && sec.st.plugged.length === 0; text: "No Harpoon v2 Wireless or K70 Core found. The mouse needs its USB receiver or its cable: Aphelion can't change its settings over Bluetooth." }

    SettingRow {
        visible: Gear.any
        title: "Set them up here"
        detail: "Lights, DPI, buttons, keys and macros, from Aphelion. Off, your mouse and keyboard use what's saved in their own memory."
        switchable: true
        checked: sec.st.use
        onToggled: on => Gear.send({ set: { use: on } })
    }
    SettingRow {
        visible: Gear.on && sec.hasMouse
        title: "Harpoon v2 Wireless"
        detail: !sec.m ? (sec.st.problem !== "" ? sec.st.problem : "Connecting. This takes a few seconds…")
            : [sec.m.wired ? "On its cable" : sec.m.awake ? "Connected" : "Asleep or switched off", sec.m.battery ? "Battery " + sec.m.battery + "%" : "", sec.m.awake ? "DPI " + sec.m.dpi + " (step " + (sec.m.step + 1) + ")" : ""].filter(x => x !== "").join(" · ")
    }
    SettingRow {
        visible: Gear.on && sec.hasKeyboard
        title: "K70 Core"
        detail: sec.st.keyboard ? "Connected" : sec.st.problem !== "" ? sec.st.problem : "Connecting. This takes a few seconds…"
    }
    Text { Layout.fillWidth: true; visible: Gear.error !== ""; text: Gear.error; textFormat: Text.PlainText; color: Theme.bad; font.family: Theme.font; font.pixelSize: 15; wrapMode: Text.WordWrap }

    Flow {
        Layout.fillWidth: true
        Layout.topMargin: 6
        visible: Gear.on
        spacing: 8
        Repeater {
            model: sec.tabs
            delegate: GearChip { required property var modelData; text: modelData.name; on: sec.tab === modelData.id; onClicked: { sec.reset(); sec.tab = modelData.id; } }
        }
    }

    // ---- lights
    ColumnLayout {
        Layout.fillWidth: true
        visible: Gear.on && sec.tab === "lights"
        spacing: 10
        SectionNote { visible: sec.st.over.lights !== "mine"; text: "A game or a rule has them on " + Gear.pickName(sec.st.over.lights).toLowerCase() + " for now. Change anything here to go back to your own." }
        SettingRow { visible: sec.hasMouse && sec.hasKeyboard; title: "Same on both"; detail: "One set of lights for the mouse and the keyboard."; switchable: true; checked: sec.st.together; onToggled: on => Gear.send({ set: { together: on } }) }
        GearLights { Layout.fillWidth: true; visible: sec.st.together || sec.hasMouse; who: sec.st.together ? "both" : "mouse" }
        GearLights { Layout.fillWidth: true; visible: !sec.st.together && sec.hasKeyboard; who: "keyboard" }
        SettingRow {
            visible: sec.hasKeyboard
            title: "Turn signals"
            detail: Truck.on ? "While you drive a truck, the left or right end of the keyboard blinks with it. Both ends for the hazard lights." : "While you drive a truck, the left or right end of the keyboard blinks with it. Turn on the Logbook first: that's how Aphelion hears from the game."
            switchable: true
            checked: sec.st.signals !== false
            onToggled: on => Gear.send({ set: { signals: on } })
        }
        SettingRow { visible: sec.hasKeyboard; title: "Your truck on the keys"; detail: "Turn the key and every lamp comes on while the gauges swing, then a wave runs out when the engine catches. While you drive: F1 to F12 show the engine speed, 1 to 0 the fuel, and the bottom row lights up when you brake or reverse. The number pad shows the speed limit: white first, then blue. 65 is a white 6 and a blue 5, and 55 only a blue 5. The letters turn red from 5 mph over it. Print Screen, Scroll Lock and Pause are the high beams, parking brake and low fuel, and Insert is the seat belt: it flashes for 20 seconds after you turn the key. A delivery runs green across." }
        Flow {
            Layout.fillWidth: true
            visible: sec.hasKeyboard
            spacing: 8
            Repeater {
                model: sec.st.cab || []
                delegate: GearChip { required property var modelData; text: modelData.name; on: modelData.on; onClicked: Gear.send({ set: { cab: sec.st.cab.filter(c => c.on !== (c.id === modelData.id)).map(c => c.id) } }) }
            }
        }
        SettingRow { visible: sec.hasKeyboard && !Truck.on; title: "The Logbook is off"; action: "Open the Logbook"; onActivated: Truck.open = true }
        SectionNote { visible: sec.hasKeyboard; text: "Fn with the brightness key on the keyboard works too." }
    }

    // ---- mouse
    ColumnLayout {
        Layout.fillWidth: true
        visible: Gear.on && sec.tab === "mouse"
        spacing: 10
        SectionHeading { text: "DPI" }
        SectionNote { text: sec.st.over.dpi !== "mine" ? "A game has it on " + sec.st.over.dpi + " for now." : "How far the pointer goes. The DPI button on the mouse goes through these five steps." }
        Repeater {
            model: 5
            delegate: SliderRow {
                required property int index
                title: "Step " + (index + 1) + (sec.m && sec.m.awake && sec.m.step === index ? " (in use)" : "")
                value: sec.dpiAt(sec.st.dpi[index])
                reading: String(sec.dpiOf(live))
                onPicked: v => sec.setDpi(index, sec.dpiOf(v))
            }
        }
        SectionHeading { text: "Buttons" }
        Repeater {
            model: sec.st.buttons
            delegate: ColumnLayout {
                id: b
                required property var modelData
                Layout.fillWidth: true
                spacing: 8
                SettingRow {
                    title: b.modelData.name
                    color: sec.lit === b.modelData.id ? Theme.acc(0.24) : Theme.field
                    action: sec.button === b.modelData.id ? "Close" : b.modelData.says
                    onActivated: sec.button = sec.button === b.modelData.id ? "" : b.modelData.id
                }
                GearPick { Layout.fillWidth: true; visible: sec.button === b.modelData.id; mouse: true; onPicked: act => { sec.button = ""; Gear.send({ button: b.modelData.id, act: act }); } }
            }
        }
        SliderRow {
            title: "Slow down while held"
            detail: "The DPI while you hold a button that's set to it. Good for aiming."
            value: sec.dpiAt(sec.st.aim)
            reading: String(sec.dpiOf(live))
            onPicked: v => Gear.send({ set: { aim: sec.dpiOf(v) } })
        }
    }

    // ---- keyboard
    ColumnLayout {
        Layout.fillWidth: true
        visible: Gear.on && sec.tab === "keyboard"
        spacing: 10
        SectionHeading { text: "Keys that do something else" }
        SectionNote { visible: sec.st.keys.length === 0 && sec.key === ""; text: "None yet. For example, Caps Lock can be Escape, or F12 can type a sentence with a macro." }
        Repeater {
            model: sec.st.keys
            delegate: SettingRow {
                required property var modelData
                title: modelData.name + " → " + modelData.says
                action: "Back to normal"
                onActivated: Gear.send({ key: modelData.id, act: null })
            }
        }
        FButton { visible: sec.key === ""; text: "Change a key"; primary: true; onClicked: sec.key = "?" }
        KeyCatch { visible: sec.key === "?"; most: 1; prompt: "Press the key you want to change"; onCaught: codes => sec.key = String(codes[0]); onCanceled: sec.key = "" }
        SectionHeading { visible: sec.key !== "" && sec.key !== "?"; text: "What should it do?" }
        GearPick { Layout.fillWidth: true; visible: sec.key !== "" && sec.key !== "?"; onPicked: act => { var k = sec.key; sec.key = ""; Gear.send({ key: k, act: act }); } }
        FButton { visible: sec.key !== "" && sec.key !== "?"; text: "Cancel"; onClicked: sec.key = "" }
    }

    // ---- macros
    ColumnLayout {
        Layout.fillWidth: true
        visible: Gear.on && sec.tab === "macros" && sec.open === null
        spacing: 10
        SectionNote { text: "A macro presses keys, types text and waits, in order. Make one here, then pick it for a mouse button or a key. Some online games don't allow macros." }
        Repeater {
            model: sec.st.macros
            delegate: SettingRow {
                required property var modelData
                title: modelData.name
                detail: modelData.says.length === 0 ? "Empty" : modelData.says.join(", ")
                action: "Change"
                onActivated: { sec.adding = ""; sec.macro = modelData.id; }
            }
        }
        FButton { text: "New macro"; primary: true; onClicked: Gear.send({ macro: "new" }, r => { if (r.ok) sec.macro = r.macros[r.macros.length - 1].id; }) }
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: Gear.on && sec.tab === "macros" && sec.open !== null
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            FButton { text: "All macros"; onClicked: { sec.macro = ""; sec.adding = ""; } }
            FField { id: named; Layout.fillWidth: true; placeholder: sec.open ? sec.open.name : ""; onAccepted: if (text.trim() !== "") { Gear.send({ macro: sec.macro, name: text }); text = ""; } }
            FButton { text: "Rename"; visible: named.text.trim() !== ""; onClicked: named.accepted() }
        }
        Repeater {
            model: sec.open ? sec.open.says : []
            delegate: SettingRow {
                required property string modelData
                required property int index
                title: (index + 1) + ". " + modelData
                action: "Remove"
                onActivated: Gear.send({ macro: sec.macro, cut: index })
            }
        }
        SectionNote { visible: sec.open !== null && sec.open.says.length === 0; text: "Nothing in it yet. Add the first step:" }
        RowLayout {
            visible: sec.adding === ""
            spacing: 10
            FButton { text: "Add keys"; onClicked: sec.adding = "keys" }
            FButton { text: "Add text"; onClicked: { sec.adding = "text"; Qt.callLater(typed.focusInput); } }
            FButton { text: "Add a wait"; onClicked: sec.adding = "wait" }
        }
        KeyCatch { visible: sec.adding === "keys"; prompt: "Press a key, or a few together"; onCaught: codes => { sec.adding = ""; Gear.send({ macro: sec.macro, add: { keys: codes } }); } onCanceled: sec.adding = "" }
        RowLayout {
            Layout.fillWidth: true
            visible: sec.adding === "text"
            spacing: 10
            FField { id: typed; Layout.fillWidth: true; placeholder: "What it should type"; onAccepted: if (text !== "") { Gear.send({ macro: sec.macro, add: { text: text } }); text = ""; sec.adding = ""; } }
            FButton { text: "Add"; primary: true; onClicked: typed.accepted() }
            FButton { text: "Cancel"; onClicked: { typed.text = ""; sec.adding = ""; } }
        }
        Flow {
            Layout.fillWidth: true
            visible: sec.adding === "wait"
            spacing: 8
            Repeater {
                model: [50, 100, 250, 500, 1000, 2000, 5000]
                delegate: GearChip { required property int modelData; text: modelData / 1000 + " s"; onClicked: { sec.adding = ""; Gear.send({ macro: sec.macro, add: { wait: modelData } }); } }
            }
            FButton { text: "Cancel"; onClicked: sec.adding = "" }
        }
        FButton { text: "Remove this macro"; onClicked: { var m = sec.macro; sec.macro = ""; Gear.send({ macro: m, remove: true }); } }
    }
}
