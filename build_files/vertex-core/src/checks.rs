//! The update self-check: do the things you rely on still work?
use crate::util::*;
use serde_json::{json, Value};

const SHELL: &str = "/usr/share/vertex/quickshell/facet/shell.qml";

fn taskbar() -> bool { run(&["qs", "-p", SHELL, "ipc", "show"], 10).0 == 0 }
fn sound() -> bool {
    let (c, o) = run(&["wpctl", "inspect", "@DEFAULT_AUDIO_SINK@"], 10);
    c == 0 && !o.contains("auto_null")
}
fn internet() -> bool { let (c, o) = run(&["nmcli", "-t", "-g", "CONNECTIVITY", "general"], 10); c == 0 && o == "full" }
fn graphics() -> bool {
    let sys = env_or("VERTEX_CORE_SYS", "");
    let nvidia = std::fs::read_dir(format!("{sys}/sys/bus/pci/devices")).into_iter().flatten().flatten().any(|d| {
        let r = |f: &str| std::fs::read_to_string(d.path().join(f)).unwrap_or_default();
        r("vendor").trim() == "0x10de" && r("class").trim().starts_with("0x03")
    });
    let card = std::fs::read_dir(format!("{sys}/dev/dri")).into_iter().flatten().flatten().any(|d| d.file_name().to_string_lossy().starts_with("renderD"));
    card && (!nvidia || std::path::Path::new(&format!("{sys}/proc/driver/nvidia/version")).exists())
}

/// {"sound": true, "internet": true, "taskbar": true, "graphics": true}
pub fn look() -> Value { json!({"sound": sound(), "internet": internet(), "taskbar": taskbar(), "graphics": graphics()}) }

/// What stopped working: it worked before the update and doesn't now. Something that
/// was already off (no speakers plugged in) isn't the update's doing.
pub fn broken(before: &Value, after: &Value) -> Vec<String> {
    ["sound", "internet", "taskbar", "graphics"].iter()
        .filter(|k| after[**k] == json!(false) && before[**k] != json!(false)).map(|k| k.to_string()).collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn only_what_the_update_broke() {
        let b = json!({"sound": false, "internet": true, "taskbar": true, "graphics": true});
        assert_eq!(broken(&b, &json!({"sound": false, "internet": true, "taskbar": true, "graphics": false})), vec!["graphics"]);
        assert_eq!(broken(&Value::Null, &json!({"sound": false, "internet": true, "taskbar": true, "graphics": true})), vec!["sound"]);
    }
}
