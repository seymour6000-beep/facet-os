// Structural checks for the Facet QML (no Qt needed):
//  - brackets/braces balance (strings and comments respected)
//  - every type used is a Facet component, a known Qt/Quickshell type, or a singleton
//  - singletons have `pragma Singleton`
//  - `onX:` handlers on Facet components match a declared signal/property of that
//    component or of its base type
//  - Logic.<fn> calls exist in lib/logic.js; property ids referenced exist
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

// Usage: node qml_lint.mjs [facet|facet-media]   (facet-media = Facet Photos/Player, 1.3.0)
const target = process.argv[2] || "facet";
const qsRoot = path.join(path.dirname(fileURLToPath(import.meta.url)), "../system_files/usr/share/vertex/quickshell");
const dir = path.join(qsRoot, "facet");
const ownDir = path.join(qsRoot, target);
// facet-media gets these copied from the shell at build time
const shared = target === "facet-mail" ? ["Theme", "Glass", "HaloLine", "SlantBox", "Grain", "MenuStrip", "Icon", "IconButton"]
    : target === "facet-write" ? ["Theme", "Glass", "HaloLine", "SlantBox", "Grain", "MenuStrip", "Icon", "IconButton", "FButton"]
    : target === "facet-bandbox" ? ["Theme", "Glass", "HaloLine", "SlantBox", "Grain", "MenuStrip", "Icon", "IconButton", "FButton", "FSlider", "FSwitch"]
    : target === "facet-tasks" ? ["Theme", "Prism", "HaloLine", "SlantBox", "Grain", "MenuStrip", "VCard", "Icon", "FButton"]
    : target === "facet-store" ? ["Theme", "Prism", "HaloLine", "SlantBox", "Grain", "MenuStrip", "VCard", "Icon", "IconButton", "FButton"]
    : target === "facet-files" ? ["FolderList", "Theme", "Prism", "HaloLine", "SlantBox", "Grain", "MenuStrip", "VCard", "Icon", "IconButton", "FButton"]
    : ["FolderList", "Theme", "Glass", "HaloLine", "SlantBox", "Grain", "MenuStrip", "Icon", "IconButton", "FSlider"];
const where = {};
for (const f of fs.readdirSync(ownDir).filter(f => f.endsWith(".qml"))) where[f] = path.join(ownDir, f);
if (target !== "facet") for (const n of shared) if (!where[n + ".qml"]) where[n + ".qml"] = path.join(dir, n + ".qml");
const files = Object.keys(where);
const comps = new Set(files.map(f => f.replace(".qml", "")));
const errors = [];
const err = (f, m) => errors.push(`${f}: ${m}`);

const known = new Set(`Matrix4x4 Scale Shape ShapePath PathPolyline PathCubic PathLine PathArc PathMove LinearGradient RadialGradient IdleInhibitor Item Rectangle Text TextInput Image Column Row Repeater MouseArea Timer Gradient GradientStop
Transition ListModel Behavior ColorAnimation NumberAnimation FrameAnimation ShaderEffect Canvas Flickable GridView ColumnLayout RowLayout GridLayout MultiEffect PathSvg Component
ShellRoot Variants Scope PanelWindow Singleton Process StdioCollector SplitParser IpcHandler SystemClock Region QsMenuOpener
PwObjectTracker QtObject TextMetrics Connections Flow SequentialAnimation FileView TextEdit HoverHandler TapHandler DragHandler MultiPointTouchArea Binding ParallelAnimation PropertyAction PauseAnimation ScriptAction
ScriptModel FontMetrics FloatingWindow MediaPlayer AudioOutput VideoOutput FolderListModel DropArea Loader ListView Grid Shortcut Translate DragHandler NotificationServer LazyLoader PolkitAgent PamContext WlSessionLock WlSessionLockSurface Socket ParticleSystem ImageParticle Emitter AngleDirection Wander Gravity ScreencopyView`.split(/\s+/));
const enums = new Set(`Qt Font Text TextInput Image GridView Flickable Easing Gradient WlrLayershell WlrLayer WlrKeyboardFocus ExclusionMode
SystemClock UPowerDeviceState Math JSON Quickshell Pipewire UPower SystemTray DesktopEntries Logic Layout TextEdit ListView
MediaPlayer VideoOutput FolderListModel ToplevelManager Greetd PamResult NotificationUrgency`.split(/\s+/));

const logicSrc = fs.readFileSync(path.join(dir, "lib/logic.js"), "utf8");
const logicFns = new Set([...logicSrc.matchAll(/^function (\w+)/gm)].map(m => m[1]));

