//! Game save backups: a copy after each time you play, and every half hour while you do.
//! 3.2, the Time machine: the newest ones are all kept, then one a day, then one a week, and
//! the ones you want to keep for ever. A game's own mods are kept with them.
use crate::{games, util::*};
use serde_json::{json, Value};
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};

/// 3.2: all of the newest few, then the last one of every day, then of every week.
const NEWEST: usize = 6;
const DAYS: i64 = 14;
const WEEKS: i64 = 12;
const MAX_STORE: u64 = 6_000_000_000;       // a game's copies together (its mods apart)
const MAX_MODS: u64 = 4_000_000_000;
/// One at a time: a copy being made and one being brought back never meet.
static BUSY: std::sync::Mutex<()> = std::sync::Mutex::new(());
const MAX_BYTES: u64 = 500_000_000;
const MAX_FILES: usize = 20_000;

pub fn store() -> PathBuf { data_dir().join("alloy/saves") }

/// Not saves: caches, logs, and what Windows itself keeps in a Proton folder.
const SKIP: &[&str] = &["cache", "caches", "crash", "crashes", "crashdumps", "logs", "temp", "shadercache", "d3dscache",
    "microsoft", "webcache", "gpucache", "code cache", "nvidia", "nvidia corporation", "amd", "epicgameslauncher", "cef", "mod", "music", "screenshot"];

/// Games made for Linux keep their saves outside Steam's folders; the ones Alloy knows.
const NATIVE: &[(&str, &[&str])] = &[
    ("270880", &["American Truck Simulator/profiles", "American Truck Simulator/steam_profiles"]),
    ("227300", &["Euro Truck Simulator 2/profiles", "Euro Truck Simulator 2/steam_profiles"]),
];

/// 3.2: games that keep their saves inside their own folder.
const INSIDE: &[(&str, &[&str])] = &[("362620", &["Saves", "Blueprints", "Buildings", "Characters"])];     // Software Inc.
/// 3.2: where a game's mods are, for the games Alloy knows. H: next to the saves of a game
/// made for Linux, P: in a Proton game's Windows folders, G: in the game's own folder. (Not
/// the Steam Workshop's: Steam looks after those itself.)
const MODS: &[(&str, &[(char, &str)])] = &[
    ("270880", &[('H', "American Truck Simulator/mod"), ('P', "Documents/American Truck Simulator/mod")]),
    ("227300", &[('H', "Euro Truck Simulator 2/mod"), ('P', "Documents/Euro Truck Simulator 2/mod")]),
    ("1190970", &[('P', "AppData/LocalLow/Frozen District/House Flipper 2/Mods")]),
    ("362620", &[('G', "Mods"), ('G', "Furniture"), ('G', "Materials"), ('G', "DLLMods")]),
];
/// Every place this game's mods could be, there or not. Only where the folder above it is real.
fn mod_places(id: &str) -> Vec<PathBuf> {
    let mut v: Vec<PathBuf> = vec![];
    let mut add = |root: PathBuf, p: &str| {
        let full = root.join(p);
        let (Ok(r), Some(Ok(up))) = (root.canonicalize(), full.parent().map(|x| x.canonicalize())) else { return };
        let full = up.join(full.file_name().unwrap());
        // a link in its place isn't ours to fill
        if up.starts_with(&r) && !full.symlink_metadata().is_ok_and(|m| !m.is_dir()) && !v.contains(&full) { v.push(full); }
    };
    for (_, l) in MODS.iter().filter(|m| m.0 == id) {
        for (kind, p) in *l {
            match kind {
                'H' => add(data_dir(), p),
                'G' => if let Some(f) = games::folder(id) { add(f, p) },
                _ => for lib in games::libraries() { add(lib.join("steamapps/compatdata").join(id).join("pfx/drive_c/users/steamuser"), p) },
            }
        }
    }
    v
}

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
    if let (Some((_, dirs)), Some(f)) = (INSIDE.iter().find(|g| g.0 == id), games::folder(id)) { for d in *dirs { add(&f, f.join(d)); } }
    for (g, dirs) in NATIVE { if g == &id { for d in *dirs { add(&data_dir(), data_dir().join(d)); } } }
    v
}

struct File { rel: PathBuf, size: u64, time: i64 }

