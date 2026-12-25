//! Game save backups: a copy after each time you play, the last five kept.
use crate::{games, util::*};
use serde_json::{json, Value};
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};

const KEEP: usize = 5;
const MAX_BYTES: u64 = 500_000_000;
const MAX_FILES: usize = 20_000;

pub fn store() -> PathBuf { data_dir().join("vertex/saves") }

/// Not saves: caches, logs, and what Windows itself keeps in a Proton folder.
const SKIP: &[&str] = &["cache", "caches", "crash", "crashes", "crashdumps", "logs", "temp", "shadercache", "d3dscache",
    "microsoft", "webcache", "gpucache", "code cache", "nvidia", "nvidia corporation", "amd", "epicgameslauncher", "cef", "mod", "music", "screenshot"];

/// Games made for Linux keep their saves outside Steam's folders; the ones Vertex knows.
const NATIVE: &[(&str, &[&str])] = &[
    ("270880", &["American Truck Simulator/profiles", "American Truck Simulator/steam_profiles"]),
    ("227300", &["Euro Truck Simulator 2/profiles", "Euro Truck Simulator 2/steam_profiles"]),
];

/// The folders that can hold this game's saves.
pub fn places(id: &str) -> Vec<PathBuf> {
    let mut v: Vec<PathBuf> = vec![];
    if !is_id(id) { return v; }
    // keep to real folders below `root`: a link can point anywhere
    let mut add = |root: &Path, p: PathBuf| {
        if let (Ok(r), Ok(c)) = (root.canonicalize(), p.canonicalize()) {
            if c.is_dir() && c.starts_with(&r) && c != r && !v.contains(&c) && std::fs::read_dir(&c).is_ok_and(|mut d| d.next().is_some()) { v.push(c); }
        }
    };
    for lib in games::libraries() {
        let user = lib.join("steamapps/compatdata").join(id).join("pfx/drive_c/users/steamuser");
        for p in ["Documents", "Saved Games", "AppData/Roaming", "AppData/Local", "AppData/LocalLow"] { add(&user, user.join(p)); }
    }
    for r in games::steam_roots() {
        let u = r.join("userdata");
        for e in std::fs::read_dir(&u).into_iter().flatten().flatten() { add(&u, e.path().join(id).join("remote")); }
    }
    for (g, dirs) in NATIVE { if g == &id { for d in *dirs { add(&data_dir(), data_dir().join(d)); } } }
    v
}

struct File { rel: PathBuf, size: u64, time: i64 }

/// The files worth keeping. An error if it's far too much to be saves.
fn files(root: &Path) -> Result<Vec<File>, String> {
    let (mut out, mut todo, mut total) = (vec![], vec![root.to_path_buf()], 0u64);
    while let Some(d) = todo.pop() {
        for e in std::fs::read_dir(&d).map_err(|e| e.to_string())?.flatten() {
            let Ok(m) = e.path().symlink_metadata() else { continue };
            let name = e.file_name().to_string_lossy().to_lowercase();
            if m.is_dir() { if !SKIP.contains(&name.as_str()) { todo.push(e.path()); } }
            else if m.is_file() && !name.ends_with(".log") && !name.ends_with(".dmp") {
                total += m.len();
                out.push(File { rel: e.path().strip_prefix(root).unwrap().to_path_buf(), size: m.len(), time: m.mtime() });
                if total > MAX_BYTES || out.len() > MAX_FILES { return Err("too big to be saves".into()); }
            }
        }
    }
    out.sort_by(|a, b| a.rel.cmp(&b.rel));
    Ok(out)
}

