.pragma library
// 3.3: Ask Alloy: what you type into Start, understood on this PC. No internet, no account, no AI.
// Pure functions (no Quickshell objects), so they're tested with Node (tests/ask_test.mjs).
//
// ask(text, world) gives null when it isn't something to do or to answer (Start searches as
// always), or a list of steps, each one of
//   { icon, title, line, act: {...} }      something to do, when you press Enter (Ask.qml does it)
//   { icon, title, line, act: null }       an answer
// `world` is what Alloy knows right now (Ask.qml).

function clean(s) {
    s = " " + String(s || "").toLowerCase().replace(/[’`]/g, "'").replace(/[?!]+/g, " ").replace(/\.(?=\s|$)/g, " ").replace(/\s+/g, " ") + " ";
    s = s.replace(/^ (hey |ok |okay )?alloy,? /, " ").replace(/ (please|now|for me) /g, " ").replace(/^ (can|could|would|will) you /, " ").replace(/^ (i want to|i'd like to|let's) /, " ");
    return s.trim();
}
function bare(s) { return (" " + s + " ").replace(/ (the|my|a|an|all|of|in|at|every|whole) /g, " ").replace(/ (the|my|a|an|all|of|in|at|every|whole) /g, " ").replace(/ (lights?|lamps?|bulbs?) /g, " ").replace(/\s+/g, " ").trim(); }
function same(a, b) { a = bare(clean(a)); b = bare(clean(b)); return a !== "" && (a === b || a === b + " room" || b === a + " room" || a === b + "s" || b === a + "s"); }
function many(n) { return (n < 0 ? "-" : "") + String(Math.abs(Math.round(n))).replace(/\B(?=(\d{3})+(?!\d))/g, ","); }
function step(icon, title, line, act) { return { icon: icon, title: title, line: line || "", act: act || null }; }
function cap(s) { return s.charAt(0).toUpperCase() + s.slice(1); }

// ── who you mean ──
function lightsFor(what, w) {
    var home = w.home;
    if (!home || !home.linked) return null;
    var t = clean(what);
    if (/^(all |every |everything|(all )?(of )?(the )?(house )?(lights?|lamps?)$|(the )?(whole )?house( lights)?$)/.test(t) && (bare(t) === "" || /^(everything|house)$/.test(bare(t)))) {
        var all = [];
        home.rooms.forEach(function (r) { all = all.concat(r.lights); });
        return all.length ? { name: "Every light", list: all } : null;
    }
    var i, j;
    for (i = 0; i < home.rooms.length; i++) if (same(home.rooms[i].name, t)) return { name: home.rooms[i].name, list: home.rooms[i].lights };
    for (i = 0; i < home.rooms.length; i++) for (j = 0; j < home.rooms[i].lights.length; j++) if (same(home.rooms[i].lights[j].name, t)) return { name: home.rooms[i].lights[j].name, list: [home.rooms[i].lights[j]] };
    return null;
}
function thing(what, kind, w) {
    var l = w.home && w.home.linked ? w.home.others.filter(function (o) { return !kind || o.kind === kind; }) : [];
    for (var i = 0; i < l.length; i++) if (same(l[i].name, what)) return l[i];
    if (kind === "lock" && l.length && /^(door|doors|house|front door|up)$/.test(bare(clean(what)))) return l.length === 1 ? l[0] : null;
    if (kind === "heat" && l.length === 1 && /^(heat|heating|thermostat|temperature)$/.test(bare(clean(what)))) return l[0];
    return null;
}
function level(l) { var on = l.filter(function (x) { return x.on; }); return on.length ? Math.round(on.reduce(function (t, x) { return t + x.bri; }, 0) / on.length) : 0; }
function wasLine(g) { var n = g.list.length, now = level(g.list); return (n === 1 ? "" : n + " lights, ") + (now ? "now at " + now + "%" : "now off"); }
function ids(g) { return g.list.map(function (l) { return l.id; }); }
function setLights(g, set, title) { return step("home", title, cap(wasLine(g)), { do: "lights", ids: ids(g), set: set, was: g.list.map(function (l) { return { id: l.id, on: l.on, bri: l.bri }; }) }); }
function gear(what, w) { var t = clean(what).replace(/ (gear|scene|mode)$/, ""); for (var i = 0; i < w.gears.length; i++) if (clean(w.gears[i].name) === t) return w.gears[i]; return null; }
function scene(what, w) { var t = clean(what).replace(/ (scene|mode|lights?)$/, "").replace(/^(the |home )/, ""); var l = w.home && w.home.linked ? w.home.scenes : []; for (var i = 0; i < l.length; i++) if (clean(l[i]) === t) return l[i]; return null; }

// ── one thing to do ──
function onOff(what, on, w) {
    var t = clean(what).replace(/^(the|my) /, "");
    if (/^night ?light$/.test(t)) return step("night", "Night light " + (on ? "on" : "off"), "", { do: "night", mode: on ? "on" : "off" });
    if (/^(do not disturb|dnd|quiet mode)$/.test(t)) return step(on ? "bell-off" : "bell", "Do not disturb " + (on ? "on" : "off"), on ? "No pop-ups until you turn it off" : "Pop-ups come through again", { do: "dnd", on: on });
    if (/^notifications?$/.test(t)) return step(on ? "bell" : "bell-off", "Notifications " + (on ? "on" : "off"), "", { do: "dnd", on: !on });
    if (/^(sound|volume)$/.test(t)) return step("sound", on ? "Unmute the sound" : "Mute the sound", "", { do: "mute", on: !on });
    if (/^(the )?(truck )?dashboard$/.test(t)) return step("display", "Truck dashboard " + (on ? "on" : "off"), on ? "For your tablet. Its address is in the Logbook" : "", { do: "dash", on: on });
    if (/^(pc|computer|this pc|it all)$/.test(t) && !on) return power("shut down");
    var plug = thing(what, "plug", w);
    if (plug) return step("power", "Turn " + (on ? "on " : "off ") + plug.name, "Now " + (plug.on ? "on" : "off"), { do: "other", id: plug.id, set: { on: on }, was: { on: plug.on } });
    var g = lightsFor(what, w);
    return g ? setLights(g, { on: on }, g.name + (on ? " on" : " off")) : null;
}
function setTo(what, n, w) {
    var t = clean(what).replace(/^(the|my) /, "");
    if (/^(sound|volume|it)$/.test(t)) return n > 100 ? null : step("sound", "Volume to " + n + "%", "Now at " + Math.round(w.volume * 100) + "%", { do: "volume", v: n / 100, was: w.volume });
    if (/^(heat|heating|thermostat|temperature|the temperature)$/.test(t) || thing(what, "heat", w) && !lightsFor(what, w)) {
        var h = thing(what, "heat", w);
        if (!h) return null;
        if ((h.min && n < h.min) || (h.max && n > h.max)) return step("warning", h.name + " goes from " + h.min + "° to " + h.max + "°", "", null);
        return step("home", h.name + " to " + n + "°", h.target !== null ? "Now set to " + h.target + "°" : "", { do: "other", id: h.id, set: { target: n }, was: { target: h.target } });
    }
    var g = lightsFor(what, w);
    if (!g || n > 100) return null;
    return n === 0 ? setLights(g, { on: false }, g.name + " off") : setLights(g, { on: true, bri: n }, g.name + " to " + n + "%");
}
function power(t) {
    if (/^(restart|reboot)( the| my| this)?( pc| computer)?$/.test(t)) return step("restart", "Restart the PC", "Asks first, with a countdown", { do: "power", id: "restart" });
    if (/^(shut ?down|turn off|switch off|power off)( the| my| this)?( pc| computer)?$/.test(t)) return step("power", "Shut down the PC", "Asks first, with a countdown", { do: "power", id: "shutdown" });
    if (/^(go to sleep|sleep the pc|put the pc to sleep|sleep mode)$/.test(t)) return step("sleep", "Put the PC to sleep", "", { do: "power", id: "sleep" });
    if (/^(sign out|log ?out|log off)$/.test(t)) return step("logout", "Sign out", "Asks first, with a countdown", { do: "power", id: "logout" });
    if (/^lock( the| my| this)?( pc| computer| screen)$/.test(t)) return step("lock", "Lock the PC", "", { do: "power", id: "lock" });
    return null;
}
function byName(list, t) {      // the whole name, or all of what you typed at its start
    var i, n;
    for (i = 0; i < list.length; i++) if (clean(list[i].name) === t) return list[i];
    var l = [];
    for (i = 0; i < list.length; i++) { n = clean(list[i].name); if (t.length >= 3 && (n.indexOf(t + " ") === 0 || n.indexOf(t + ":") === 0)) l.push(list[i]); }
    return l.length === 1 ? l[0] : null;
}
function doing(t, w) {
    var m, g, x, n;
    if ((x = power(t))) return x;
    if (/^(mute|unmute)( it| the sound| the pc)?$/.test(t)) { n = t.charAt(0) === "m"; return step("sound", n ? "Mute the sound" : "Unmute the sound", "", { do: "mute", on: n }); }
    if (/^(louder|turn it up|(turn )?(the )?(volume|sound) up|turn up the (volume|sound))$/.test(t)) return setTo("volume", Math.min(100, Math.round(w.volume * 100) + 15), w);
    if (/^(quieter|turn it down|(turn )?(the )?(volume|sound) down|turn down the (volume|sound))$/.test(t)) return setTo("volume", Math.max(0, Math.round(w.volume * 100) - 15), w);
    if (/^(check|fix) (my |the |this )?(pc|computer)$/.test(t) || t === "what's wrong with my pc") return step("shield-ok", "Check the PC", "Looks at sound, storage, drives and more", { do: "window", what: "doctor" });
    if (/^(neutral|(go|shift|back) (in)?to neutral|back to normal)$/.test(t)) return step("shifter", "Shift to neutral", "Everything back how it was", { do: "gear", id: "off" });
    if ((m = t.match(/^(?:shift|go|switch|change|put it) (?:in)?to (.+)$/)) || (m = t.match(/^(.+ (?:gear|scene|mode))$/)) || (m = t.match(/^(?:set|start|activate|do) (.+? (?:scene|mode))$/))) {
        g = gear(m[1], w);
        n = scene(m[1], w);
        if (g && !(/ lights?$/.test(m[1]))) return step("shifter", "Shift to " + g.name, w.gear === g.id ? "You're in it already" : "", { do: "gear", id: g.id });
        if (n) return step("home", n + " at home", "Harbour's scene, for every light in it", { do: "home-scene", name: n });
    }
    if ((m = t.match(/^(unlock|lock)(?: up)? (.+)$/)) && (x = thing(m[2], "lock", w))) {
        n = m[1] === "lock";
        if (x.locked === n) return step("lock", x.name + " is " + (n ? "locked" : "unlocked") + " already", "", null);
        return step("lock", (n ? "Lock " : "Unlock ") + x.name.toLowerCase(), n ? "" : "Anyone at the door can come in then", { do: "other", id: x.id, set: { locked: n } });
    }
    if ((m = t.match(/^(?:turn|switch|put|shut) (on|off) (.+)$/))) return onOff(m[2], m[1] === "on", w);
    if ((m = t.match(/^(?:turn|switch|put|shut) (.+) (on|off)$/)) || (m = t.match(/^(.+) (on|off)$/))) return onOff(m[1], m[2] === "on", w);
    if (/^lights? out$/.test(t)) return onOff("all lights", false, w);
    if ((m = t.match(/^(?:set |put |turn |dim |bring |make )?(.+?)(?: down| up)?(?: to| at) (\d{1,3}(?:\.5)?) ?(?:%|percent|degrees|°c?|c)?$/)) || (m = t.match(/^(volume|heat) (\d{1,3})%?$/)) || (m = t.match(/^(.+?) (\d{1,3})(?:%| percent)$/))) return setTo(m[1], Number(m[2]), w);
    if ((m = t.match(/^(dim|brighten|darken) (.+)$/)) && (g = lightsFor(m[2], w))) {
        n = level(g.list);
        n = m[1] === "brighten" ? Math.min(100, Math.max(30, n + 30)) : Math.max(5, Math.round((n || 50) / 2));
        return setLights(g, { on: true, bri: n }, g.name + " to " + n + "%");
    }
    if ((m = t.match(/^(open|start|launch|run|play) (.+)$/))) {
        n = m[2].replace(/^(the|my) /, "");
        if ((x = byName(w.games, n))) return step("play", "Play " + x.name, "", { do: "game", id: x.id });
        if (m[1] !== "play" && (x = byName(w.apps, n))) return step("apps", "Open " + x.name, "", { do: "app", id: x.id });
        if (m[1] === "play" && n === "music" && w.player) return step("music", "Play music", "", { do: "music", on: true });
    }
    if (/^(pause|stop)( the)?( music| song)?$/.test(t) && w.player) return step("music", "Pause the music", "", { do: "music", on: false });
    if (/^(next|skip)( the)?( this)?( song| track)$/.test(t) && w.player) return step("music", "The next song", "", { do: "music", next: true });
    return null;
}

// ── sums and sizes ──
function sum(t) {
    var s = t.replace(/^(what is|what's|calculate|how much is) /, "").replace(/(\d),(?=\d{3}(\D|$))/g, "$1").replace(/ (times|x) /g, "*").replace(/(\d) ?x ?(?=\d)/g, "$1*").replace(/ divided by /g, "/").replace(/ plus /g, "+").replace(/ minus /g, "-").replace(/×/g, "*").replace(/÷/g, "/").replace(/\$/g, "");
    var m = s.match(/^(\d+(?:\.\d+)?) ?(?:%|percent) (?:of|off) (\d+(?:\.\d+)?)$/);
    if (m) { var p = Number(m[1]) / 100 * Number(m[2]); return / off /.test(s) ? Number(m[2]) - p : p; }
    if (!/^[\d\s.+\-*\/()^]+$/.test(s) || !/\d\s*\)*\s*[+\-*\/^]\s*\(*\s*[\d.(-]/.test(s) || /^\d+-\d+(-\d+)+$/.test(s) || /^\d{1,4}\/\d{1,2}(\/\d{1,4})?$/.test(s)) return null;
    var i = 0;
    s = s.replace(/\s+/g, "");
    function fail() { throw 0; }
    function atom() {
        if (s[i] === "-") { i++; return -atom(); }
        if (s[i] === "(") { i++; var v = add(); if (s[i] !== ")") fail(); i++; return v; }
        var n = s.slice(i).match(/^\d*\.?\d+/) || s.slice(i).match(/^\d+\.?/);
        if (!n) fail();
        i += n[0].length;
        return Number(n[0]);
    }
    function pow() { var v = atom(); if (s[i] === "^") { i++; return Math.pow(v, pow()); } return v; }
    function mul() { var v = pow(); while (s[i] === "*" || s[i] === "/") { var o = s[i++], r = pow(); v = o === "*" ? v * r : v / r; } return v; }
    function add() { var v = mul(); while (s[i] === "+" || s[i] === "-") { var o = s[i++], r = mul(); v = o === "+" ? v + r : v - r; } return v; }
    try { var out = add(); return i === s.length && isFinite(out) ? out : null; } catch (e) { return null; }
}
function neat(n) { var r = Math.abs(n) >= 1000 ? Math.round(n * 100) / 100 : Number(n.toPrecision(7)); var p = String(r).split("."); return p[0].replace(/\B(?=(\d{3})+(?!\d))/g, ",") + (p[1] ? "." + p[1] : ""); }
var units = [
    [["km", "kilometers", "kilometres", "kilometer", "kilometre"], "km", "length", 1000], [["mi", "mile", "miles"], "miles", "length", 1609.344], [["m", "meters", "metres", "meter", "metre"], "m", "length", 1], [["cm"], "cm", "length", 0.01],
    [["ft", "feet", "foot"], "feet", "length", 0.3048], [["in", "inch", "inches"], "inches", "length", 0.0254], [["kg", "kilos", "kilograms", "kilogram"], "kg", "weight", 1], [["lb", "lbs", "pounds", "pound"], "lb", "weight", 0.45359237],
    [["g", "grams"], "g", "weight", 0.001], [["oz", "ounces"], "oz", "weight", 0.0283495], [["l", "liters", "litres", "liter", "litre"], "L", "room", 1], [["gal", "gallons", "gallon"], "US gallons", "room", 3.785411784], [["kmh", "km/h", "kph"], "km/h", "speed", 1], [["mph"], "mph", "speed", 1.609344]
];
function unit(s) { for (var i = 0; i < units.length; i++) if (units[i][0].indexOf(s) >= 0) return units[i]; return null; }
function convert(t) {
    var m = t.match(/^(?:what is |what's |convert |how much is )?(-?\d+(?:\.\d+)?) ?(?:°|degrees )?([a-z\/]+) (?:in|to|into|as) ([a-z\/]+)$/);
    if (!m) return null;
    var n = Number(m[1]), a = m[2], b = m[3];
    if (/^(c|celsius)$/.test(a) && /^(f|fahrenheit)$/.test(b)) return [neat(n) + "°C", neat(Math.round((n * 9 / 5 + 32) * 10) / 10) + "°F"];
    if (/^(f|fahrenheit)$/.test(a) && /^(c|celsius)$/.test(b)) return [neat(n) + "°F", neat(Math.round((n - 32) * 5 / 9 * 10) / 10) + "°C"];
    var x = unit(a), v = unit(b);
    if (!x || !v || x[2] !== v[2]) return null;
    return [neat(n) + " " + x[1], neat(Math.round(n * x[3] / v[3] * 100) / 100) + " " + v[1]];
}

// ── the car (Alloy only looks at it) ──
function aboutCar(t, w) {
    var c = w.home && w.home.linked && w.home.cars && w.home.cars[0];
    if (!c) return null;
    var it = "(?:(?:the|my) )?(?:truck|car|pickup|vehicle|ford|" + clean(c.name).replace(/[^a-z0-9 ]/g, "") + ")";
    function is(re) { return new RegExp("^(?:" + re.replace(/IT/g, it) + ")$").test(t); }
    var full = c.fuel !== null ? c.fuel : c.charge, far = c.range !== null ? many(c.range) + " " + c.rangeUnit : "";
    if (is("(?:is|are) IT (?:locked|unlocked)") || is("did i lock IT")) return c.locked === null ? null : step("lock", "The " + c.name + " is " + (c.locked ? "locked" : "unlocked"), c.locked ? "" : "Lock it with FordPass or your key", null);
    if (is("(?:lock|unlock|start|open) IT")) return step("lock", "Alloy can only look at the " + c.name, "FordPass or your key does that", null);
    if (is("how much (?:gas|fuel|charge)(?: is| do i have| does IT have)?(?: left)?(?: in IT)?(?: left)?") || is("(?:do i|does IT) need (?:gas|fuel)") || is("how full is IT") || is("how far can (?:IT|i) (?:go|drive)(?: in IT)?") || is("IT(?:'s)? (?:gas|fuel|range|battery)") || is("(?:gas|fuel) level"))
        return full === null ? null : step("wheel", Math.round(full) + "%" + (far ? ", about " + far : ""), full <= 15 ? "Fill it up soon" : (c.fuel !== null ? "In the " + c.name + "'s tank" : "In the " + c.name + "'s battery"), null);
    if (is("(?:how are |are |check |what's |what are )?(?:IT(?:'s)? |the |my )?tires?(?: pressures?)?(?: ok| okay| low| fine)?(?: on IT)?") && /tire/.test(t)) {
        if (!c.tires.length) return null;
        var low = c.tires.filter(function (x) { return x.low; });
        return step("wheel", low.length ? low.map(function (x) { return x.name; }).join(" and ") + (low.length === 1 ? " is low" : " are low") : "Your tires are fine", (low.length ? low : c.tires).map(function (x) { return x.pressure; }).filter(function (x) { return x; }).join(", "), null);
    }
    if (is("how (?:many (?:km|kilometers|kilometres|miles)|much) (?:is |are |does )?(?:on )?IT(?: have)?(?: on it)?") || is("IT(?:'s)? odometer")) return c.odometer === null ? null : step("wheel", many(c.odometer) + " " + c.odometerUnit, "On the " + c.name, null);
    return null;
}

// ── a question ──
function answer(t, w) {
    var x = sum(t), c, h;
    if (x === null && (c = aboutCar(t, w))) return c;
    if (x !== null) return step("search", neat(x), t.replace(/^(what is|what's|calculate|how much is) /, ""), null);
    if ((c = convert(t))) return step("search", c[1], c[0], null);
    if (/^(what time is it|what's the time|the time|time)$/.test(t)) return step("clock", w.time, w.date, null);
    if (/^(what day is it|what's the date|what is the date|what's today|today's date)( today)?$/.test(t)) return step("calendar", w.date, w.time, null);
    if (/^(is |how )?(my |the |this )?(pc|computer|graphics card|gpu|cpu|processor)( is)? ?(too )?(hot|warm|overheating)( is .+)?$/.test(t) || /^(how (hot|warm) is )(my |the |this )?(pc|computer|graphics card|gpu|cpu|processor)$/.test(t) || /^(pc|gpu|cpu) temp(erature)?$/.test(t)) {
        if (!w.pc) return step("chip", "I can't see that right now", "The Live desktop's PC plate has it", null);
        var l = [], top = 0;
        if (w.pc.gpu && w.pc.gpu.temp !== null) { l.push("graphics card " + w.pc.gpu.temp + "°"); top = w.pc.gpu.temp; }
        if (w.pc.cpu && w.pc.cpu.temp !== null && w.pc.cpu.temp !== undefined) { l.push("processor " + w.pc.cpu.temp + "°"); top = Math.max(top, w.pc.cpu.temp); }
        return l.length ? step("chip", top >= 88 ? "Yes, it's very hot" : top >= 80 ? "Hot, but still fine" : "No, it's fine", cap(l.join(", ")), null) : null;
    }
    if (/^(what's the |how's the |the )?weather( like)?( today| outside)?$/.test(t) || /^how (cold|warm|hot) is it( outside| out)?$/.test(t) || /^will it (rain|snow)( today)?$/.test(t)) {
        if (!w.weather) return step("weather-partly", "I don't have the weather right now", "", null);
        return step("weather-" + w.weather.icon, w.weather.temp + "°, " + w.weather.word.toLowerCase(), "High " + w.weather.high + "°, low " + w.weather.low + "°" + (w.weather.warning ? ". " + w.weather.warning : ""), null);
    }
    if (/^how much (did|have) i (make|made|earn|earned|drive for|making)( trucking| driving)?( this week)?$/.test(t) || /^how (far|much) did i drive( this week)?$/.test(t) || /^(truck|trucking|deliveries)( this week)$/.test(t)) {
        if (!w.truck) return step("truck", "Nothing delivered this week", "The Logbook writes it down when you drive", null);
        var far = many(w.truck.far) + (w.truck.miles ? " miles" : " km"), pay = w.truck.money + many(w.truck.pay);
        return /^how far|did i drive( this week)?$/.test(t) ? step("truck", far, pay + " from " + w.truck.trips + (w.truck.trips === 1 ? " delivery" : " deliveries") + " this week", null) : step("truck", pay, w.truck.trips + (w.truck.trips === 1 ? " delivery" : " deliveries") + ", " + far + " this week", null);
    }
    if (/^(how's|how is) my company( doing)?$/.test(t) || /^how much (money )?does my company have$/.test(t) || /^my company$/.test(t)) return w.company ? step("grid", (w.company.money < 0 ? "-$" : "$") + many(Math.abs(w.company.money)), w.company.name + (w.company.up === null ? "" : ", " + (w.company.up < 0 ? "down" : "up") + " $" + many(Math.abs(w.company.up)) + " in the last month"), null) : null;
    if (/^how much (space|storage|room)( is| do i have)?( left| free)?( on my pc)?$/.test(t)) return step("drive", "See your storage", "What's full, and what takes the room", { do: "settings", page: "storage" });
    if (/^(what version|which version|what alloy|which alloy)( of alloy)?( is this| do i have| am i on)?$/.test(t)) return step("update", "Alloy OS " + w.version, "", null);
    if (/^(how much )?(battery|charge)( does)?( is)?( on| left on)? my phone( have)?( have left)?$/.test(t) || /^phone battery$/.test(t) || /^my phone's battery$/.test(t)) return w.phone ? step("phone", w.phone.battery + "%", w.phone.name + (w.phone.charging ? ", charging" : ""), null) : step("phone", "Your phone isn't near", "", null);
    if (/^(are|is) (the |my )?(doors?|house|front door|back door) (all )?(locked|unlocked|open)$/.test(t) || /^did i lock (the |my )?(door|house|front door|back door)$/.test(t)) {
        h = w.home && w.home.linked ? w.home.others.filter(function (o) { return o.kind === "lock"; }) : [];
        if (!h.length) return null;
        var open = h.filter(function (o) { return !o.locked; });
        return open.length ? step("lock", open.map(function (o) { return o.name; }).join(" and ") + (open.length === 1 ? " is" : " are") + " unlocked", "Press Enter to lock " + (open.length === 1 ? "it" : "them"), open.length === 1 ? { do: "other", id: open[0].id, set: { locked: true } } : null) : step("lock", h.length === 1 ? h[0].name + " is locked" : "Everything is locked", "", null);
    }
    if (/^(which|what) lights are on$/.test(t) || /^are (any|the) lights on$/.test(t) || /^did i leave (a|any|the) lights? on$/.test(t)) {
        if (!w.home || !w.home.linked) return null;
        h = w.home.rooms.filter(function (r) { return r.on; });
        return h.length ? step("home", h.map(function (r) { return r.name; }).join(", "), "Everything else is off", null) : step("home", "Every light is off", "", null);
    }
    return null;
}

function one(t, w) { return t === "" ? null : answer(t, w) || doing(t, w); }
function ask(text, w) {
    var t = clean(text);
    if (t.length < 3 || t.length > 160) return null;
    var whole = one(t, w);
    if (whole) return [whole];
    var parts = t.split(/ and then | then | and |, ?/).map(function (p) { return p.trim(); }).filter(function (p) { return p !== ""; });
    if (parts.length < 2 || parts.length > 5) return null;
    // "turn on the kitchen and the hall": the second one means the same
    var out = [], verb = "", tail = "";
    var last = parts[parts.length - 1].match(/ (on|off)$| to \d{1,3}%?$/);
    for (var i = 0; i < parts.length; i++) {
        var s = one(parts[i], w) || (verb ? one(verb + parts[i], w) : null) || (tail ? one(parts[i] + tail, w) : null) || (last ? one(parts[i] + last[0], w) : null);
        if (!s) return null;
        var v = parts[i].match(/^((?:turn|switch|put|shut) (?:on|off)|open|lock|dim|brighten) /);
        if (v) verb = v[1] + " ";
        var e = parts[i].match(/ (on|off)$| to \d{1,3}%?$/);
        if (e) tail = e[0];
        out.push(s);
    }
    return out;
}
if (typeof module !== "undefined") module.exports = { ask: ask };
