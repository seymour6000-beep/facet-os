//! "When this, do that", and the choices kept in ~/.config/facet/core.json.
use crate::{actions, util::*};
use serde_json::{json, Map, Value};
use std::path::PathBuf;

pub fn file() -> PathBuf { config_home().join("facet/core.json") }

/// Anything wrong in the file is left out, so a damaged one never stops Core.
pub fn load() -> Value { clean(&read_json(&file())) }
pub fn save(v: &Value) -> bool { write_whole(&file(), &serde_json::to_string_pretty(&clean(v)).unwrap_or_default()).is_ok() }

pub fn clean(v: &Value) -> Value {
    let games: Map<String, Value> = v["games"].as_object().into_iter().flatten().filter(|(k, _)| is_id(k)).take(500)
        .filter_map(|(k, m)| { let m: Map<String, Value> = actions::from_map(m.as_object()?).into_iter().filter(|a| matches!(a.0.as_str(), "volume" | "sound" | "mouse" | "eq" | "lights" | "dpi")).collect(); (!m.is_empty()).then(|| (k.clone(), json!(m))) }).collect();
    json!({
        "quiet": v["quiet"].as_bool().unwrap_or(true),
        "saves": v["saves"].as_bool().unwrap_or(true),
        "games": games,
        "scenes": scenes(v),
        "geared": true,
        "rules": v["rules"].as_array().into_iter().flatten().filter_map(rule).take(50).collect::<Vec<_>>(),
    })
}

/// 3.0: the gears of the shifter. Never chosen yet: the five Alloy comes with.
pub const GEARS: usize = 6;
fn scenes(v: &Value) -> Vec<Value> {
    let given = v["scenes"].as_array().cloned().unwrap_or_else(|| json!([
        {"id": "racing", "name": "Trucking", "picture": "redrock", "icon": "truck", "do": {"dnd": true, "eq": "engines", "wallpaper": "redrock"}, "open": ["steam:270880"]},
        {"id": "gaming", "name": "Gaming", "picture": "nighthaul", "icon": "controller", "do": {"dnd": true, "wallpaper": "nighthaul"}, "big": true},
        {"id": "music", "name": "Music", "picture": "alloycopper", "icon": "music", "do": {"eq": "music", "wallpaper": "alloycopper"}, "open": ["facet-bandbox"]},
        {"id": "movie", "name": "Movie", "picture": "aurora", "icon": "video", "do": {"dnd": true, "eq": "movies", "lights": "off", "night": "off", "wallpaper": "aurora"}},
        {"id": "quiet", "name": "Quiet", "picture": "dunes", "icon": "night", "do": {"dnd": true, "volume": 30, "eq": "quiet", "wallpaper": "dunes"}},
    ]).as_array().cloned().unwrap());
    // 3.1: the first gear was Racing in 3.0. Never changed: it's Trucking now. (It keeps its id,
    // so it can still be left when the update came while it was on.)
    let was = json!({"id": "racing", "name": "Racing", "picture": "redrock", "icon": "wheel", "do": {"dnd": true, "eq": "engines", "lights": "#ff0000", "wallpaper": "redrock"}, "open": [], "big": false});
    let now = json!({"id": "racing", "name": "Trucking", "picture": "redrock", "icon": "truck", "do": {"dnd": true, "eq": "engines", "wallpaper": "redrock"}, "open": ["steam:270880"], "big": false});
    let building = json!({"id": "building", "name": "Building", "picture": "dunes", "icon": "home", "do": {"dnd": true, "eq": "quiet", "wallpaper": "dunes"}, "open": ["steam:1190970", "steam:362620"]});
    let mut out: Vec<Value> = vec![];
    for s in given.iter().filter_map(scene).map(|s| if s == was { now.clone() } else { s }) { if out.len() < GEARS && !out.iter().any(|o| o["id"] == s["id"]) { out.push(s); } }
    // 3.2: a sixth gear, once, where there's room for it. Removed means removed.
    if v["geared"] != json!(true) && out.len() < GEARS && !out.iter().any(|o| o["id"] == "building") { out.extend(scene(&building)); }
    out
}
/// An app by its desktop file's name, or a Steam game as "steam:270880". The shell opens it.
fn app(s: &str) -> bool { s.strip_prefix("steam:").map(is_id).unwrap_or(!s.is_empty() && s.len() <= 200 && s.starts_with(|c: char| c.is_alphanumeric()) && s.chars().all(|c| c.is_alphanumeric() || " ._-+()".contains(c))) }
/// {"id", "name", "picture", "icon", "do": {action: value}, "open": [app], "big": bool, "home": Harbour's scene}
pub fn scene(s: &Value) -> Option<Value> {
    let id = s["id"].as_str().filter(|x| is_word(x))?;
    let name: String = s["name"].as_str()?.split_whitespace().collect::<Vec<_>>().join(" ").chars().take(16).collect();
    if name.is_empty() { return None; }
    let word = |k: &str, other: &str| s[k].as_str().filter(|x| is_word(x)).unwrap_or(other).to_string();
    let todo: Map<String, Value> = s["do"].as_object().map(actions::from_map).unwrap_or_default().into_iter().filter(|a| !matches!(a.0.as_str(), "message" | "dpi" | "mouse")).collect();
    let open: Vec<&str> = s["open"].as_array().into_iter().flatten().filter_map(|a| a.as_str()).filter(|a| app(a)).take(5).collect();
    let mut out = json!({"id": id, "name": name, "picture": word("picture", "alloy"), "icon": word("icon", "apps"), "do": todo, "open": open, "big": s["big"] == json!(true)});
    // 3.3: one of Harbour's scenes, by name (the shell asks Harbour for it)
    let home: String = s["home"].as_str().unwrap_or("").chars().filter(|c| !c.is_control()).take(40).collect();
    if !home.trim().is_empty() { out["home"] = json!(home.trim()); }
    Some(out)
}