/// The files worth keeping. An error if it's far too much to be saves.
fn files(root: &Path, mods: &[PathBuf]) -> Result<Vec<File>, String> {
    let (mut out, mut todo, mut total) = (vec![], vec![root.to_path_buf()], 0u64);
    while let Some(d) = todo.pop() {
        for e in std::fs::read_dir(&d).map_err(|e| e.to_string())?.flatten() {
            let Ok(m) = e.path().symlink_metadata() else { continue };
            let name = e.file_name().to_string_lossy().to_lowercase();
            if m.is_dir() { if !SKIP.contains(&name.as_str()) && !mods.contains(&e.path()) { todo.push(e.path()); } }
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
        .filter_map(|e| { let a = read_json(&e.path().join("about.json")); let n = e.file_name().into_string().ok()?; is_copy(&n).then(|| json!({"copy": n, "made": a["made"], "files": a["files"], "bytes": a["bytes"], "why": a["why"], "played": a["played"], "forever": a["forever"] == json!(true), "mods": a["modCount"], "name": a["name"]})) }).collect();
    v.sort_by_key(|a| std::cmp::Reverse(a["copy"].as_str().unwrap_or("").to_string()));
    v
}
fn is_copy(s: &str) -> bool { s.len() == 12 && s.bytes().all(|c| c.is_ascii_digit()) }

/// Copy a game's saves. Ok(false): nothing changed since last time, or nothing to copy.
pub fn backup(id: &str, name: &str, why: &str, played: Option<u64>) -> Result<bool, String> {
    let _one = BUSY.lock().unwrap_or_else(|e| e.into_inner());
    copy(id, name, why, played, None)
}
/// 3.2: is the game writing right now? (Its newest file is only seconds old.)
pub fn settled(id: &str) -> bool {
    let mods = mod_places(id);
    let newest = places(id).iter().filter_map(|p| files(p, &mods).ok()).flatten().map(|f| f.time).max().unwrap_or(0);
    now() - newest > 8
}
fn copy(id: &str, name: &str, why: &str, played: Option<u64>, wanted: Option<&str>) -> Result<bool, String> {
    let mut parts = vec![];
    let modded = mod_places(id);
    for p in places(id) {
        match files(&p, &modded) { Ok(f) if !f.is_empty() => parts.push((p, f)), Ok(_) => {}, Err(e) => log(&format!("saves: {} left out: {e}", p.display())) }
    }
    if parts.is_empty() { return Ok(false); }
    // what it all looks like: the same as last time means no new copy
    let mark = parts.iter().map(|(p, f)| format!("{}\n{}", p.display(), f.iter().map(|f| format!("{}|{}|{}\n", f.rel.display(), f.size, f.time)).collect::<String>())).collect::<String>();
    let mods = look_at_mods(&modded);
    let mark = mark + &mods.iter().flatten().map(|m| format!("mod {}\n", m.key)).collect::<String>();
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
        // mods are kept once each, however many copies they're in
        let shelf = game.join("mods");
        let mut kept = mods.is_some();
        for m in mods.iter().flatten() { if kept && !keep_mod(&shelf, &modded[m.at].join(&m.rel), m) { kept = false; } }
        let known: Value = if kept { mods.iter().flatten().map(|m| json!([m.at, m.rel, m.size, m.time, m.key])).collect() } else { Value::Null };
        let count = mods.iter().flatten().map(|m| (m.at, m.rel.split('/').next().unwrap_or("").to_string())).collect::<std::collections::HashSet<_>>().len();
        write_whole(&tmp.join("about.json"), &json!({"made": n, "name": name, "why": why, "played": played, "mods": known, "modFolders": modded.iter().map(|p| p.to_string_lossy().into_owned()).collect::<Vec<_>>(), "modCount": if kept { json!(count) } else { Value::Null }, "folders": parts.iter().map(|p| p.0.to_string_lossy().into_owned()).collect::<Vec<_>>(),
            "files": parts.iter().map(|p| p.1.len()).sum::<usize>(), "bytes": parts.iter().flat_map(|p| p.1.iter()).map(|f| f.size).sum::<u64>()}).to_string()).map_err(|e| e.to_string())?;
        std::fs::rename(&tmp, &done).map_err(|e| e.to_string())
    })();
    if let Err(e) = result { let _ = std::fs::remove_dir_all(&tmp); return Err(e); }
    tidy(id, wanted);
    Ok(true)
}

