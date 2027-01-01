//! The engine: one loop that owns everything. Threads only wait for things (a program
//! ending, a drive, a file, a message) and tell the loop.
use crate::{actions, checks, games, rules, saves, util::*};
use serde_json::{json, Value};
use std::collections::{BTreeMap, HashMap, VecDeque};
use std::io::{BufRead, BufReader, Read, Write};
use std::os::unix::net::{UnixListener, UnixStream};
use std::os::unix::process::CommandExt;
use std::process::{Command, Stdio};
use std::sync::mpsc::{channel, Receiver, RecvTimeoutError, Sender};
use std::time::{Duration, Instant};

type Work = Box<dyn FnOnce() -> Msg + Send>;

pub enum Msg {
    Hello(u64, UnixStream),
    Line(u64, String),
    Bye(u64),
    Reply(u64, Value),
    Exit { name: &'static str, run: u64, code: i32 },
    Job { name: &'static str, code: i32, out: String },
    Drives,
    Changed(String),
    Applied { failed: Vec<String>, back: bool },
    Saved { name: String, result: Result<bool, String> },
    Checked(Value),
    Log(String),
    Stop,
}

/// A helper that stays running; Guard starts it again if it stops.
struct Child { part: &'static str, name: &'static str, cmd: Vec<String>, quiet: bool, pid: i32, run: u64, state: Up, fails: VecDeque<Instant>, again: Option<Instant>, told: bool }
#[derive(PartialEq, Clone, Copy, Debug)]
enum Up { Running, Waiting, Restarting, Finished, Trouble }

/// Something done every so often. `quiet`: waits while you play.
struct Job { part: &'static str, name: &'static str, cmd: Vec<String>, every: u64, quiet: bool, next: Instant, busy: bool, bad: u32 }

const PARTS: &[(&str, &str, &str)] = &[
    ("windows", "Windows", "Taskbar windows, snapping, lock screen and clipboard"),
    ("look", "Look", "Night light, screen off and sleep, and going back"),
    ("sound", "Sound", "The equalizer"),
    ("corsair", "Mouse and keyboard", "Corsair lights, DPI, buttons and macros"),
    ("tablet", "Touch and tablet", "Tablet mode, turning the screen, the on-screen keyboard"),
    ("drives", "Drives", "USB sticks and other drives"),
    ("mail", "Mail", "New email"),
    ("weather", "Weather", "Forecast and storm warnings"),
    ("updates", "Updates", "New versions of Aphelion, and the check after one"),
    ("games", "Games", "Rules, settings per game and save backups"),
    ("guard", "Guard", "Watches the other parts, and looks for problems"),
];

pub struct Engine {
    tx: Sender<Msg>, rx: Receiver<Msg>, work: Sender<Work>,
    clients: HashMap<u64, (UnixStream, bool)>,
    children: Vec<Child>, jobs: Vec<Job>,
    cfg: Value, log: VecDeque<Value>, names: BTreeMap<String, String>,
    game: Option<String>, other: bool, missing: u32, drives: Vec<String>, weather: Value, alerts: Value,
    check: Value, before: Value, version: String, scene: Option<String>, check_at: Option<Instant>, second_look: bool,
    since: Option<Instant>, copy_at: Option<Instant>, snap_at: Option<Instant>, minute: i64, dirty: bool, update_asked: Option<Instant>, serial: u64, stopping: bool,
}

fn s(v: &[&str]) -> Vec<String> { v.iter().map(|x| x.to_string()).collect() }

fn local_minute() -> i64 {
    unsafe {
        let t = libc::time(std::ptr::null_mut());
        let mut tm: libc::tm = std::mem::zeroed();
        libc::localtime_r(&t, &mut tm);
        (tm.tm_hour * 60 + tm.tm_min) as i64
    }
}

/// Sticks and discs you can see in Files.
pub fn mounted() -> Vec<String> {
    let t = std::fs::read_to_string(env_or("ALLOY_CORE_MOUNTS", "/proc/self/mountinfo")).unwrap_or_default();
    let mut v: Vec<String> = t.lines().filter_map(|l| l.split(' ').nth(4)).filter(|p| p.starts_with("/run/media/") || p.starts_with("/media/")).map(|p| p.replace("\\040", " ")).collect();
    v.sort(); v.dedup();
    v
}

fn sd_notify(text: &str) {
    use std::os::linux::net::SocketAddrExt;
    use std::os::unix::net::{SocketAddr, UnixDatagram};
    let Ok(p) = std::env::var("NOTIFY_SOCKET") else { return };
    let addr = match p.strip_prefix('@') { Some(n) => SocketAddr::from_abstract_name(n), None => SocketAddr::from_pathname(&p) };
    if let (Ok(a), Ok(k)) = (addr, UnixDatagram::unbound()) { let _ = k.send_to_addr(text.as_bytes(), &a); }
}

impl Engine {
    pub fn new() -> Engine {
        let (tx, rx) = channel();
        let (work, todo) = channel::<Work>();
        // one at a time and in order: settings for a game go on before they come off
        let t = tx.clone();
        std::thread::spawn(move || for w in todo { let _ = t.send(w()); });
        let start = Instant::now();
        let child = |part, name, cmd: Vec<String>, quiet| Child { part, name, cmd, quiet, pid: 0, run: 0, state: Up::Restarting, fails: VecDeque::new(), again: Some(start), told: false };
        let job = |part, name, cmd: Vec<String>, first: u64, every: u64, quiet| Job { part, name, cmd, every, quiet, next: start + Duration::from_secs(first), busy: false, bad: 0 };
        let quick = env_or("ALLOY_CORE_QUICK", "") == "1";         // the tests don't wait minutes
        let f = |n: u64| if quick { 1 } else { n };
        let clip = lib("clipboard.py");
        let checks = read_json(&core_state().join("check.json"));
        Engine {
            tx, rx, work, clients: HashMap::new(),
            children: vec![
                child("windows", "taskbar windows", vec![lib("niri-windows.py")], false),
                child("windows", "window snapping", s(&["vertex-snap", "watch"]), false),
                child("windows", "lock screen", vec![lib("niri-lock-watch.py")], false),
                child("windows", "clipboard text", s(&["wl-paste", "--type", "text", "--watch", &clip, "store", "text"]), false),
                child("windows", "clipboard pictures", s(&["wl-paste", "--type", "image/png", "--watch", &clip, "store", "image"]), false),
                child("look", "night light", vec![lib("nightlight")], false),
                child("look", "screen off and sleep", vec![lib("idle")], false),
                child("sound", "the equalizer", s(&[&lib("eq.py"), "run"]), false),
                child("tablet", "touch and tablet mode", s(&[&lib("tablet.py"), "run"]), false),
                child("corsair", "the Corsair settings", s(&[&lib("gear.py"), "run"]), false),
                child("mail", "new email", s(&[&lib("mail.py"), "watch"]), true),
            ],
            jobs: vec![
                job("weather", "forecast", s(&["facet-weather", "now", "--force"]), f(4), 15 * 60, true),
                job("weather", "warnings", s(&["facet-weather", "alerts", "--notify"]), f(8), 10 * 60, false),
                job("updates", "updates", vec![lib("auto-restart")], f(180), 120, true),
                job("guard", "problems", s(&["facet-report", "detect"]), f(300), 15 * 60, true),
                job("guard", "your reports", s(&[&lib("reports.py"), "check"]), f(330), 15 * 60, true),
                job("look", "a point to go back to", s(&[&lib("backup.py"), "snapshot"]), f(40), 24 * 3600, true),
            ],
            cfg: rules::load(), log: read_json(&core_state().join("log.json")).as_array().cloned().unwrap_or_default().into(),
            names: BTreeMap::new(), game: None, other: false, missing: 0, drives: mounted(), weather: Value::Null, alerts: Value::Null,
            before: checks["items"].clone(), check: checks, version: alloy_version(), scene: actions::scene_on(), check_at: Some(start + Duration::from_secs(f(60))), second_look: false,
            since: None, copy_at: None, snap_at: None, minute: local_minute(), dirty: true, update_asked: None, serial: 0, stopping: false,
        }
    }

    pub fn run(mut self) -> i32 {
        if let Err(e) = self.listen() { log(&format!("can't open {}: {e}", socket_path().display())); return 1; }
        self.watch_drives();
        self.watch_files();
        self.watch_signals();
        // a game's settings left over from a crash or a power cut
        self.names = games::installed();
        let seen = games::scan();
        if seen.game.is_none() { self.work(|| Msg::Applied { failed: vec![], back: actions::put_back() }); }
        self.game = seen.game;
        let note = runtime_dir().join("vertex/signed-in");
        if !note.exists() { let _ = std::fs::write(&note, ""); self.rule("signin", ""); }
        sd_notify("READY=1");
        let (mut tick, mut mono, mut wall) = (Instant::now(), Instant::now(), now());
        while !self.stopping {
            match self.rx.recv_timeout(Duration::from_millis(500)) {
                Ok(m) => self.handle(m),
                Err(RecvTimeoutError::Timeout) => {}
                Err(_) => break,
            }
            if tick.elapsed() >= Duration::from_millis(500) {
                // asleep: the clock on the wall went on, this one didn't
                if now() - wall - mono.elapsed().as_secs() as i64 > 120 { self.woke(); }
                (tick, mono, wall) = (Instant::now(), Instant::now(), now());
                self.tick();
                sd_notify("WATCHDOG=1");
            }
            if self.dirty { self.dirty = false; let v = self.state(); self.tell(&v); }
        }
        sd_notify("STOPPING=1");
        for c in &self.children { if c.pid > 0 { unsafe { libc::kill(-c.pid, libc::SIGTERM); } } }
        actions::put_back();
        let _ = std::fs::remove_file(socket_path());
        0
    }

    // ------------------------------------------------------------ what it waits for
    fn listen(&mut self) -> std::io::Result<()> {
        use std::os::unix::fs::{DirBuilderExt, PermissionsExt};
        let p = socket_path();
        std::fs::DirBuilder::new().recursive(true).mode(0o700).create(p.parent().unwrap())?;
        if UnixStream::connect(&p).is_ok() { return Err(std::io::Error::other("Core is running already")); }
        let _ = std::fs::remove_file(&p);
        let l = UnixListener::bind(&p)?;
        std::fs::set_permissions(&p, std::fs::Permissions::from_mode(0o600))?;
        let tx = self.tx.clone();
        std::thread::spawn(move || {
            let mut id = 0;
            for c in l.incoming().flatten() {
                id += 1;
                let (tx, id) = (tx.clone(), id);
                let Ok(w) = c.try_clone() else { continue };
                let _ = w.set_write_timeout(Some(Duration::from_millis(500)));
                let _ = tx.send(Msg::Hello(id, w));
                std::thread::spawn(move || {
                    let mut r = BufReader::new(c);
                    loop {
                        let mut b = vec![];
                        match (&mut r).take(65_536).read_until(b'\n', &mut b) {
                            Ok(n) if n > 0 && b.ends_with(b"\n") => { if tx.send(Msg::Line(id, String::from_utf8_lossy(&b).into_owned())).is_err() { return; } }
                            _ => break,        // closed, or a line far too long
                        }
                    }
                    let _ = tx.send(Msg::Bye(id));
                });
            }
        });
        Ok(())
    }
    fn watch_drives(&self) {
        let tx = self.tx.clone();
        std::thread::spawn(move || {
            use std::os::fd::AsRawFd;
            let Ok(f) = std::fs::File::open("/proc/self/mountinfo") else { return };
            loop {
                let mut p = libc::pollfd { fd: f.as_raw_fd(), events: libc::POLLPRI, revents: 0 };
                let n = unsafe { libc::poll(&mut p, 1, -1) };
                if n < 0 { std::thread::sleep(Duration::from_secs(1)); continue; }
                std::thread::sleep(Duration::from_millis(150));       // Files' own list is ready a moment later
                if tx.send(Msg::Drives).is_err() { return; }
            }
        });
    }
    fn watch_files(&self) {
        let tx = self.tx.clone();
        let dirs = [facet_state(), config_home(), config_home().join("facet"), config_home().join("autostart")];
        let _ = std::fs::create_dir_all(&dirs[0]);
        let _ = std::fs::create_dir_all(&dirs[2]);
        std::thread::spawn(move || unsafe {
            let fd = libc::inotify_init1(libc::IN_CLOEXEC);
            if fd < 0 { return; }
            let mut from = HashMap::new();
            for (i, d) in dirs.iter().enumerate() {
                use std::os::unix::ffi::OsStrExt;
                let Ok(c) = std::ffi::CString::new(d.as_os_str().as_bytes()) else { continue };
                let w = libc::inotify_add_watch(fd, c.as_ptr(), libc::IN_CLOSE_WRITE | libc::IN_MOVED_TO | libc::IN_DELETE);
                if w >= 0 { from.insert(w, ["state/", "config/", "facet/", "autostart/"][i]); }
            }
            let mut b = [0u8; 16384];
            loop {
                let n = libc::read(fd, b.as_mut_ptr() as *mut _, b.len());
                if n <= 0 { std::thread::sleep(Duration::from_secs(1)); continue; }
                let (mut at, n, head) = (0usize, n as usize, std::mem::size_of::<libc::inotify_event>());
                while at + head <= n {
                    let e = std::ptr::read_unaligned(b.as_ptr().add(at) as *const libc::inotify_event);
                    let raw = &b[at + head..at + head + e.len as usize];
                    let name = String::from_utf8_lossy(raw.split(|c| *c == 0).next().unwrap_or(&[])).into_owned();
                    if let Some(d) = from.get(&e.wd) { if tx.send(Msg::Changed(format!("{d}{name}"))).is_err() { return; } }
                    at += head + e.len as usize;
                }
            }
        });
    }
    fn watch_signals(&self) {
        // blocked in main() before any thread started, so only this one gets them
        let tx = self.tx.clone();
        std::thread::spawn(move || unsafe {
            let mut set: libc::sigset_t = std::mem::zeroed();
            libc::sigemptyset(&mut set);
            for s in [libc::SIGTERM, libc::SIGINT, libc::SIGHUP] { libc::sigaddset(&mut set, s); }
            let mut got = 0;
            libc::sigwait(&set, &mut got);
            let _ = tx.send(Msg::Stop);
        });
    }

    // ------------------------------------------------------------ telling the shell
    fn send(&mut self, id: u64, v: &Value) {
        if let Some((c, _)) = self.clients.get_mut(&id) {
            // an app that doesn't listen is let go, so it can't hold Core up
            if c.write_all(format!("{v}\n").as_bytes()).is_err() { let _ = c.shutdown(std::net::Shutdown::Both); self.clients.remove(&id); }
        }
    }
    fn tell(&mut self, v: &Value) {
        let ids: Vec<u64> = self.clients.iter().filter(|c| c.1 .1).map(|c| *c.0).collect();
        for id in ids { self.send(id, v); }
    }
    fn say(&mut self, text: String) {
        log(&text);
        self.log.push_front(json!({"t": now(), "text": text}));
        self.log.truncate(60);
        let _ = write_whole(&core_state().join("log.json"), &json!(self.log).to_string());
        self.dirty = true;
    }
    fn quiet(&self) -> bool { self.cfg["quiet"] == json!(true) && (self.game.is_some() || self.other) }
    fn name(&self, id: &str) -> String { self.names.get(id).cloned().unwrap_or_else(|| "a game".into()) }

    fn state(&self) -> Value {
        let q = self.quiet();
        let parts: Vec<Value> = PARTS.iter().map(|(id, name, detail)| {
            let kids: Vec<&Child> = self.children.iter().filter(|c| c.part == *id).collect();
            let bad: Vec<&str> = kids.iter().filter(|c| c.state == Up::Trouble).map(|c| c.name).chain(self.jobs.iter().filter(|j| j.part == *id && j.bad >= 3).map(|j| j.name)).collect();
            let waits = q && (kids.iter().any(|c| c.quiet) || self.jobs.iter().any(|j| j.part == *id && j.quiet && j.part != "look"));
            let st = if !bad.is_empty() { "trouble" } else if kids.iter().any(|c| c.state == Up::Restarting) { "restarting" } else if waits { "waiting" } else { "ok" };
            let detail = match st {
                "trouble" => format!("Not working: {}. Aphelion keeps trying.", bad.join(", ")),
                "restarting" => "Starting again…".into(),
                "waiting" if *id == "weather" => "Storm warnings only, while you play".into(),
                "waiting" if *id == "guard" => "Watching. Looking for problems waits for your game".into(),
                "waiting" => "Waiting for your game to finish".into(),
                _ => detail.to_string(),
            };
            json!({"id": id, "name": name, "detail": detail, "state": st, "restarts": !kids.is_empty() || self.jobs.iter().any(|j| j.part == *id && j.name != "updates")})
        }).collect();
        json!({"event": "state", "version": self.version, "quiet": self.cfg["quiet"], "saves": self.cfg["saves"], "gaming": self.game.is_some() || self.other,
            "game": self.game.as_ref().map(|g| json!({"id": g, "name": self.name(g)})), "parts": parts, "log": self.log.iter().take(12).collect::<Vec<_>>(),
            "rules": self.cfg["rules"], "scenes": self.cfg["scenes"], "scene": self.scene, "games": self.cfg["games"], "check": self.check})
    }

    // ------------------------------------------------------------ parts
    fn start(&mut self, i: usize) {
        self.serial += 1;
        let (run, tx) = (self.serial, self.tx.clone());
        let c = &mut self.children[i];
        c.again = None;
        let mut cmd = Command::new(&c.cmd[0]);
        cmd.args(&c.cmd[1..]).stdin(Stdio::null()).stdout(Stdio::null()).process_group(0);
        unsafe { cmd.pre_exec(|| { unblock(); Ok(()) }); }
        c.run = run;
        let name = c.name;
        match cmd.spawn() {
            Ok(mut p) => {
                c.pid = p.id() as i32;
                c.state = Up::Running;
                std::thread::spawn(move || { let code = p.wait().ok().and_then(|s| s.code()).unwrap_or(-1); let _ = tx.send(Msg::Exit { name, run, code }); });
            }
            // not on this PC: nothing to watch
            Err(e) => { c.pid = 0; c.state = if e.kind() == std::io::ErrorKind::NotFound { Up::Finished } else { Up::Restarting }; if c.state == Up::Restarting { c.again = Some(Instant::now() + Duration::from_secs(30)); } }
        }
        self.dirty = true;
    }
    fn stop_child(&mut self, i: usize, to: Up) {
        let c = &mut self.children[i];
        if c.pid > 0 { unsafe { libc::kill(-c.pid, libc::SIGTERM); } }
        c.pid = 0; c.run = 0; c.again = None; c.state = to;
        self.dirty = true;
    }
    fn exited(&mut self, name: &str, run: u64, code: i32) {
        let Some(i) = self.children.iter().position(|c| c.name == name && c.run == run) else { return };   // one we stopped ourselves
        let c = &mut self.children[i];
        // what it had started goes too, or a second copy would run beside it
        if c.pid > 0 { unsafe { libc::kill(-c.pid, libc::SIGTERM); } }
        c.pid = 0;
        self.dirty = true;
        if code == 0 { c.state = Up::Finished; return; }          // says it has nothing to do here
        let t = Instant::now();
        c.fails.retain(|f| t.duration_since(*f) < Duration::from_secs(180));
        c.fails.push_back(t);
        let n = c.fails.len();
        c.state = if n >= 5 { Up::Trouble } else { Up::Restarting };
        c.again = Some(t + Duration::from_secs(if n >= 5 { 300 } else { [1, 2, 5, 10][n - 1] }));
        let tell = if n >= 5 { !std::mem::replace(&mut c.told, true) } else { n == 1 };
        if tell { self.say(if n >= 5 { format!("Guard: {name} keeps stopping. Trying again every 5 minutes") } else { format!("Guard started {name} again after it stopped") }); }
    }
    fn woke(&mut self) {
        let t = Instant::now() + Duration::from_secs(5);       // the network needs a moment
        for j in self.jobs.iter_mut().filter(|j| j.part == "weather") { j.next = t; }
        for i in 0..self.children.len() { if self.children[i].part == "mail" && self.children[i].state == Up::Running { self.stop_child(i, Up::Restarting); self.children[i].again = Some(t); } }
        self.minute = local_minute();
    }
    fn tick(&mut self) {
        self.while_playing();
        let t = Instant::now();
        self.look_for_games();
        let q = self.quiet();
        for i in 0..self.children.len() {
            let c = &self.children[i];
            if c.quiet && q && c.state != Up::Waiting && c.state != Up::Finished { self.stop_child(i, Up::Waiting); }
            else if c.quiet && !q && c.state == Up::Waiting { self.start(i); }
            else if c.again.is_some_and(|a| a <= t) { self.start(i); }
            else if c.state == Up::Running && c.told && c.fails.back().is_none_or(|f| t.duration_since(*f) > Duration::from_secs(180)) {
                self.children[i].told = false;
                self.children[i].fails.clear();
                let n = self.children[i].name;
                self.say(format!("Guard: {n} works again"));
            }
        }
        for i in 0..self.jobs.len() {
            let j = &mut self.jobs[i];
            if j.busy || j.next > t || (j.quiet && q) { continue; }
            j.busy = true;
            j.next = t + Duration::from_secs(j.every);
            let (name, cmd, tx) = (j.name, j.cmd.clone(), self.tx.clone());
            std::thread::spawn(move || {
                let a: Vec<&str> = cmd.iter().map(|x| x.as_str()).collect();
                let (code, out) = run(&a, if name == "updates" { 3600 } else { 300 });
                let _ = tx.send(Msg::Job { name, code, out });
            });
        }
        let m = local_minute();
        if m != self.minute { self.minute = m; let v = format!("{:02}:{:02}", m / 60, m % 60); self.rule("time", &v); let new = alloy_version(); if !new.is_empty() && new != self.version { self.version = new; self.check_at = Some(t + Duration::from_secs(60)); } }
        if self.snap_at.is_some_and(|a| a <= t) && self.game.is_none() { self.snap_at = None; for j in &mut self.jobs { if j.name == "a point to go back to" { j.next = t; } } }
        if !q && self.check_at.is_some_and(|a| a <= t) { self.check_at = None; self.look_after_update(); }
    }
    fn look_after_update(&self) { let tx = self.tx.clone(); std::thread::spawn(move || { let _ = tx.send(Msg::Checked(checks::look())); }); }

    // ------------------------------------------------------------ games and rules
    fn look_for_games(&mut self) {
        let seen = games::scan();
        if seen.other != self.other { self.other = seen.other; self.dirty = true; }
        // Steam can swap a game's first program for another: gone twice means closed
        if seen.game.is_none() && self.game.is_some() { self.missing += 1; if self.missing < 4 { return; } }
        self.missing = 0;
        if seen.game == self.game { return; }
        if let Some(old) = self.game.take() { self.closed(&old); }
        if let Some(new) = seen.game {
            if !self.names.contains_key(&new) { self.names = games::installed(); }
            let n = self.name(&new);
            self.game = Some(new.clone());
            self.since = Some(Instant::now());
            self.copy_at = Some(Instant::now() + self.often());
            self.say(format!("You started {n}"));
            // a rule first, then what you set for this game itself
            let mut list = rules::actions_for(&self.cfg, "game", &new);
            for a in self.cfg["games"][&new].as_object().map(actions::from_map).unwrap_or_default() { list.retain(|l| l.0 != a.0); list.push(a); }
            if !list.is_empty() { self.work(move || Msg::Applied { failed: actions::apply(&list, true), back: false }); }
            self.tell(&json!({"event": "game", "id": new, "name": n, "on": true}));
        }
        self.dirty = true;
    }
    fn closed(&mut self, id: &str) {
        let n = self.name(id);
        self.say(format!("You closed {n}"));
        self.work(|| Msg::Applied { failed: vec![], back: actions::put_back() });
        let played = self.since.take().map(|t| t.elapsed().as_secs() / 60);
        self.copy_at = None;
        if self.cfg["saves"] == json!(true) { self.copy_saves(id, 15, "After playing", played); }
        self.tell(&json!({"event": "game", "id": id, "name": n, "on": false}));
    }
    /// 3.2: a copy every half hour while you play
    fn often(&self) -> Duration { if env_or("ALLOY_CORE_QUICK", "") == "1" { Duration::from_secs(2) } else { Duration::from_secs(1800) } }
    fn while_playing(&mut self) {
        let (Some(g), Some(at)) = (self.game.clone(), self.copy_at) else { return };
        if Instant::now() < at { return; }
        self.copy_at = Some(Instant::now() + self.often());
        if self.cfg["saves"] == json!(true) { self.copy_saves(&g, 0, "While playing", self.since.map(|t| t.elapsed().as_secs() / 60)); }
    }
    fn copy_saves(&self, id: &str, wait: u64, why: &'static str, played: Option<u64>) {
        let (id, name, tx) = (id.to_string(), self.name(id), self.tx.clone());
        let wait = if env_or("ALLOY_CORE_QUICK", "") == "1" { 0 } else { wait };
        std::thread::spawn(move || {
            std::thread::sleep(Duration::from_secs(wait));         // it may still be writing
            let live = why == "While playing";
            // the game may be in the middle of saving: wait for a quiet moment, or leave it for next time
            if live && !(0..20).any(|i| { if i > 0 { std::thread::sleep(Duration::from_secs(6)); } saves::settled(&id) }) { return; }
            let result = saves::backup(&id, &name, why, played);
            if live && result.is_err() { return; }
            let _ = tx.send(Msg::Saved { name, result });
        });
    }
    fn rule(&mut self, t: &str, v: &str) {
        let list = rules::actions_for(&self.cfg, t, v);
        if list.is_empty() { return; }
        self.say(match t { "time" => format!("Your {v} rule ran"), "drive" => "Your rule for a USB stick ran".into(), _ => "Your sign-in rule ran".into() });
        self.work(move || Msg::Applied { failed: actions::apply(&list, false), back: false });
    }
    fn work(&self, f: impl FnOnce() -> Msg + Send + 'static) { let _ = self.work.send(Box::new(f)); }

    // ------------------------------------------------------------ messages
    fn handle(&mut self, m: Msg) {
        match m {
            Msg::Hello(id, c) => { if self.clients.len() < 64 { self.clients.insert(id, (c, false)); } else { let _ = c.shutdown(std::net::Shutdown::Both); } }
            Msg::Bye(id) => { self.clients.remove(&id); }
            Msg::Line(id, l) => match serde_json::from_str::<Value>(&l) {
                Ok(v) => self.command(id, v),
                Err(_) => self.send(id, &json!({"ok": false, "error": "That isn't something Core understands."})),
            },
            Msg::Reply(id, v) => self.send(id, &v),
            Msg::Exit { name, run, code } => self.exited(name, run, code),
            Msg::Job { name, code, out } => self.job_done(name, code, &out),
            Msg::Drives => {
                let v = mounted();
                if v == self.drives { return; }
                let new: Vec<String> = v.iter().filter(|p| !self.drives.contains(p)).map(|p| p.rsplit('/').next().unwrap_or("").to_string()).collect();
                let gone = self.drives.iter().any(|p| !v.contains(p));
                self.drives = v;
                self.tell(&json!({"event": "drives"}));
                for n in &new { self.say(format!("Drives saw “{n}”")); }
                if gone { self.say("A drive was removed".into()); }
                if !new.is_empty() { self.rule("drive", ""); }
            }
            Msg::Changed(f) => self.changed(&f),
            Msg::Applied { failed, back } => {
                if back { self.say("Your usual settings are back".into()); }
                if !failed.is_empty() { self.say(format!("Couldn't change: {}", failed.join(", "))); }
            }
            Msg::Saved { name, result } => match result {
                Ok(true) => { self.say(format!("Saved a copy of your {name} saves")); self.tell(&json!({"event": "copies"})); }
                Ok(false) => {}
                Err(e) => self.say(format!("Couldn't copy your {name} saves: {e}")),
            },
            Msg::Checked(v) => self.checked(v),
            Msg::Log(text) => self.say(text),
            Msg::Stop => self.stopping = true,
        }
    }
    fn changed(&mut self, f: &str) {
        match f {
            "facet/core.json" => { let c = rules::load(); if c != self.cfg { self.cfg = c; self.dirty = true; let on = self.scene.clone(); if on.is_some() && !self.cfg["scenes"].as_array().unwrap().iter().any(|s| s["id"].as_str() == on.as_deref()) { self.neutral(); } } return; }
            // you added an account: start looking for mail
            "facet/mail.json" => { if let Some(i) = self.children.iter().position(|c| c.part == "mail" && c.state == Up::Finished) { self.children[i].again = Some(Instant::now() + Duration::from_secs(1)); } return; }
            _ => {}
        }
        let mine = match f.split_once('/') {
            // files the shell writes by itself all the time
            Some(("state", n)) => !["notify-pictures", "update-popup", "reports", "session", "live-reloaded", "restart-snooze", "shell-reload", "welcome", "dnd"].iter().any(|x| n.starts_with(x)) && !n.ends_with(".tmp"),
            Some(("config", n)) => matches!(n, "kdeglobals" | "kcminputrc" | "kxkbrc" | "mimeapps.list"),
            Some(("facet", n)) => n == "weather.json" || n == "equalizer.json" || n == "gear.json",
            Some(("autostart", n)) => n.ends_with(".desktop"),
            _ => false,
        };
        // wait until you've stopped changing things; a game's or a scene's settings aren't yours
        if mine && self.game.is_none() && self.scene.is_none() { self.snap_at = Some(Instant::now() + Duration::from_secs(if env_or("ALLOY_CORE_QUICK", "") == "1" { 1 } else { 8 })); }
    }
    fn job_done(&mut self, name: &str, code: i32, out: &str) {
        let v: Value = serde_json::from_str(out).unwrap_or(Value::Null);
        let Some(j) = self.jobs.iter_mut().find(|j| j.name == name) else { return };
        j.busy = false;
        // 127/124: it isn't there or got stuck. Anything else is its own business (no internet).
        let was = j.bad;
        j.bad = if code == 124 || code == 127 { j.bad + 1 } else { 0 };
        if (was >= 3) != (j.bad >= 3) { self.dirty = true; }
        match name {
            "forecast" if v.is_object() => { self.weather = json!({"event": "weather", "now": v}); let w = self.weather.clone(); self.tell(&w); }
            "warnings" if v.is_object() => { self.alerts = json!({"event": "alerts", "now": v}); let w = self.alerts.clone(); self.tell(&w); }
            "a point to go back to" if v["saved"] == json!(true) && v["changed"].as_array().is_some_and(|c| !c.is_empty()) => {
                let what: Vec<&str> = v["changed"].as_array().unwrap().iter().filter_map(|c| c.as_str()).collect();
                self.say(format!("Changed: {}. You can go back in Settings", what.join(", ")));
                self.tell(&json!({"event": "undo"}));
            }
            _ => {}
        }
    }
    fn checked(&mut self, items: Value) {
        let v = alloy_version();
        let updated = self.check["version"].as_str().is_some_and(|o| !o.is_empty() && o != v);
        let bad = if updated { checks::broken(&self.before, &items) } else { vec![] };
        if !bad.is_empty() && !self.second_look {          // it may only have been slow to start
            self.second_look = true;
            self.check_at = Some(Instant::now() + Duration::from_secs(if env_or("ALLOY_CORE_QUICK", "") == "1" { 1 } else { 60 }));
            return;
        }
        self.second_look = false;
        self.check = json!({"version": v, "when": now(), "items": items, "broken": bad, "updated": updated || (self.check["updated"] == json!(true) && self.check["version"] == json!(v))});
        self.before = items;
        self.version = v.clone();
        let _ = write_whole(&core_state().join("check.json"), &self.check.to_string());
        self.dirty = true;
        if bad.is_empty() { if updated { self.say(format!("Aphelion {v} is in, and everything works")); } return; }
        let what = bad.join(" and ");
        self.say(format!("After the update to {v}, this stopped working: {what}"));
        std::thread::spawn(move || {
            let (_, a) = run(&["notify-send", "-a", "Aphelion", "-i", "dialog-warning", "-u", "critical", "-A", "back=Go back", "-A", "keep=Keep it", "--",
                &format!("Something stopped working after the update to {v}"), &format!("Not working: {what}. You can go back to the version you had.")], 3600);
            if a == "back" { run(&["qs", "-p", "/usr/share/vertex/quickshell/facet/shell.qml", "ipc", "call", "settings", "page", "updates"], 10); }
        });
    }

    // ------------------------------------------------------------ what the shell can ask
    fn command(&mut self, id: u64, v: Value) {
        let ok = |x: Value| { let mut r = json!({"ok": true, "id": v["id"], "do": v["do"]}); for (k, y) in x.as_object().into_iter().flatten() { r[k] = y.clone(); } r };
        let no = |e: &str| json!({"ok": false, "id": v["id"], "do": v["do"], "error": e});
        let game = v["game"].as_str().filter(|g| is_id(g)).map(|g| g.to_string());
        // things that take a while answer later, from their own thread
        let later = |f: Box<dyn FnOnce() -> Value + Send>| {
            let (tx, base) = (self.tx.clone(), json!({"ok": true, "id": v["id"], "do": v["do"]}));
            std::thread::spawn(move || { let mut r = base; for (k, y) in f().as_object().into_iter().flatten() { r[k] = y.clone(); } let _ = tx.send(Msg::Reply(id, r)); });
        };
        let answer = match v["do"].as_str().unwrap_or("") {
            "ping" => ok(json!({})),
            "status" => ok(self.state()),
            "watch" => {
                if let Some(c) = self.clients.get_mut(&id) { c.1 = true; }
                let (a, b, c) = (self.state(), self.weather.clone(), self.alerts.clone());
                for x in [a, b, c] { if !x.is_null() { self.send(id, &x); } }
                return;
            }
            "set" => match (v["key"].as_str(), v["value"].as_bool()) {
                (Some(k @ ("quiet" | "saves")), Some(b)) => { self.cfg[k] = json!(b); self.keep(ok(json!({})), no("Couldn't save that. Is the drive full?")) }
                _ => no("There's no such setting."),
            },
            // settings for one game; an empty list forgets it
            "game" => match (game, v["settings"].as_object()) {
                (Some(g), Some(m)) => {
                    if m.iter().any(|(k, x)| !matches!(k.as_str(), "volume" | "sound" | "mouse" | "eq" | "lights" | "dpi") || !actions::valid(k, x)) { no("That value can't be used.") }
                    else {
                        if m.is_empty() { self.cfg["games"].as_object_mut().unwrap().remove(&g); } else { self.cfg["games"][&g] = json!(m); }
                        self.keep(ok(json!({})), no("Couldn't save that. Is the drive full?"))
                    }
                }
                _ => no("There's no such game."),
            },
            "rule" => match rules::rule(&v["rule"]) {
                Some(r) => {
                    let l = self.cfg["rules"].as_array_mut().unwrap();
                    match l.iter().position(|x| x["id"] == r["id"]) { Some(i) => l[i] = r, None if l.len() >= 50 => { self.send(id, &no("That's as many rules as fit. Remove one first.")); return; } None => l.push(r) }
                    self.keep(ok(json!({})), no("Couldn't save that. Is the drive full?"))
                }
                None => no("Pick when it should happen, and at least one thing to do."),
            },
            "rule-remove" => { self.cfg["rules"].as_array_mut().unwrap().retain(|r| r["id"] != v["rule"]); self.keep(ok(json!({})), no("Couldn't save that. Is the drive full?")) }
            // 3.0: scenes. Going to one, back to neutral, and changing them
            "scene" => match self.cfg["scenes"].as_array().unwrap().iter().find(|s| s["id"] == v["scene"] && !v["scene"].is_null()).cloned() {
                Some(s) => {
                    let (list, sid) = (s["do"].as_object().map(actions::from_map).unwrap_or_default(), s["id"].as_str().unwrap_or("").to_string());
                    if self.scene.as_deref() != Some(&sid) { self.say(format!("Scene: {}", s["name"].as_str().unwrap_or(""))); }
                    self.scene = Some(sid.clone());
                    self.work(move || Msg::Applied { failed: actions::scene(Some(&sid), &list), back: false });
                    ok(json!({"scene": s}))
                }
                None => no("There's no such scene."),
            },
            "scene-off" => { self.neutral(); ok(json!({})) }
            "scene-save" => match rules::scene(&v["scene"]) {
                Some(s) => {
                    let l = self.cfg["scenes"].as_array_mut().unwrap();
                    match l.iter().position(|x| x["id"] == s["id"]) { Some(i) => l[i] = s.clone(), None if l.len() >= rules::GEARS => { self.send(id, &no("That's as many scenes as fit. Remove one first.")); return; } None => l.push(s.clone()) }
                    // the one that's on changes right away
                    if self.scene.as_deref() == s["id"].as_str() { let (list, sid) = (s["do"].as_object().map(actions::from_map).unwrap_or_default(), s["id"].as_str().unwrap_or("").to_string()); self.work(move || Msg::Applied { failed: actions::scene(Some(&sid), &list), back: false }); }
                    self.keep(ok(json!({})), no("Couldn't save that. Is the drive full?"))
                }
                None => no("Give the scene a name."),
            },
            "scene-remove" => {
                if self.scene.is_some() && self.scene.as_deref() == v["scene"].as_str() { self.neutral(); }
                self.cfg["scenes"].as_array_mut().unwrap().retain(|r| r["id"] != v["scene"]);
                self.keep(ok(json!({})), no("Couldn't save that. Is the drive full?"))
            }
            "restart" => {
                let p = v["part"].as_str().unwrap_or("").to_string();
                match PARTS.iter().find(|x| x.0 == p) {
                    None => no("There's no such part."),
                    Some(part) => {
                        let (q, t) = (self.quiet(), Instant::now());
                        for i in 0..self.children.len() { if self.children[i].part == p && !(self.children[i].quiet && q) { self.stop_child(i, Up::Restarting); let c = &mut self.children[i]; c.fails.clear(); c.told = false; c.again = Some(t + Duration::from_millis(700)); } }
                        for j in self.jobs.iter_mut().filter(|j| j.part == p && j.name != "updates") { j.bad = 0; if !j.busy { j.next = t; } }
                        self.say(format!("You restarted {}", part.1));
                        ok(json!({}))
                    }
                }
            }
            "games" => { self.names = games::installed(); ok(json!({"installed": self.names.iter().map(|(i, n)| json!({"id": i, "name": n, "copies": saves::list(i).len()})).collect::<Vec<_>>()})) }
            "sounds" => { later(Box::new(|| json!({"sounds": actions::sounds()}))); return; }
            "saves" => match game { Some(g) => ok(json!({"game": g, "copies": saves::list(&g)})), None => no("There's no such game.") },
            // 3.2: the Time machine: the copies of every game that has some, and of the ones asked about
            "points" => {
                let mut ids = saves::kept();
                for g in v["games"].as_array().into_iter().flatten().filter_map(|g| g.as_str()).filter(|g| is_id(g)).take(40) { if !ids.iter().any(|i| i == g) { ids.push(g.to_string()); } }
                self.names = games::installed();
                let games: Vec<(String, String)> = ids.into_iter().map(|i| { let n = self.name(&i); (i, n) }).collect();
                let playing = self.game.clone();
                let on = self.cfg["saves"] == json!(true);
                let here: Vec<String> = self.names.keys().cloned().collect();
                later(Box::new(move || json!({"on": on, "playing": playing, "games": games.iter().map(|(i, n)| json!({"id": i, "name": n, "here": here.contains(i), "found": !saves::places(i).is_empty(), "copies": saves::list(i)})).collect::<Vec<_>>()})));
                return;
            }
            "saves-keep" => match (game, v["copy"].as_str(), v["value"].as_bool()) {
                (Some(g), Some(c), Some(b)) if saves::forever(&g, c, b) => ok(json!({})),
                _ => no("There's no such copy."),
            },
            "saves-copy" | "saves-back" if game.is_some() && game == self.game => no("Close the game first."),
            "saves-copy" => match game {
                Some(g) => { let n = self.name(&g); later(Box::new(move || match saves::backup(&g, &n, "You asked for it", None) { Ok(new) => json!({"game": g, "new": new, "found": !saves::places(&g).is_empty()}), Err(e) => json!({"ok": false, "error": e}) })); return; }
                None => no("There's no such game."),
            },
            "saves-back" => match (game, v["copy"].as_str().map(|c| c.to_string())) {
                (Some(g), Some(c)) => {
                    let (n, tx, mods) = (self.name(&g), self.tx.clone(), v["only"].as_str() != Some("save"));
                    later(Box::new(move || match saves::restore(&g, &c, mods) { Ok(left) => { let _ = tx.send(Msg::Log(format!("Your {n} saves went back to an earlier copy"))); json!({"game": g, "left": left}) } Err(e) => json!({"ok": false, "error": e}) }));
                    return;
                }
                _ => no("There's no such copy."),
            },
            "check" => { self.look_after_update(); ok(json!({})) }
            "phone" => return self.phone(id, v["what"].as_str().unwrap_or("")),
            _ => no("Core doesn't know how to do that."),
        };
        self.send(id, &answer);
    }
    fn neutral(&mut self) {
        if self.scene.take().is_some() { self.say("Back to neutral: your usual settings are on".into()); }
        self.work(|| Msg::Applied { failed: actions::scene(None, &[]), back: false });
    }
    fn keep(&mut self, good: Value, bad: Value) -> Value {
        self.dirty = true;
        if rules::save(&self.cfg) { good } else { self.cfg = rules::load(); bad }
    }
    /// The buttons on your phone. Answers come back as a message on the phone.
    fn phone(&mut self, id: u64, what: &str) {
        let playing = self.game.as_ref().map(|g| self.name(g)).or(self.other.then(|| "a game".to_string()));
        let tx = self.tx.clone();
        match what {
            "check" => {
                let st = self.state();
                let bad: Vec<String> = st["parts"].as_array().unwrap().iter().filter(|p| p["state"] == "trouble").map(|p| p["name"].as_str().unwrap_or("").to_string()).collect();
                let v = self.version.clone();
                std::thread::spawn(move || {
                    let mut t = format!("Your PC is on, with Aphelion {v}. ");
                    t += &if bad.is_empty() { "No problems.".to_string() } else { format!("Needs a look: {}.", bad.join(", ")) };
                    if let Some(g) = playing { t += &format!(" Playing {g}."); }
                    if let Some(s) = ask(&["facet-update", "status"], 60)["staged"].as_str().filter(|s| !s.is_empty()) { t += &format!(" Aphelion {s} is ready to install."); }
                    let _ = tx.send(Msg::Reply(id, json!({"ok": true, "text": t})));
                });
            }
            "update" => {
                // the first press says what would happen, a second one within 2 minutes does it
                let sure = self.update_asked.take().is_some_and(|t| t.elapsed() < Duration::from_secs(120));
                if !sure { self.update_asked = Some(Instant::now()); }
                else { self.say("Your phone started an update".into()); }
                std::thread::spawn(move || {
                    let t = if sure {
                        let r = ask(&["facet-update", "download"], 3600);
                        r["message"].as_str().unwrap_or("The update didn't work. Try again later.").to_string()
                    } else {
                        let a = ask(&["facet-update", "available"], 90);
                        match (a["ok"] == json!(true), a["newer"] == json!(true)) {
                            (true, true) => format!("Aphelion {} is out. Press the button again within 2 minutes to get it.", a["version"].as_str().unwrap_or("")),
                            (true, false) => "Aphelion is up to date.".into(),
                            _ => "Couldn't reach the update server. Try again later.".into(),
                        }
                    };
                    let _ = tx.send(Msg::Reply(id, json!({"ok": true, "text": t})));
                });
            }
            "sleep" => {
                if let Some(g) = playing { return self.send(id, &json!({"ok": true, "text": format!("Not going to sleep: {g} is open.")})); }
                self.say("Your phone put the PC to sleep".into());
                self.send(id, &json!({"ok": true, "text": "Going to sleep."}));
                std::thread::spawn(|| { std::thread::sleep(Duration::from_secs(3)); run(&["systemctl", "suspend"], 30); });
            }
            _ => self.send(id, &json!({"ok": false, "error": "There's no such button."})),
        }
    }
}

pub fn block() { mask(libc::SIG_BLOCK); }
fn unblock() { mask(libc::SIG_UNBLOCK); }
fn mask(how: i32) {
    unsafe {
        let mut set: libc::sigset_t = std::mem::zeroed();
        libc::sigemptyset(&mut set);
        for s in [libc::SIGTERM, libc::SIGINT, libc::SIGHUP] { libc::sigaddset(&mut set, s); }
        libc::pthread_sigmask(how, &set, std::ptr::null_mut());
    }
}
/// For the programs run() starts too: they must still be stoppable.
pub fn unblock_child(c: &mut Command) { unsafe { c.pre_exec(|| { unblock(); Ok(()) }); } }