pub fn list(id: &str) -> Vec<Value> {
    if !is_id(id) { return vec![]; }
    let mut v: Vec<Value> = std::fs::read_dir(store().join(id)).into_iter().flatten().flatten()
        .filter(|e| e.path().join("about.json").is_file())
        .filter_map(|e| { let a = read_json(&e.path().join("about.json")); let n = e.file_name().into_string().ok()?; is_copy(&n).then(|| json!({"copy": n, "made": a["made"], "files": a["files"], "bytes": a["bytes"], "why": a["why"], "name": a["name"]})) }).collect();
    v.sort_by_key(|a| std::cmp::Reverse(a["copy"].as_str().unwrap_or("").to_string()));
    v
}
fn is_copy(s: &str) -> bool { s.len() == 12 && s.bytes().all(|c| c.is_ascii_digit()) }

/// Copy a game's saves. Ok(false): nothing changed since last time, or nothing to copy.
pub fn backup(id: &str, name: &str, why: &str) -> Result<bool, String> {
    let mut parts = vec![];
    for p in places(id) {
        match files(&p) { Ok(f) if !f.is_empty() => parts.push((p, f)), Ok(_) => {}, Err(e) => log(&format!("saves: {} left out: {e}", p.display())) }
    }
    if parts.is_empty() { return Ok(false); }
    // what it all looks like: the same as last time means no new copy
    let mark = parts.iter().map(|(p, f)| format!("{}\n{}", p.display(), f.iter().map(|f| format!("{}|{}|{}\n", f.rel.display(), f.size, f.time)).collect::<String>())).collect::<String>();
    let game = store().join(id);
    if let Some(l) = list(id).first() {
        if std::fs::read_to_string(game.join(l["copy"].as_str().unwrap_or("")).join("mark")).is_ok_and(|m| m == mark) { return Ok(false); }
    }
    // always newer than the last one, even within a second or when the clock went back
    let n = now().max(list(id).first().and_then(|l| l["copy"].as_str()?.parse::<i64>().ok()).unwrap_or(0) + 1);
    let (tmp, done) = (game.join(".new"), game.join(format!("{n:012}")));
    let _ = std::fs::remove_dir_all(&tmp);
    std::fs::create_dir_all(&tmp).map_err(|e| e.to_string())?;
    let result = (|| {
        for (i, (p, f)) in parts.iter().enumerate() {
            let l = tmp.join("list");
            use std::os::unix::ffi::OsStrExt;
            let mut b = vec![];
            for x in f { b.extend_from_slice(b"./"); b.extend_from_slice(x.rel.as_os_str().as_bytes()); b.push(0); }
            std::fs::write(&l, b).map_err(|e| e.to_string())?;
            let (tar, dir, l) = (tmp.join(format!("{i}.tar.gz")), p.to_string_lossy().into_owned(), l.to_string_lossy().into_owned());
            let (c, _) = run(&["nice", "-n", "19", "tar", "-czf", &tar.to_string_lossy(), "-C", &dir, "--null", "--no-recursion", "-T", &l], 600);
            // 1: a file changed while it was read, so this copy might not open
            if c != 0 { return Err("the saves couldn't be copied (is the drive full?)".to_string()); }
        }
        let _ = std::fs::remove_file(tmp.join("list"));
        std::fs::write(tmp.join("mark"), &mark).map_err(|e| e.to_string())?;
        write_whole(&tmp.join("about.json"), &json!({"made": n, "name": name, "why": why, "folders": parts.iter().map(|p| p.0.to_string_lossy().into_owned()).collect::<Vec<_>>(),
            "files": parts.iter().map(|p| p.1.len()).sum::<usize>(), "bytes": parts.iter().flat_map(|p| p.1.iter()).map(|f| f.size).sum::<u64>()}).to_string()).map_err(|e| e.to_string())?;
        std::fs::rename(&tmp, &done).map_err(|e| e.to_string())
    })();
    if let Err(e) = result { let _ = std::fs::remove_dir_all(&tmp); return Err(e); }
    for old in list(id).iter().skip(KEEP) { let _ = std::fs::remove_dir_all(game.join(old["copy"].as_str().unwrap_or(""))); }
    Ok(true)
}