struct Mod { at: usize, rel: String, size: u64, time: i64, key: String }
/// Every file of the game's mods. None: too much to keep, or it couldn't be read.
fn look_at_mods(places: &[PathBuf]) -> Option<Vec<Mod>> {
    let (mut v, mut total) = (vec![], 0u64);
    for (at, root) in places.iter().enumerate() {
        if !root.is_dir() { continue; }
        let mut todo = vec![root.clone()];
        while let Some(d) = todo.pop() {
            for e in std::fs::read_dir(&d).ok()?.flatten() {
                let m = e.path().symlink_metadata().ok()?;
                if m.is_dir() { todo.push(e.path()); continue; }
                if !m.is_file() { continue; }
                let rel = e.path().strip_prefix(root).unwrap().to_str()?.to_string();
                total += m.len();
                if total > MAX_MODS || v.len() >= MAX_FILES { return None; }
                let key = name_of(&format!("{rel}|{}|{}", m.len(), m.mtime()));
                v.push(Mod { at, rel, size: m.len(), time: m.mtime(), key });
            }
        }
    }
    v.sort_by(|a, b| (a.at, &a.rel).cmp(&(b.at, &b.rel)));
    Some(v)
}
/// A short name for a mod file as it is now (FNV-1a, twice).
fn name_of(s: &str) -> String {
    let f = |seed: u64| s.bytes().fold(seed, |h, b| (h ^ b as u64).wrapping_mul(0x100000001b3));
    format!("{:016x}{:016x}", f(0xcbf29ce484222325), f(0x9ae16a3b2f90404f))
}
fn put_file(from: &Path, to: &Path, time: i64) -> bool {
    let mut t = to.as_os_str().to_owned(); t.push(".alloy-part");
    let t = PathBuf::from(t);
    let ok = std::fs::copy(from, &t).is_ok()
        && std::fs::File::options().write(true).open(&t).is_ok_and(|f| f.set_modified(std::time::UNIX_EPOCH + std::time::Duration::from_secs(time.max(0) as u64)).is_ok())
        && std::fs::rename(&t, to).is_ok();
    if !ok { let _ = std::fs::remove_file(&t); }
    ok
}
fn keep_mod(shelf: &Path, from: &Path, m: &Mod) -> bool {
    let to = shelf.join(&m.key);
    if to.metadata().is_ok_and(|x| x.len() == m.size) { return true; }
    std::fs::create_dir_all(shelf).is_ok() && put_file(from, &to, m.time) && to.metadata().is_ok_and(|x| x.len() == m.size)
}
/// The mods as they were with this copy. What's there now was kept first, so nothing is lost.
/// How many files couldn't be put back.
fn mods_back(id: &str, about: &Value) -> usize {
    let Some(list) = about["mods"].as_array() else { return 0 };
    let now = mod_places(id);
    let then: Vec<PathBuf> = about["modFolders"].as_array().into_iter().flatten().filter_map(|p| p.as_str().map(PathBuf::from)).collect();
    let shelf = store().join(id).join("mods");
    let mut bad = 0;
    let mut want = std::collections::HashMap::new();
    for m in list {
        let (Some(at), Some(rel), Some(size), Some(time), Some(key)) = (m[0].as_u64(), m[1].as_str(), m[2].as_u64(), m[3].as_i64(), m[4].as_str()) else { bad += 1; continue };
        let place = then.get(at as usize).filter(|p| now.contains(p));
        let inside = !rel.is_empty() && Path::new(rel).components().all(|c| matches!(c, std::path::Component::Normal(_)));
        if let (Some(p), true, true) = (place, inside, key.len() == 32 && key.bytes().all(|b| b.is_ascii_hexdigit())) { want.insert(p.join(rel), (size, time, key.to_string())); } else { bad += 1; }
    }
    for (at, p) in now.iter().enumerate() {
        for m in look_at_mods(std::slice::from_ref(p)).unwrap_or_default() {
            let f = now[at].join(&m.rel);
            // only what's safely on the shelf is taken away
            if !want.contains_key(&f) && shelf.join(&m.key).is_file() { let _ = std::fs::remove_file(&f); let mut d = f.parent(); while let Some(x) = d { if x == p || std::fs::remove_dir(x).is_err() { break; } d = x.parent(); } }
        }
    }
    for (f, (size, time, key)) in want {
        if f.symlink_metadata().is_ok_and(|m| m.is_file() && m.len() == size && m.mtime() == time) { continue; }
        // never through a link that points somewhere else
        let up = f.parent().unwrap();
        let ok = std::fs::create_dir_all(up).is_ok() && up.canonicalize().is_ok_and(|u| now.iter().any(|p| u.starts_with(p))) && put_file(&shelf.join(key), &f, time);
        if !ok { bad += 1; }
    }
    bad
}

