// 3.3: Ask Alloy, understood: what Start does with real sentences, and what it leaves alone.
import fs from "node:fs";
import vm from "node:vm";
const src = fs.readFileSync(new URL("../system_files/usr/share/vertex/quickshell/facet/lib/ask.js", import.meta.url), "utf8").replace(".pragma library", "");
const box = { module: {} };
vm.runInNewContext(src, box);
const ask = box.module.exports.ask;
const world = (more = {}) => ({
    gears: [{ id: "racing", name: "Trucking" }, { id: "movie", name: "Movie" }], gear: "", volume: 0.4, muted: false, pc: { gpu: { temp: 61 }, cpu: { temp: 54 } }, weather: { icon: "snow", temp: -3, word: "Light snow", high: -1, low: -8, warning: "" },
    truck: { far: 2004, miles: true, money: "$", pay: 112290, trips: 5 }, company: { name: "Tidewater", money: 4310000, up: 386000 }, version: "3.3.0", phone: { name: "Pixel", battery: 71, charging: false }, time: "9:41 AM", date: "Thursday, December 31", player: true,
    apps: [{ id: "facet-logbook", name: "Logbook" }, { id: "steam", name: "Steam" }, { id: "org.kde.kate", name: "Kate" }], games: [{ id: "270880", name: "American Truck Simulator" }, { id: "362620", name: "Software Inc." }], ...more });
let bad = 0;
const w = world();
// typed: [title, what it does], …
const does = (said, ...want) => { const r = ask(said, w); const got = r ? r.map(s => [s.title, s.act ? JSON.stringify(s.act, (k, v) => k === "was" ? undefined : v) : ""]) : null; const ok = r && r.length === want.length && want.every((x, i) => got[i][0] === x[0] && (x[1] === undefined || got[i][1] === x[1])); if (!ok) { bad++; console.log("WRONG", JSON.stringify(said), JSON.stringify(got)); } };
const leaves = said => { const r = ask(said, w); if (r) { bad++; console.log("SHOULD LEAVE ALONE", JSON.stringify(said), JSON.stringify(r)); } };
does("movie mode", ["Shift to Movie", '{"do":"gear","id":"movie"}']);
does("shift to trucking", ["Shift to Trucking"]);
does("neutral", ["Shift to neutral"]);
does("volume 30", ["Volume to 30%", '{"do":"volume","v":0.3}']);
does("turn it down", ["Volume to 25%"]);
does("turn on night light and do not disturb", ["Night light on"], ["Do not disturb on"]);
does("volume 30 and open the Logbook", ["Volume to 30%"], ["Open Logbook", '{"do":"app","id":"facet-logbook"}']);
does("Hey Alloy, mute the sound please", ["Mute the sound"]);
does("mute", ["Mute the sound"]);
does("do not disturb on", ["Do not disturb on", '{"do":"dnd","on":true}']);
does("turn off notifications", ["Notifications off", '{"do":"dnd","on":true}']);
does("night light on", ["Night light on"]);
does("play american truck simulator", ["Play American Truck Simulator", '{"do":"game","id":"270880"}']);
does("play software inc", ["Play Software Inc."]);
does("restart the pc", ["Restart the PC"]);
does("turn off the pc", ["Shut down the PC"]);
does("is my pc too hot?", ["No, it's fine", ""]);
does("how hot is my pc", ["No, it's fine"]);
does("how much did I make this week?", ["$112,290", ""]);
does("how far did i drive this week", ["2,004 miles"]);
does("how's my company doing", ["$4,310,000"]);
does("what's the weather", ["-3°, light snow"]);
does("what time is it?", ["9:41 AM"]);
does("phone battery", ["71%"]);
does("check my pc", ["Check the PC", '{"do":"window","what":"doctor"}']);
does("12% of 80", ["9.6", ""]);
does("20% off 1,250", ["1,000"]);
does("(3 + 4) * 2.5", ["17.5"]);
does("1200 x 12", ["14,400"]);
does("2^10", ["1,024"]);
does("what's 100 / 8", ["12.5"]);
does("100 km in miles", ["62.14 miles"]);
does("20 c to f", ["68°F"]);
does("pause the music", ["Pause the music"]);
for (const s of ["steam", "ka", "kate", "budget 2026", "budget notes.txt", "notes on", "how to turn on a light", "software inc", "logbook", "living", "movie", "lock", "open sesame", "play the piano", "2026-12-31", "12/31", "7", "1.5", "files and folders", "garage on", "set", "report 40%", "windows", "3.3.0", "kitchen", "restart steam", "turn", "a, b", "photos from 2024", "truck", "maverick", "american truck", "ford", "gas", "()", "1/0", "-", "make a list to 5"]) leaves(s);
// the house and the car aren't Alloy's to do anything about
for (const s of ["kitchen on", "turn off all the lights", "lights to 40", "lock the door", "unlock the front door", "heat to 20", "is my truck locked", "how much gas do i have", "dim the bedroom"]) leaves(s);
// 3.4: … unless it's linked to Ford: then it can look
const truck = world({ car: { name: "Maverick", fuel: 68.4, charge: null, range: 410, rangeUnit: "km", odometer: 8214, odometerUnit: "km", locked: true, tires: [{ name: "Front left", pressure: "35 psi", low: false }, { name: "Rear left", pressure: "29 psi", low: true }] } });
const knows = (said, title) => { const r = ask(said, truck); if (!r || r.length !== 1 || r[0].title !== title || r[0].act) { bad++; console.log("TRUCK", JSON.stringify(said), JSON.stringify(r)); } };
for (const s of ["is my truck locked?", "is the maverick locked", "did I lock the truck"]) knows(s, "The Maverick is locked");
for (const s of ["how much gas is in the truck", "how much gas do I have left", "do I need gas", "truck range", "how far can I drive", "maverick fuel"]) knows(s, "68%, about 410 km");
for (const s of ["how are my tires", "tire pressure", "truck tires", "are my tires ok"]) knows(s, "Rear left is low");
knows("lock the truck", "Aphelion can only look at the Maverick");
knows("how many km are on the truck", "8,214 km");
for (const s of ["truck", "maverick", "american truck", "ford", "how far did i drive"]) { const r = ask(s, truck); if (r && /Maverick|68%|8,214/.test(JSON.stringify(r))) { bad++; console.log("TRUCK SHOULD NOT", s, JSON.stringify(r)); } }
console.log(bad ? bad + " wrong" : "Ask Alloy understands: all right");
process.exit(bad ? 1 : 0);