/// {"id", "on", "when": {"type", "value"}, "do": {action: value}}
pub fn rule(r: &Value) -> Option<Value> {
    let id = r["id"].as_str().filter(|s| is_word(s))?;
    let (t, v) = (r["when"]["type"].as_str()?, r["when"]["value"].as_str().unwrap_or(""));
    let ok = match t {
        "game" => v == "any" || is_id(v),
        "time" => minutes(v).is_some(),
        "drive" | "signin" => v.is_empty(),
        _ => false,
    };
    let list = actions::from_map(r["do"].as_object()?);
    if !ok || list.is_empty() { return None; }
    Some(json!({"id": id, "on": r["on"].as_bool().unwrap_or(true), "when": {"type": t, "value": v}, "do": list.into_iter().collect::<Map<_, _>>()}))
}
/// "21:30" -> 1290
pub fn minutes(s: &str) -> Option<i64> {
    let (h, m) = s.split_once(':')?;
    if h.len() != 2 || m.len() != 2 { return None; }
    let (h, m): (i64, i64) = (h.parse().ok()?, m.parse().ok()?);
    ((0..24).contains(&h) && (0..60).contains(&m)).then_some(h * 60 + m)
}
/// The actions of every rule for this moment.
pub fn actions_for(cfg: &Value, t: &str, v: &str) -> Vec<(String, Value)> {
    let mut out: Vec<(String, Value)> = vec![];
    for r in cfg["rules"].as_array().into_iter().flatten().filter(|r| r["on"] == json!(true) && r["when"]["type"] == json!(t)) {
        let w = r["when"]["value"].as_str().unwrap_or("");
        if w == v || (t == "game" && w == "any") {
            for a in actions::from_map(r["do"].as_object().unwrap()) { out.retain(|o| o.0 != a.0); out.push(a); }
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn bad_rules_are_left_out() {
        let c = clean(&json!({"rules": [
            {"id": "a", "when": {"type": "game", "value": "270880"}, "do": {"dnd": true, "volume": 60, "run": "reboot"}},
            {"id": "b", "when": {"type": "game", "value": "x"}, "do": {"dnd": true}},
            {"id": "c", "when": {"type": "time", "value": "25:00"}, "do": {"dnd": true}},
            {"id": "d", "when": {"type": "drive"}, "do": {"run": "x"}}, 7]}));
        assert_eq!(c["rules"].as_array().unwrap().len(), 1);
        assert!(c["rules"][0]["do"].get("run").is_none());
        assert_eq!(c["quiet"], json!(true));
        assert_eq!(actions_for(&c, "game", "270880").len(), 2);
        assert!(actions_for(&c, "game", "1").is_empty());
    }
    #[test]
    fn scenes_are_checked() {
        assert_eq!(clean(&json!({}))["scenes"].as_array().unwrap().len(), 6);
        assert_eq!(clean(&json!({"scenes": [], "geared": true}))["scenes"], json!([]));
        assert_eq!(clean(&json!({"scenes": []}))["scenes"][0]["name"], "Building");
        // 3.0's Racing becomes Trucking, but only if it was never touched
        let mut old = json!({"id": "racing", "name": "Racing", "picture": "redrock", "icon": "wheel", "do": {"dnd": true, "eq": "engines", "lights": "#ff0000", "wallpaper": "redrock"}, "open": [], "big": false});
        assert_eq!(clean(&json!({"scenes": [old]}))["scenes"][0], clean(&json!({}))["scenes"][0]);
        old["open"] = json!(["steam:1551360"]);
        assert_eq!(clean(&json!({"scenes": [old]}))["scenes"][0], old);
        let c = clean(&json!({"geared": true, "scenes": [
            {"id": "a", "name": "  My   very long name for a scene", "picture": "../x", "do": {"volume": 40, "message": "hi", "run": "x"}, "open": ["steam:270880", "steam:x", "org.kde.kate", "-rf", "a/b", 7], "big": 1},
            {"id": "a", "name": "again"}, {"id": "B!", "name": "bad"}, {"id": "c", "name": " "}]}))["scenes"].clone();
        assert_eq!(c, json!([{"id": "a", "name": "My very long nam", "picture": "alloy", "icon": "apps", "do": {"volume": 40}, "open": ["steam:270880", "org.kde.kate"], "big": false}]));
        assert_eq!(clean(&clean(&json!({}))), clean(&json!({})));
    }
    #[test]
    fn clock() { assert_eq!(minutes("21:30"), Some(1290)); assert_eq!(minutes("9:30"), None); assert_eq!(minutes("24:00"), None); }
}