/// Which copies stay: (when it was made, for ever?) newest first, and the time difference here.
fn staying(all: &[(i64, bool)], now: i64, zone: i64) -> Vec<bool> {
    let day = |t: i64| (t + zone).div_euclid(86400);
    let (mut days, mut weeks) = (std::collections::HashSet::new(), std::collections::HashSet::new());
    all.iter().enumerate().map(|(i, (t, forever))| {
        // (1970 began on a Thursday; weeks start on Monday)
        let (d, w) = (day(*t), (day(*t) + 3).div_euclid(7));
        let first_of_day = days.insert(d);
        let first_of_week = weeks.insert(w);
        *forever || i < NEWEST || (first_of_day && day(now) - d < DAYS) || (first_of_week && (day(now) + 3).div_euclid(7) - w < WEEKS)
    }).collect()
}
fn tidy(id: &str, wanted: Option<&str>) {
    let game = store().join(id);
    let all = list(id);
    let made: Vec<(i64, bool)> = all.iter().map(|c| (c["made"].as_i64().unwrap_or(0), c["forever"] == json!(true))).collect();
    // SAFETY: localtime_r only fills in the struct we give it
    let zone = unsafe { let t = now() as libc::time_t; let mut tm: libc::tm = std::mem::zeroed(); libc::localtime_r(&t, &mut tm); tm.tm_gmtoff as i64 };
    let stay = staying(&made, now(), zone);
    let mut room = MAX_STORE;
    for (i, c) in all.iter().enumerate() {
        let at = game.join(c["copy"].as_str().unwrap_or("-"));
        let size: u64 = std::fs::read_dir(&at).into_iter().flatten().flatten().filter_map(|e| e.metadata().ok()).map(|m| m.len()).sum();
        let keep = c["copy"].as_str() == wanted || made[i].1 || (stay[i] && (i < 3 || room >= size));
        if keep { room = room.saturating_sub(size); } else { let _ = std::fs::remove_dir_all(&at); }
    }
    // mods that no copy has any more
    let mut used = std::collections::HashSet::new();
    for c in list(id) { for m in read_json(&game.join(c["copy"].as_str().unwrap_or("-")).join("about.json"))["mods"].as_array().into_iter().flatten() { if let Some(k) = m[4].as_str() { used.insert(k.to_string()); } } }
    for e in std::fs::read_dir(game.join("mods")).into_iter().flatten().flatten() { if e.file_name().to_str().is_none_or(|n| !used.contains(n)) { let _ = std::fs::remove_file(e.path()); } }
}
/// Keep this copy for ever, or not any more.
pub fn forever(id: &str, copy: &str, yes: bool) -> bool {
    if !is_id(id) || !is_copy(copy) { return false; }
    let _one = BUSY.lock().unwrap_or_else(|e| e.into_inner());
    let f = store().join(id).join(copy).join("about.json");
    let mut a = read_json(&f);
    if !a.is_object() { return false; }
    a["forever"] = json!(yes);
    write_whole(&f, &a.to_string()).is_ok()
}
/// Games that have copies.
pub fn kept() -> Vec<String> { std::fs::read_dir(store()).into_iter().flatten().flatten().filter_map(|e| e.file_name().into_string().ok()).filter(|n| is_id(n) && !list(n).is_empty()).collect() }

