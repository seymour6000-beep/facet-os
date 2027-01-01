// Node tests for lib/logic.js (the QML JavaScript library).
import fs from "node:fs";
import vm from "node:vm";
import assert from "node:assert/strict";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const src = fs.readFileSync(path.join(here, "../system_files/usr/share/vertex/quickshell/facet/lib/logic.js"), "utf8")
    .replace(/^\.pragma library\s*$/m, "");
const L = {};
const J = v => JSON.parse(JSON.stringify(v));
vm.runInNewContext(src + "\n;Object.assign(L,{score,rank,bars,wifiIcon,volumeIcon,percent,batteryIcon,parse,webSearchUrl,greeting,noteBlocks,osLabel});", { L });

const apps = [
    { name: "Google Chrome", generic: "Web Browser", keywords: ["internet", "web"] },
    { name: "Steam", generic: "Game launcher", keywords: ["games"] },
    { name: "Dolphin", generic: "File Manager", keywords: ["files", "explorer"] },
    { name: "Konsole", generic: "Terminal", keywords: [] },
    { name: "System Settings", generic: "", keywords: ["control panel"] },
];
let n = 0;
const t = (name, fn) => { fn(); n++; };

t("empty query returns all alphabetically", () =>
    assert.deepEqual(J(L.rank(apps, "").map(a => a.name)), ["Dolphin", "Google Chrome", "Konsole", "Steam", "System Settings"]));
t("prefix wins", () => assert.equal(L.rank(apps, "st")[0].name, "Steam"));
t("word prefix", () => assert.equal(L.rank(apps, "chrome")[0].name, "Google Chrome"));
t("generic name", () => assert.equal(L.rank(apps, "browser")[0].name, "Google Chrome"));
t("keyword", () => assert.equal(L.rank(apps, "explorer")[0].name, "Dolphin"));
t("fuzzy letters", () => assert.equal(L.rank(apps, "gchr")[0].name, "Google Chrome"));
t("no match", () => assert.equal(L.rank(apps, "zzqx").length, 0));
t("dedupe by id", () => assert.equal(L.rank([{ id: "a", name: "A" }, { id: "a", name: "A" }], "").length, 1));
t("skips junk", () => assert.equal(L.rank([null, {}, { name: "X" }], "").length, 1));
t("bars", () => { assert.equal(L.bars(90), 4); assert.equal(L.bars(55), 3); assert.equal(L.bars(30), 2); assert.equal(L.bars(5), 1); assert.equal(L.bars(0), 0); });
t("wifi icon", () => { assert.match(L.wifiIcon(80, true), /excellent/); assert.match(L.wifiIcon(80, false), /offline/); });
t("volume icon", () => { assert.match(L.volumeIcon(0.5, true), /muted/); assert.match(L.volumeIcon(0.9, false), /high/); assert.match(L.volumeIcon(0.2, false), /low/); });
t("percent both scales", () => { assert.equal(L.percent(0.42), 42); assert.equal(L.percent(42), 42); assert.equal(L.percent(1), 100); });
t("battery icon", () => { assert.equal(L.batteryIcon(47, false), "battery-050-symbolic"); assert.equal(L.batteryIcon(100, true), "battery-100-charging-symbolic"); assert.equal(L.batteryIcon(3, false), "battery-000-symbolic"); });
t("parse", () => { assert.deepEqual(J(L.parse('{"a":1}', null)), { a: 1 }); assert.equal(L.parse("oops", 7), 7); assert.equal(L.parse("", 3), 3); });
t("web url", () => {
    assert.equal(L.webSearchUrl("youtube.com"), "https://youtube.com");
    assert.equal(L.webSearchUrl("https://x.org/a"), "https://x.org/a");
    assert.equal(L.webSearchUrl("best rpg 2026"), "https://www.google.com/search?q=best%20rpg%202026");
});
t("greeting", () => { assert.equal(L.greeting(9), "Good morning"); assert.equal(L.greeting(20), "Good evening"); });
t("the system's name", () => {
    assert.equal(L.osLabel("4.0.0"), "Alloy 27 OS 4.0.0");
    assert.equal(L.osLabel("10.2.0"), "Alloy 27 OS 10.2.0");
    assert.equal(L.osLabel("3.3.1"), "Alloy OS 3.3.1");      // going back to one from before
    assert.equal(L.osLabel(""), "Alloy 27 OS");              // not read yet
});
t("release notes", () => {
    const b = J(L.noteBlocks("## 4.0.0\nIntro <img src=x>\n\n**New**\n- **Files.** Fast & `tidy`\n  still the same point\n  - inner\n"));
    assert.deepEqual(b.map(x => x.kind), ["version", "text", "heading", "bullet", "sub"]);
    assert.equal(b[1].html, "Intro &lt;img src=x&gt;");
    assert.equal(b[3].html, "<b>Files.</b> Fast &amp; tidy still the same point");
    assert.equal(L.noteBlocks("").length, 0);
});
console.log(`logic.js: ${n} tests passed`);
