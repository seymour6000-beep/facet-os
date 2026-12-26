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
        "theme" | "accent" => v.as_str().is_some_and(|s| is_word(s) && s != "status"),
        // 6.1: an equalizer preset, or "off"
        "eq" => v.as_str().is_some_and(is_word),
        // 6.2: Corsair lights: "off", "accent", "mine", an effect or a colour. DPI: a number, or "mine" (going back)
        "lights" => v.as_str().is_some_and(|s| is_word(s) || (s.len() == 7 && s.starts_with('#') && s[1..].bytes().all(|c| c.is_ascii_hexdigit()))),
        "dpi" => v.as_i64().is_some_and(|n| (100..=26000).contains(&n)) || v == &json!("mine"),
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
        "theme" | "accent" => { let (c, o) = run(&["facet-look", kind, "status"], 10); (c == 0 && is_word(&o)).then(|| json!(o)) }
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
        "theme" | "accent" => run(&["facet-look", kind, s], 30).0,
        "message" => { notify("Vertex", s); 0 }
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
        assert!(valid("dpi", &json!(800)) && valid("dpi", &json!("mine")) && !valid("dpi", &json!(50)) && !valid("dpi", &json!("800")));
        assert!(!valid("message", &json!("")) && !valid("theme", &json!("status")));
    }
}