/// Bring a copy back. What's there now is copied first, and stays if anything goes wrong.
pub fn restore(id: &str, copy: &str) -> Result<(), String> {
    if !is_id(id) || !is_copy(copy) { return Err("There's no such copy.".into()); }
    let from = store().join(id).join(copy);
    let about = read_json(&from.join("about.json"));
    let folders: Vec<PathBuf> = about["folders"].as_array().ok_or("That copy is damaged. Nothing was changed.")?.iter().filter_map(|f| f.as_str().map(PathBuf::from)).collect();
    // only into this game's own folders as they are now
    let ok = places(id);
    let allowed = |f: &PathBuf| ok.contains(f) || (!f.exists() && f.parent().and_then(|p| p.canonicalize().ok()).is_some_and(|p| games::libraries().iter().chain(games::steam_roots().iter()).chain([data_dir()].iter()).any(|r| p.starts_with(r))));
    if folders.is_empty() || !folders.iter().all(allowed) { return Err("The game's folder has moved since that copy. Nothing was changed.".into()); }
    // unpack everything first; only swap when it all worked
    let mut ready: Vec<(PathBuf, PathBuf)> = vec![];
    let clear = |r: &Vec<(PathBuf, PathBuf)>| for (n, _) in r { let _ = std::fs::remove_dir_all(n); };
    for (i, f) in folders.iter().enumerate() {
        let mut n = f.as_os_str().to_owned(); n.push(".vertex-new");
        let n = PathBuf::from(n);
        let _ = std::fs::remove_dir_all(&n);
        // start from what's there, so files a copy leaves out (caches, mods) stay
        let made = if f.is_dir() { run(&["cp", "-a", "--reflink=auto", "--", &f.to_string_lossy(), &n.to_string_lossy()], 600).0 == 0 } else { std::fs::create_dir_all(&n).is_ok() };
        ready.push((n.clone(), f.clone()));
        // saves made after this copy would mix with it: take the kept kinds out first
        if made { for x in files(&n).unwrap_or_default() { let _ = std::fs::remove_file(n.join(x.rel)); } }
        if !made || run(&["tar", "-xzf", &from.join(format!("{i}.tar.gz")).to_string_lossy(), "-C", &n.to_string_lossy()], 600).0 != 0 {
            clear(&ready);
            return Err("That copy couldn't be opened. Nothing was changed.".into());
        }
    }
    if let Err(e) = keep_now(id, copy, about["name"].as_str().unwrap_or("")) { clear(&ready); return Err(e); }
    let mut done: Vec<(PathBuf, PathBuf)> = vec![];
    for (n, f) in &ready {
        let mut o = f.as_os_str().to_owned(); o.push(".vertex-old");
        let o = PathBuf::from(o);
        let _ = std::fs::remove_dir_all(&o);
        let had = f.exists();
        if (had && std::fs::rename(f, &o).is_err()) || std::fs::rename(n, f).is_err() {
            if had && !f.exists() { let _ = std::fs::rename(&o, f); }
            for (o, f) in done.iter().rev() { let _ = std::fs::remove_dir_all(f); if o.exists() { let _ = std::fs::rename(o, f); } }
            clear(&ready);
            return Err("The saves couldn't be put in place. Nothing was changed.".into());
        }
        done.push((o, f.clone()));
    }
    for (o, _) in done { let _ = std::fs::remove_dir_all(o); }
    Ok(())
}
/// Copy the current saves before going back, without the oldest copy (maybe the one wanted) being dropped.
fn keep_now(id: &str, copy: &str, name: &str) -> Result<(), String> {
    let from = store().join(id).join(copy);
    let safe = store().join(id).join(".using");
    let _ = std::fs::remove_dir_all(&safe);
    let oldest = list(id).len() >= KEEP && list(id).last().is_some_and(|l| l["copy"] == copy);
    if oldest { std::fs::rename(&from, &safe).map_err(|e| e.to_string())?; }
    let r = backup(id, name, "Before going back");
    if oldest { let _ = std::fs::rename(&safe, &from); }
    r.map(|_| ()).map_err(|_| "Couldn't keep a copy of the saves you have now, so nothing was changed. Is the drive full?".into())
}