/// Bring a copy back. What's there now is copied first, and stays if anything goes wrong.
/// 3.2: with its mods, unless only the save is wanted. Ok(n): n mod files couldn't be put back.
pub fn restore(id: &str, copy: &str, mods: bool) -> Result<usize, String> {
    let _one = BUSY.lock().unwrap_or_else(|e| e.into_inner());
    if !is_id(id) || !is_copy(copy) { return Err("There's no such copy.".into()); }
    let from = store().join(id).join(copy);
    let about = read_json(&from.join("about.json"));
    let folders: Vec<PathBuf> = about["folders"].as_array().ok_or("That copy is damaged. Nothing was changed.")?.iter().filter_map(|f| f.as_str().map(PathBuf::from)).collect();
    // only into this game's own folders as they are now
    let ok = places(id);
    let modded = mod_places(id);
    let allowed = |f: &PathBuf| ok.contains(f) || (!f.exists() && f.parent().and_then(|p| p.canonicalize().ok()).is_some_and(|p| games::libraries().iter().chain(games::steam_roots().iter()).chain([data_dir()].iter()).any(|r| p.starts_with(r))));
    if folders.is_empty() || !folders.iter().all(allowed) { return Err("The game's folder has moved since that copy. Nothing was changed.".into()); }
    // unpack everything first; only swap when it all worked
    let mut ready: Vec<(PathBuf, PathBuf)> = vec![];
    let clear = |r: &Vec<(PathBuf, PathBuf)>| for (n, _) in r { let _ = std::fs::remove_dir_all(n); };
    for (i, f) in folders.iter().enumerate() {
        let mut n = f.as_os_str().to_owned(); n.push(".alloy-new");
        let n = PathBuf::from(n);
        let _ = std::fs::remove_dir_all(&n);
        // start from what's there, so files a copy leaves out (caches, mods) stay
        let made = if f.is_dir() { run(&["cp", "-a", "--reflink=auto", "--", &f.to_string_lossy(), &n.to_string_lossy()], 600).0 == 0 } else { std::fs::create_dir_all(&n).is_ok() };
        ready.push((n.clone(), f.clone()));
        // saves made after this copy would mix with it: take the kept kinds out first
        if made { for x in files(&n, &modded.iter().filter_map(|m| m.strip_prefix(f).ok().map(|r| n.join(r))).collect::<Vec<_>>()).unwrap_or_default() { let _ = std::fs::remove_file(n.join(x.rel)); } }
        if !made || run(&["tar", "-xzf", &from.join(format!("{i}.tar.gz")).to_string_lossy(), "-C", &n.to_string_lossy()], 600).0 != 0 {
            clear(&ready);
            return Err("That copy couldn't be opened. Nothing was changed.".into());
        }
    }
    if let Err(e) = keep_now(id, copy, about["name"].as_str().unwrap_or("")) { clear(&ready); return Err(e); }
    let mut done: Vec<(PathBuf, PathBuf)> = vec![];
    for (n, f) in &ready {
        let mut o = f.as_os_str().to_owned(); o.push(".alloy-old");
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
    Ok(if mods { mods_back(id, &about) } else { 0 })
}
/// Copy what's there before going back. The copy that's wanted is never tidied away for it.
fn keep_now(id: &str, wanted: &str, name: &str) -> Result<(), String> {
    copy(id, name, "Before going back", None, Some(wanted)).map(|_| ()).map_err(|_| "Couldn't keep a copy of the saves you have now, so nothing was changed. Is the drive full?".into())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn which_copies_stay() {
        let (h, d) = (3600, 86400);
        let now = 1_798_700_000;                    // a Thursday in the last week of 2026
        let zone = -4 * h;
        // one an hour for two days, then two a day for forty days, then one a week for a year
        let mut all: Vec<(i64, bool)> = (0..48).map(|i| (now - i * h, false)).collect();
        all.extend((0..80).map(|i| (now - 2 * d - i * d / 2 - h, false)));
        all.extend((0..52).map(|i| (now - 43 * d - i * 7 * d, i == 50)));
        let stay = staying(&all, now, zone);
        assert!(stay[..NEWEST].iter().all(|x| *x));
        let left: Vec<i64> = all.iter().zip(&stay).filter(|x| *x.1).map(|x| (now - x.0 .0) / d).collect();
        assert!(left.len() < 32, "{left:?}");
        for want in 0..13 { assert!(left.contains(&want) || left.contains(&(want + 1)), "day {want}: {left:?}"); }
        for w in 2..11 { assert!(left.iter().any(|x| (w * 7 - 6..=w * 7 + 7).contains(x)), "week {w}: {left:?}"); }
        assert!(left.contains(&(43 + 350)), "the one kept for ever");
        assert!(staying(&[], now, 0).is_empty());
    }
}
