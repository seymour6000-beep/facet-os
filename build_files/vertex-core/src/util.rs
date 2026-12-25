//! Small helpers: paths, running programs with a time limit, files written whole.
use serde_json::Value;
use std::io::Read;
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

pub fn env_or(name: &str, default: &str) -> String {
    std::env::var(name).ok().filter(|v| !v.is_empty()).unwrap_or_else(|| default.to_string())
}
pub fn home() -> PathBuf { PathBuf::from(env_or("HOME", "/")) }
pub fn config_home() -> PathBuf { std::env::var("XDG_CONFIG_HOME").ok().filter(|v| v.starts_with('/')).map(PathBuf::from).unwrap_or_else(|| home().join(".config")) }
pub fn state_home() -> PathBuf { std::env::var("XDG_STATE_HOME").ok().filter(|v| v.starts_with('/')).map(PathBuf::from).unwrap_or_else(|| home().join(".local/state")) }
/// The shell's own settings files.
pub fn facet_state() -> PathBuf { state_home().join("facet") }
/// What Core keeps for itself.
pub fn core_state() -> PathBuf { state_home().join("vertex-core") }
pub fn data_dir() -> PathBuf { std::env::var("XDG_DATA_HOME").ok().filter(|v| v.starts_with('/')).map(PathBuf::from).unwrap_or_else(|| home().join(".local/share")) }
pub fn runtime_dir() -> PathBuf {
    PathBuf::from(env_or("XDG_RUNTIME_DIR", &format!("/run/user/{}", unsafe { libc::getuid() })))
}
pub fn socket_path() -> PathBuf { runtime_dir().join("vertex").join("core.sock") }
/// A helper in /usr/libexec/facet (another folder in the tests).
pub fn lib(name: &str) -> String { format!("{}/{}", env_or("FACET_LIB", "/usr/libexec/facet"), name) }
pub fn proc_root() -> String { env_or("VERTEX_CORE_PROC", "/proc") }

pub fn now() -> i64 { SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_secs() as i64).unwrap_or(0) }

pub fn vertex_version() -> String {
    std::fs::read_to_string(env_or("VERTEX_VERSION_FILE", "/usr/share/facet/version")).unwrap_or_default().trim().to_string()
}

pub fn log(s: &str) { eprintln!("vertex-core: {s}"); }

/// Run a program with no input. Gives its exit code (127 if it can't start, 124 if it
/// took too long and was stopped with everything it started) and what it printed.
pub fn run(cmd: &[&str], limit: u64) -> (i32, String) {
    let mut c = Command::new(cmd[0]);
    c.args(&cmd[1..]).stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).process_group(0);
    crate::engine::unblock_child(&mut c);
    let mut child = match c.spawn() { Ok(c) => c, Err(_) => return (127, String::new()) };
    let pid = child.id() as i32;
    let mut pipe = child.stdout.take().unwrap();
    // read on the side, so a program that prints a lot never gets stuck
    let (tx, rx) = std::sync::mpsc::channel();
    std::thread::spawn(move || {
        let mut b = Vec::new();
        let _ = pipe.by_ref().take(4_000_000).read_to_end(&mut b);
        let _ = std::io::copy(&mut pipe, &mut std::io::sink());
        let _ = tx.send(String::from_utf8_lossy(&b).into_owned());
    });
    let end = Instant::now() + Duration::from_secs(limit);
    let mut pause = 2;
    let code = loop {
        match child.try_wait() {
            Ok(Some(s)) => break s.code().unwrap_or(1),
            Ok(None) if Instant::now() >= end => {
                unsafe { libc::kill(-pid, libc::SIGKILL) };
                let _ = child.wait();
                break 124;
            }
            Ok(None) => { std::thread::sleep(Duration::from_millis(pause)); pause = (pause * 2).min(100); }
            Err(_) => break 1,
        }
    };
    // something it left running may still hold the pipe: don't wait for that
    (code, rx.recv_timeout(Duration::from_millis(700)).unwrap_or_default().trim().to_string())
}
pub fn ask(cmd: &[&str], limit: u64) -> Value {
    let (c, o) = run(cmd, limit);
    if c == 0 { serde_json::from_str(&o).unwrap_or(Value::Null) } else { Value::Null }
}
pub fn notify(title: &str, body: &str) { run(&["notify-send", "-a", "Vertex", "-i", "facet", "--", title, body], 10); }

/// Written next to it first, then swapped in: never half a file.
pub fn write_whole(path: &Path, text: &str) -> std::io::Result<()> {
    if let Some(d) = path.parent() { std::fs::create_dir_all(d)?; }
    let mut tmp = path.as_os_str().to_owned();
    tmp.push(".tmp");
    let tmp = PathBuf::from(tmp);
    std::fs::write(&tmp, text)?;
    std::fs::File::open(&tmp)?.sync_all()?;
    std::fs::rename(&tmp, path)
}
pub fn read_json(path: &Path) -> Value {
    match std::fs::metadata(path) { Ok(m) if m.len() < 8_000_000 => {}, _ => return Value::Null }
    std::fs::read_to_string(path).ok().and_then(|t| serde_json::from_str(&t).ok()).unwrap_or(Value::Null)
}
/// A short lower-case word such as a theme's name; never an option or a path.
pub fn is_word(s: &str) -> bool {
    !s.is_empty() && s.len() <= 40 && !s.starts_with('-') && s.bytes().all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == b'-')
}
pub fn is_id(s: &str) -> bool { !s.is_empty() && s.len() <= 10 && s.bytes().all(|c| c.is_ascii_digit()) }
