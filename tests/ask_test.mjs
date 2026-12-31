// 3.3: Ask Alloy, understood: what Start does with real sentences, and what it leaves alone.
import fs from "node:fs";
import vm from "node:vm";
const src = fs.readFileSync(new URL("../system_files/usr/share/vertex/quickshell/facet/lib/ask.js", import.meta.url), "utf8").replace(".pragma library", "");
const box = { module: {} };
vm.runInNewContext(src, box);
const ask = box.module.exports.ask;
const L = (id, name, on, bri) => ({ id, name, on, bri, online: true });
const world = (more = {}) => ({
    home: { linked: true, scenes: ["Evening", "Movie", "Bright", "All off", "Cozy"], rooms: [{ name: "Living room", on: true, lights: [L("light.sofa", "Sofa", true, 60), L("light.lamp", "Reading lamp", false, 100)] }, { name: "Kitchen", on: false, lights: [L("light.k", "Kitchen", false, 80)] }, { name: "Bedroom", on: true, lights: [L("light.b1", "Bed left", true, 35), L("light.b2", "Bed right", true, 35)] }],
        others: [{ id: "lock.f", name: "Front door", kind: "lock", locked: false, online: true }, { id: "climate.h", name: "Hallway", kind: "heat", target: 21, min: 7, max: 30, online: true }, { id: "switch.t", name: "Christmas tree", kind: "plug", on: true, online: true }],
        cars: [{ id: "car1", name: "Maverick", fuel: 68, charge: null, range: 410, rangeUnit: "km", odometer: 8214, odometerUnit: "km", locked: true, tires: [{ at: "frontLeft", name: "Front left", pressure: "241 kPa", low: false }, { at: "rearLeft", name: "Rear left", pressure: "198 kPa", low: true }] }] },
    gears: [{ id: "racing", name: "Trucking" }, { id: "movie", name: "Movie" }], gear: "", volume: 0.4, muted: false, pc: { gpu: { temp: 61 }, cpu: { temp: 54 } }, weather: { icon: "snow", temp: -3, word: "Light snow", high: -1, low: -8, warning: "" },
    truck: { far: 2004, miles: true, money: "$", pay: 112290, trips: 5 }, company: { name: "Tidewater", money: 4310000, up: 386000 }, version: "3.3.0", phone: { name: "Pixel", battery: 71, charging: false }, time: "9:41 AM", date: "Thursday, December 31", player: true,
    apps: [{ id: "facet-logbook", name: "Logbook" }, { id: "steam", name: "Steam" }, { id: "org.kde.kate", name: "Kate" }], games: [{ id: "270880", name: "American Truck Simulator" }, { id: "362620", name: "Software Inc." }], ...more });
let bad = 0;
const w = world();
// typed: [title, what it does], …
const does = (said, ...want) => { const r = ask(said, w); const got = r ? r.map(s => [s.title, s.act ? JSON.stringify(s.act, (k, v) => k === "was" ? undefined : v) : ""]) : null; const ok = r && r.length === want.length && want.every((x, i) => got[i][0] === x[0] && (x[1] === undefined || got[i][1] === x[1])); if (!ok) { bad++; console.log("WRONG", JSON.stringify(said), JSON.stringify(got)); } };
const leaves = said => { const r = ask(said, w); if (r) { bad++; console.log("SHOULD LEAVE ALONE", JSON.stringify(said), JSON.stringify(r)); } };
does("bedroom lights to 20", ["Bedroom to 20%", '{"do":"lights","ids":["light.b1","light.b2"],"set":{"on":true,"bri":20}}']);
does("Turn the kitchen on and open the Logbook", ["Kitchen on"], ["Open Logbook", '{"do":"app","id":"facet-logbook"}']);
does("turn off the kitchen and the bedroom", ["Kitchen off"], ["Bedroom off"]);
does("kitchen and bedroom to 40", ["Kitchen to 40%"], ["Bedroom to 40%"]);
does("Hey Alloy, turn on the living room please", ["Living room on"]);
does("living room off", ["Living room off"]);
does("turn off all the lights", ["Every light off", '{"do":"lights","ids":["light.sofa","light.lamp","light.k","light.b1","light.b2"],"set":{"on":false}}']);
does("lights out", ["Every light off"]);
does("lights to 50%", ["Every light to 50%"]);
does("reading lamp on", ["Reading lamp on", '{"do":"lights","ids":["light.lamp"],"set":{"on":true}}']);
does("dim the bedroom", ["Bedroom to 18%"]);
does("turn off the christmas tree", ["Turn off Christmas tree", '{"do":"other","id":"switch.t","set":{"on":false}}']);
does("set the heat to 19", ["Hallway to 19°", '{"do":"other","id":"climate.h","set":{"target":19}}']);
does("heat to 45", ["Hallway goes from 7° to 30°", ""]);
does("lock the door", ["Lock front door", '{"do":"other","id":"lock.f","set":{"locked":true}}']);
does("unlock the front door", ["Front door is unlocked already", ""]);
does("is the front door locked?", ["Front door is unlocked"]);
does("did i leave any lights on", ["Living room, Bedroom", ""]);
does("movie mode", ["Shift to Movie", '{"do":"gear","id":"movie"}']);
does("cozy scene", ["Cozy at home", '{"do":"home-scene","name":"Cozy"}']);
does("shift to trucking", ["Shift to Trucking"]);
does("neutral", ["Shift to neutral"]);
does("volume 30", ["Volume to 30%", '{"do":"volume","v":0.3}']);
does("turn it down", ["Volume to 25%"]);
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
for (const s of ["is my truck locked?", "is the maverick locked", "did I lock the truck"]) does(s, ["The Maverick is locked", ""]);
for (const s of ["how much gas is in the truck", "how much gas do I have left", "do I need gas", "truck range", "how far can I drive", "maverick fuel"]) does(s, ["68%, about 410 km", ""]);
for (const s of ["how are my tires", "tire pressure", "truck tires", "are my tires ok"]) does(s, ["Rear left is low", ""]);
does("lock the truck", ["Alloy can only look at the Maverick", ""]);
does("how many km are on the truck", ["8,214 km", ""]);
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
// without Harbour, the house isn't understood
const alone = world({ home: { linked: false, rooms: [], others: [], scenes: [] } });
for (const s of ["kitchen on", "lock the door", "lights to 40", "did i lock the door"]) if (ask(s, alone)) { bad++; console.log("NO HOUSE", s); }
console.log(bad ? bad + " wrong" : "Ask Alloy understands: all right");
process.exit(bad ? 1 : 0);
