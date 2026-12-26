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
        "rules": v["rules"].as_array().into_iter().flatten().filter_map(rule).take(50).collect::<Vec<_>>(),
    })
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
    fn clock() { assert_eq!(minutes("21:30"), Some(1290)); assert_eq!(minutes("9:30"), None); assert_eq!(minutes("24:00"), None); }
}
