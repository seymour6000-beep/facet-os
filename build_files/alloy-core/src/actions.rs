//! Things Core may change for a rule or a game, and how each goes back.
//! A fixed list: nothing written in a rule is ever run as a command.
use crate::util::*;
use serde_json::{json, Map, Value};
use std::path::PathBuf;

/// Is this one of the known actions, with a value it can take?
pub fn valid(kind: &str, v: &Value) -> bool {
    match kind {
        "volume" => v.as_i64().is_some_and(|n| (0..=100).contains(&n)),
        "mouse" => v.as_i64().is_some_and(|n| (-100..=100).contains(&n)),
        "dnd" => v.is_boolean(),
        "night" => matches!(v.as_str(), Some("off" | "sunset" | "on")),
        "theme" => v.as_str().is_some_and(|s| is_word(s) && s != "status"),
        // 6.1: an equalizer preset, or "off"
        "eq" => v.as_str().is_some_and(is_word),
        // 6.2: Corsair lights: "off", "accent", "mine", an effect or a colour. DPI: a number, or "mine" (going back)
        "lights" => v.as_str().is_some_and(|s| is_word(s) || (s.len() == 7 && s.starts_with('#') && s[1..].bytes().all(|c| c.is_ascii_hexdigit()))),
        "dpi" => v.as_i64().is_some_and(|n| (100..=26000).contains(&n)) || v == &json!("mine"),
        // 3.0: a background, by its name
        "wallpaper" => v.as_str().is_some_and(|s| is_word(s) && !matches!(s, "status" | "current" | "list" | "picture")),
        // PipeWire's own name for a sound device
        "sound" => v.as_str().is_some_and(|s| s.len() <= 200 && s.starts_with(|c: char| c.is_ascii_alphanumeric()) && s.bytes().all(|c| c.is_ascii_alphanumeric() || b"._:-+@".contains(&c))),
        "message" => v.as_str().is_some_and(|s| !s.trim().is_empty() && s.chars().count() <= 200 && !s.contains('\n')),
        _ => false,
    }
}
/// These can be put back; a message can't.
fn returns(kind: &str) -> bool { kind != "message" }

fn get(kind: &str) -> Option<Value> {
    match kind {
        "volume" => {
            let (c, o) = run(&["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"], 5);
            let n: f64 = o.split_whitespace().nth(1)?.parse().ok()?;
            (c == 0).then(|| json!((n * 100.0).round() as i64))
        }
        "sound" => { let (c, o) = run(&["pactl", "get-default-sink"], 5); (c == 0 && valid("sound", &json!(o))).then(|| json!(o)) }
        "mouse" => ask(&["facet-system", "mouse"], 15).get("speed").and_then(|v| v.as_i64()).map(|n| json!(n)),
        "dnd" => { let (c, o) = run(&["facet-dnd", "status"], 5); (c == 0).then(|| json!(o == "on")) }
        "night" => Some(json!(match std::fs::read_to_string(facet_state().join("night-mode")).unwrap_or_default().trim() { "on" => "on", "sunset" => "sunset", _ => "off" })),
        "eq" => { let (c, o) = run(&[&lib("eq.py"), "current"], 10); (c == 0 && is_word(&o)).then(|| json!(o)) }
        "lights" | "dpi" => {
            let (c, o) = run(&[&lib("gear.py"), "get", kind], 10);
            let v = o.parse::<i64>().map(|n| json!(n)).unwrap_or(json!(o));
            (c == 0 && valid(kind, &v)).then_some(v)
        }
        "wallpaper" => { let (c, o) = run(&["facet-wallpaper", "current"], 10); (c == 0 && valid(kind, &json!(o))).then(|| json!(o)) }
        "theme" => { let (c, o) = run(&["facet-look", kind, "status"], 10); (c == 0 && is_word(&o)).then(|| json!(o)) }
        _ => None,
    }
}
fn set(kind: &str, v: &Value) -> bool {
    if !valid(kind, v) { return false; }
    let s = v.as_str().unwrap_or("");
    let n = v.as_i64().unwrap_or(0);
    0 == match kind {
        "volume" => run(&["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", &format!("{n}%")], 5).0,
        "sound" => run(&["pactl", "set-default-sink", s], 5).0,
        "mouse" => run(&["facet-system", "mouse", "speed", &n.to_string()], 15).0,
        "dnd" => run(&["facet-dnd", if v == &json!(true) { "on" } else { "off" }], 5).0,
        "night" => run(&["facet-settings", "set", "nightmode", s], 15).0,
        "eq" => run(&[&lib("eq.py"), "use", s], 10).0,
        "lights" => run(&[&lib("gear.py"), "use", kind, s], 10).0,
        "dpi" => { let d = if s.is_empty() { n.to_string() } else { s.into() }; run(&[&lib("gear.py"), "use", kind, &d], 10).0 }
        "theme" => run(&["facet-look", kind, s], 30).0,
        "wallpaper" => run(&["facet-wallpaper", s], 20).0,
        "message" => { notify("Alloy", s); 0 }
        _ => 1,
    }
}

/// What was changed for the game that's running, kept on disk so it still goes back
/// after a crash or a power cut.
fn ledger() -> PathBuf { core_state().join("put-back.json") }

