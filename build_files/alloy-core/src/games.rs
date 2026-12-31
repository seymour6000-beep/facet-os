//! Which Steam game is running, and what the installed ones are called.
use crate::util::*;
use std::collections::BTreeMap;
use std::path::PathBuf;

pub fn steam_roots() -> Vec<PathBuf> {
    let mut v: Vec<PathBuf> = vec![];
    for p in [data_dir().join("Steam"), home().join(".steam/steam"), home().join(".var/app/com.valvesoftware.Steam/.local/share/Steam")] {
        if let Ok(p) = p.canonicalize() { if p.join("steamapps").is_dir() && !v.contains(&p) { v.push(p); } }
    }
    v
}

fn quoted(line: &str) -> Vec<String> {
    let (mut out, mut cur, mut on, mut esc) = (vec![], String::new(), false, false);
    for c in line.chars() {
        if esc { cur.push(c); esc = false; }
        else if on && c == '\\' { esc = true; }
        else if c == '"' { if on { out.push(std::mem::take(&mut cur)); } on = !on; }
        else if on { cur.push(c); }
    }
    out
}

/// Every Steam library folder (games on another drive too).
pub fn libraries() -> Vec<PathBuf> {
    let mut v: Vec<PathBuf> = vec![];
    for r in steam_roots() {
        let mut found = vec![r.clone()];
        if let Ok(t) = std::fs::read_to_string(r.join("steamapps/libraryfolders.vdf")) {
            for l in t.lines() { let q = quoted(l); if q.len() == 2 && q[0].eq_ignore_ascii_case("path") { found.push(PathBuf::from(&q[1])); } }
        }
        for f in found { if let Ok(f) = f.canonicalize() { if !v.contains(&f) { v.push(f); } } }
    }
    v
}

const TOOLS: &[&str] = &["228980", "1070560", "1391110", "1628350", "1493710", "2180100", "1826330", "1161040", "250820"];

pub fn installed() -> BTreeMap<String, String> {
    let mut m = BTreeMap::new();
    for l in libraries() {
        let Ok(d) = std::fs::read_dir(l.join("steamapps")) else { continue };
        for e in d.flatten() {
            let n = e.file_name().to_string_lossy().into_owned();
            let Some(id) = n.strip_prefix("appmanifest_").and_then(|x| x.strip_suffix(".acf")) else { continue };
            if !is_id(id) || TOOLS.contains(&id) { continue; }
            let Ok(t) = std::fs::read_to_string(e.path()) else { continue };
            for line in t.lines() {
                let q = quoted(line);
                if q.len() == 2 && q[0] == "name" {
                    let low = q[1].to_lowercase();
                    if !(low.starts_with("proton ") || low.starts_with("steam linux runtime") || low.starts_with("steamworks")) { m.insert(id.to_string(), q[1].clone()); }
                    break;
                }
            }
        }
    }
    m
}

/// 3.2: the folder a game is installed in.
pub fn folder(id: &str) -> Option<PathBuf> {
    if !is_id(id) { return None; }
    libraries().into_iter().find_map(|l| {
        let t = std::fs::read_to_string(l.join("steamapps").join(format!("appmanifest_{id}.acf"))).ok()?;
        let name = t.lines().map(quoted).find(|q| q.len() == 2 && q[0].eq_ignore_ascii_case("installdir"))?.remove(1);
        if name.is_empty() || name.contains('/') || name == "." || name == ".." { return None; }
        let all = l.join("steamapps/common").canonicalize().ok()?;
        all.join(name).canonicalize().ok().filter(|p| p.is_dir() && p.starts_with(&all) && *p != all)
    })
}

/// My own programs' command lines.
fn commands() -> Vec<Vec<String>> {
    use std::os::unix::fs::MetadataExt;
    let me = unsafe { libc::getuid() };
    let mut out = vec![];
    let Ok(d) = std::fs::read_dir(proc_root()) else { return out };
    for e in d.flatten() {
        if !e.file_name().to_string_lossy().bytes().all(|b| b.is_ascii_digit()) { continue; }
        if e.metadata().map(|m| m.uid()).unwrap_or(u32::MAX) != me { continue; }
        let Ok(raw) = std::fs::read(e.path().join("cmdline")) else { continue };
        let a: Vec<String> = raw.split(|b| *b == 0).filter(|p| !p.is_empty()).take(64).map(|p| String::from_utf8_lossy(p).into_owned()).collect();
        if !a.is_empty() { out.push(a); }
    }
    out
}

/// Steam starts every game under "reaper SteamLaunch AppId=N -- ...".
pub fn steam_id(args: &[String]) -> Option<String> {
    let at = args.iter().take(6).position(|a| a == "SteamLaunch")?;
    args[at..].iter().take(4).find_map(|a| a.strip_prefix("AppId=")).filter(|i| is_id(i) && *i != "0").map(|s| s.to_string())
}

pub struct Seen { pub game: Option<String>, pub other: bool }

pub fn scan() -> Seen {
    let mut s = Seen { game: None, other: false };
    for a in commands() {
        if s.game.is_none() { s.game = steam_id(&a); }
        let exe = a[0].rsplit(['/', '\\']).next().unwrap_or("").to_lowercase();
        if exe == "gamescope" || exe == "gamescope-wl" { s.other = true; }
    }
    s
}

#[cfg(test)]
mod tests {
    use super::*;
    fn v(a: &[&str]) -> Vec<String> { a.iter().map(|s| s.to_string()).collect() }
    #[test]
    fn finds_the_game() {
        assert_eq!(steam_id(&v(&["/x/reaper", "SteamLaunch", "AppId=270880", "--", "ats"])), Some("270880".into()));
        assert_eq!(steam_id(&v(&["/x/reaper", "SteamLaunch", "AppId=../x", "--"])), None);
        assert_eq!(steam_id(&v(&["grep", "AppId=270880"])), None);
    }
    #[test]
    fn reads_steam_lines() { assert_eq!(quoted("\t\"path\"\t\t\"/mnt/My \\\"Games\\\"\""), vec!["path", "/mnt/My \"Games\""]); }
}