// Strip strings and comments (keeps length/lines roughly) for structure checks.
function strip(src) {
    let out = "", i = 0;
    while (i < src.length) {
        const c = src[i], n = src[i + 1];
        if (c === "/" && n === "/") { while (i < src.length && src[i] !== "\n") i++; continue; }
        if (c === "/" && n === "*") { i += 2; while (i < src.length && !(src[i] === "*" && src[i + 1] === "/")) i++; i += 2; continue; }
        if (c === '"' || c === "'" || c === "`") {
            const q = c; out += q; i++;
            while (i < src.length && src[i] !== q) { if (src[i] === "\\") i++; i++; }
            out += q; i++; continue;
        }
        // regex literal after ( or , or =  (logic.js style)
        out += c; i++;
    }
    return out;
}

const info = {};
for (const f of files) {
    const src = fs.readFileSync(where[f], "utf8");
    const s = strip(src);
    // balance
    const stack = [], pairs = { "}": "{", ")": "(", "]": "[" };
    let line = 1;
    for (const ch of s) {
        if (ch === "\n") line++;
        if ("{([".includes(ch)) stack.push([ch, line]);
        else if (pairs[ch]) {
            const top = stack.pop();
            if (!top || top[0] !== pairs[ch]) { err(f, `unbalanced '${ch}' at line ${line}`); break; }
        }
    }
    if (stack.length) err(f, `unclosed '${stack[stack.length - 1][0]}' from line ${stack[stack.length - 1][1]}`);

    const root = (s.match(/^\s*([A-Z]\w*)\s*\{/m) || [])[1];
    const signals = [...s.matchAll(/^\s*signal\s+(\w+)/gm)].map(m => m[1]);
    const props = [...s.matchAll(/^\s*(?:default\s+|readonly\s+|required\s+)*property\s+[\w<>]+\s+(\w+)/gm)].map(m => m[1]);
    const aliases = [...s.matchAll(/^\s*(?:default\s+)?property\s+alias\s+(\w+)/gm)].map(m => m[1]);
    info[f.replace(".qml", "")] = { root, signals, props: props.concat(aliases), src, s, singleton: /pragma Singleton/.test(src) };
}

const baseHandlers = { FolderListModel: ["statusChanged", "countChanged", "folderChanged"],
    Rectangle: ["clicked"], Item: [], Canvas: ["paint"], ColumnLayout: [], PanelWindow: [],
};
const commonChanged = p => p.endsWith("Changed");

// Long text must be able to wrap or shorten (1.2.5): a Text with a long
// literal sentence and neither wrapMode nor elide grows past its window.
for (const [name, fi] of Object.entries(info)) {
    const src = fi.src;
    for (const m of src.matchAll(/\bText\s*\{/g)) {
        let depth = 0, i = m.index + m[0].length - 1, end = -1;
        for (; i < src.length; i++) {
            if (src[i] === "{") depth++;
            else if (src[i] === "}") { depth--; if (depth === 0) { end = i; break; } }
        }
        if (end < 0) continue;
        const block = src.slice(m.index, end);
        const own = block.replace(/\{[^{}]*\}/g, "");   // ignore nested items' text
        const lits = [...own.matchAll(/\btext:[^\n]*/g)].map(t => t[0]);
        const longest = Math.max(0, ...lits.flatMap(l => [...l.matchAll(/"([^"]*)"/g)].map(q => q[1].length)));
        if (longest >= 60 && !/\bwrapMode\s*:/.test(block) && !/\belide\s*:/.test(block))
            err(name + ".qml", `long text without wrapMode/elide near: ${lits[0].slice(0, 70)}`);
    }
}

for (const [name, fi] of Object.entries(info)) {
    const f = name + ".qml";
    const s = fi.s;
    // types used (4.0: and inline `component Name: Base {` types declared in the file)
    const inline = new Set([...s.matchAll(/^\s*component\s+([A-Z]\w*)\s*:/gm)].map(m => m[1]));
    for (const m of s.matchAll(/(?:^|[\s:;{])([A-Z][A-Za-z0-9]*)\s*\{/g)) {
        const t = m[1];
        if (!known.has(t) && !comps.has(t) && !inline.has(t)) err(f, `unknown type '${t}'`);
    }
    // singleton usage
    for (const m of s.matchAll(/\b(Theme|Ui|Net|Audio|Battery|Apps|Updates|Display|Security|Phone|Weather)\.(\w+)/g)) {
        const target = info[m[1]];
        if (!target) { err(f, `${m[1]} isn't available in ${target === undefined ? "this app" : ""}`); continue; }
        if (!target.singleton) err(f, `${m[1]} used as singleton but lacks pragma Singleton`);
        const members = new Set(target.props.concat([...target.s.matchAll(/function\s+(\w+)/g)].map(x => x[1])));
        if (!members.has(m[2])) err(f, `${m[1]}.${m[2]} is not defined`);
    }
    // Logic functions
    for (const m of s.matchAll(/\bLogic\.(\w+)/g)) if (!logicFns.has(m[1])) err(f, `Logic.${m[1]} missing`);
    // handlers on Facet component instances: find "CompName {" blocks, scan first-level lines
    for (const comp of comps) {
        const re = new RegExp(`(^|[\\s{])${comp}\\s*\\{`, "g");
        let m;
        while ((m = re.exec(s))) {
            let depth = 0, i = m.index + m[0].length - 1, body = "";
            for (; i < s.length; i++) {
                if (s[i] === "{") depth++;
                if (s[i] === "}") { depth--; if (depth === 0) break; }
                if (depth === 1) body += s[i]; else if (depth > 1) body += " ";
            }
            const ci = info[comp];
            const allowed = new Set(ci.signals.concat(ci.props.map(p => p + "Changed")).concat(baseHandlers[ci.root] || []));
            // the file's own outermost block may also react to what the file itself declares
            if (!s.slice(0, m.index).includes("{")) for (const x of fi.signals.concat(fi.props.map(p => p + "Changed"))) allowed.add(x);
            for (const h of body.matchAll(/\bon([A-Z]\w*)\s*:/g)) {
                const sig = h[1][0].toLowerCase() + h[1].slice(1);
                if (allowed.has(sig)) continue;
                if (commonChanged(sig) && ["visibleChanged", "widthChanged", "heightChanged", "textChanged"].includes(sig)) continue;
                err(f, `handler on${h[1]} on ${comp} has no matching signal`);
            }
        }
    }
    // ids referenced as id.prop must exist (in this file) unless known globals
    const ids = new Set([...s.matchAll(/\bid:\s*(\w+)/g)].map(m => m[1]));
    // 1.6.0: local variables and parameters declared in this file are fine too
    for (const m of s.matchAll(/\b(?:var|let|const)\s+(\w+)/g)) ids.add(m[1]);
    for (const m of s.matchAll(/\bfunction\s*\w*\s*\(([^)]*)\)/g))
        for (const a of m[1].split(",")) { const n = a.split(":")[0].trim(); if (n) ids.add(n); }
    for (const m of s.matchAll(/\b(\w+)\s*=>/g)) ids.add(m[1]);
    for (const m of s.matchAll(/(?<![\w.])([a-z]\w*)\.(\w+)/g)) {
        const id = m[1];
        if (ids.has(id) || ["parent", "modelData", "event", "mouse", "wheel", "this", "console", "ctx", "e", "it", "item", "n", "r", "s", "p", "list", "out", "vals", "cmd", "net", "text", "status", "sink", "dev", "font", "anchors", "border", "easing", "data", "delta", "v", "checked", "x", "q", "o", "drop", "acct", "sourceSize", "margins", "grad", "r2", "when", "today", "yAxis", "translation", "drag", "origin", "children", "layer"].includes(id)) continue;
        if (/^(qsTr)$/.test(id)) continue;
        // property names of this file's root (e.g. `cur.art`) are fine
        if (info[name].props.includes(id)) continue;
        err(f, `reference to unknown id '${id}.${m[2]}'`);
    }
}

if (target === "facet") {
// shell.qml must instantiate the windows
const shell = info.shell.s;
for (const w of ["Taskbar", "Launcher", "ControlDeck", "PowerMenu", "UpdatesWindow", "UpdatePopup", "SettingsWindow", "Welcome", "WeatherFlyout", "CalendarFlyout"])
    if (!new RegExp(`\\b${w}\\s*\\{`).test(shell)) err("shell.qml", `${w} not created`);
if (!/^\/\/@ pragma UseQApplication/m.test(info.shell.src)) err("shell.qml", "missing UseQApplication pragma (tray menus)");

// 1.1.0: menus must not darken the screen. No full-window tinted Rectangle in these.
for (const w of ["Launcher", "ControlDeck", "PowerMenu", "UpdatesWindow", "SettingsWindow"]) {
    const src = info[w].src;
    for (const m of src.matchAll(/Rectangle\s*\{[^{}]*anchors\.fill:\s*parent[^{}]*\n\s*color:\s*Qt\.rgba\(([^)]*)\)/g)) {
        const a = parseFloat(m[1].split(",")[3]);
        if (a > 0.0) err(w + ".qml", `full-screen tinted backdrop (alpha ${a}) — menus must not darken the screen`);
    }
    if (/Qt\.rgba\(0\.01, 0\.02, 0\.05/.test(src)) err(w + ".qml", "old dark scrim colour still present");
}
} else {
    if (target === "facet-media" && (!/\bPhotos\s*\{/.test(info.shell.s) || !/\bPlayer\s*\{/.test(info.shell.s))) err("shell.qml", "Photos/Player not created");
    if (target === "facet-mail" && !/\bMail\s*\{/.test(info.shell.s)) err("shell.qml", "Mail not created");
}

if (errors.length) { console.error(errors.join("\n")); console.error(`qml lint: ${errors.length} problem(s)`); process.exit(1); }
console.log(`qml lint (${target}): ${files.length} files OK`);