/// Do these. With `back`, remember what was there before (the first time only).
pub fn apply(list: &[(String, Value)], back: bool) -> Vec<String> {
    let mut failed = vec![];
    let mut led = read_json(&ledger()).as_array().cloned().unwrap_or_default();
    // the sound device first: the volume belongs to it
    let mut l: Vec<&(String, Value)> = list.iter().filter(|a| valid(&a.0, &a.1)).collect();
    l.sort_by_key(|a| (a.0 != "sound", a.0 != "volume"));
    for (k, v) in l {
        if back && returns(k) && !led.iter().any(|e| e[0] == json!(k)) {
            match get(k) {
                Some(old) => {
                    led.push(json!([k, old]));
                    if write_whole(&ledger(), &json!(led).to_string()).is_err() { led.pop(); failed.push(k.clone()); continue; }
                }
                None => { failed.push(k.clone()); continue; }     // can't be put back later: leave it alone
            }
        }
        if !set(k, v) { failed.push(k.clone()); }
    }
    failed
}
pub fn put_back() -> bool {
    let led = read_json(&ledger()).as_array().cloned().unwrap_or_default();
    // last changed, first back: the volume on the game's device, then the device
    for e in led.iter().rev() { if let Some(k) = e[0].as_str() { set(k, &e[1]); } }
    let _ = std::fs::remove_file(ledger());
    !led.is_empty()
}

/// 3.0: what a scene changed, and what was there before it. Kept on disk, so leaving the
/// scene works after a restart too.
fn scene_file() -> PathBuf { core_state().join("scene.json") }
pub fn scene_on() -> Option<String> { read_json(&scene_file())["scene"].as_str().filter(|s| is_word(s)).map(|s| s.to_string()) }
/// Go to a scene (or, with None, back to how it was). From one scene to another, only what
/// the new one doesn't set goes back. While a game's own settings are on, those stay, and
/// the scene's are what the game goes back to.
pub fn scene(id: Option<&str>, list: &[(String, Value)]) -> Vec<String> {
    let mut failed = vec![];
    let mut game = read_json(&ledger()).as_array().cloned().unwrap_or_default();
    let mut old = read_json(&scene_file())["back"].as_array().cloned().unwrap_or_default();
    let mut l: Vec<&(String, Value)> = list.iter().filter(|a| valid(&a.0, &a.1) && returns(&a.0)).collect();
    l.sort_by_key(|a| (a.0 != "sound", a.0 != "volume"));
    fn put(game: &mut [Value], k: &str, v: &Value) -> bool {
        match game.iter().position(|e| e[0] == json!(k)) {
            Some(i) => { game[i] = json!([k, v]); write_whole(&ledger(), &json!(game).to_string()).is_ok() }
            None => set(k, v),
        }
    }
    let note = |id: Option<&str>, old: &[Value]| write_whole(&scene_file(), &json!({"scene": id, "back": old}).to_string()).is_ok();
    for i in (0..old.len()).rev() {
        let k = old[i][0].as_str().unwrap_or("").to_string();
        if l.iter().any(|a| a.0 == k) { continue; }
        put(&mut game, &k, &old[i][1]);
        old.remove(i);
    }
    let Some(id) = id else { let _ = std::fs::remove_file(scene_file()); return failed };
    for (k, v) in l {
        if !old.iter().any(|e| e[0] == json!(k)) {
            let was = game.iter().find(|e| e[0] == json!(k)).map(|e| e[1].clone()).or_else(|| get(k));
            // can't be put back later: leave it alone (no Corsair lights on this PC is no trouble)
            let Some(was) = was else { if k != "lights" { failed.push(k.clone()); } continue };
            old.push(json!([k, was]));
            if !note(Some(id), &old) { old.pop(); failed.push(k.clone()); continue; }
        }
        if !put(&mut game, k, v) { failed.push(k.clone()); }
    }
    if !note(Some(id), &old) { failed.push("remembering the scene".into()); }
    failed
}

/// Volume and sound device you can pick from, for Settings.
pub fn sounds() -> Value {
    let a = ask(&["pactl", "--format=json", "list", "sinks"], 5);
    json!(a.as_array().cloned().unwrap_or_default().iter()
        .filter_map(|s| Some(json!({"id": s["name"].as_str().filter(|n| valid("sound", &json!(n)) && !n.starts_with("vertex.equalizer"))?, "name": s["description"].as_str().unwrap_or("Speakers")})))
        .collect::<Vec<_>>())
}

/// {"volume": 60, ...} as a list of actions; anything unknown is left out.
pub fn from_map(m: &Map<String, Value>) -> Vec<(String, Value)> {
    m.iter().filter(|(k, v)| valid(k, v)).map(|(k, v)| (k.clone(), v.clone())).collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn only_known_actions() {
        assert!(valid("volume", &json!(60)) && !valid("volume", &json!(101)) && !valid("volume", &json!("60")));
        assert!(!valid("run", &json!("rm -rf ~")) && !valid("theme", &json!("--help")) && !valid("theme", &json!("a b")));
        assert!(valid("sound", &json!("alsa_output.usb-Corsair_HS80-00.analog-stereo")) && !valid("sound", &json!("-x")) && !valid("sound", &json!("a;b")));
        assert!(valid("lights", &json!("#ff0000")) && valid("lights", &json!("rainbow")) && !valid("lights", &json!("#ff000g")) && !valid("lights", &json!("--x")));
        assert!(valid("wallpaper", &json!("redrock")) && !valid("wallpaper", &json!("picture")) && !valid("wallpaper", &json!("/etc/x")));
        assert!(valid("dpi", &json!(800)) && valid("dpi", &json!("mine")) && !valid("dpi", &json!(50)) && !valid("dpi", &json!("800")));
        assert!(!valid("message", &json!("")) && !valid("theme", &json!("status")));
    }
}
