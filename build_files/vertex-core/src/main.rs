//! Vertex Core: the engine behind Vertex OS.
//!
//!   vertex-core run              the engine itself (vertex-core.service)
//!   vertex-core ask '{"do": …}'  one question, one line of JSON back
//!   vertex-core ping             exit 0 if it's running
//!   vertex-core phone check|update|sleep    the buttons on your phone (KDE Connect)
mod actions;
mod checks;
mod engine;
mod games;
mod rules;
mod saves;
mod util;

use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::time::Duration;

fn ask(text: &str, limit: u64) -> Option<String> {
    let mut c = UnixStream::connect(util::socket_path()).ok()?;
    c.set_read_timeout(Some(Duration::from_secs(limit))).ok()?;
    c.write_all(format!("{}\n", text.replace('\n', " ")).as_bytes()).ok()?;
    let mut l = String::new();
    BufReader::new(c).read_line(&mut l).ok().filter(|n| *n > 0)?;
    Some(l.trim().to_string())
}

/// Shown on every phone that's paired and in reach.
fn to_phones(text: &str) {
    let (_, ids) = util::run(&["kdeconnect-cli", "--list-available", "--id-only"], 15);
    for i in ids.split_whitespace().filter(|i| i.len() <= 80 && i.bytes().all(|c| c.is_ascii_alphanumeric() || b"_{}-".contains(&c)) && !i.starts_with('-')) {
        util::run(&["kdeconnect-cli", "-d", i, "--ping-msg", text], 15);
    }
}

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let a: Vec<&str> = a.iter().map(|s| s.as_str()).collect();
    let code = match a[..] {
        ["run"] => { engine::block(); engine::Engine::new().run() }
        ["ping"] => if ask(r#"{"do":"ping"}"#, 5).is_some() { 0 } else { 1 },
        ["ask", q] => match ask(q, 1200) { Some(l) => { println!("{l}"); 0 } None => { println!(r#"{{"ok": false, "error": "Vertex Core isn't running."}}"#); 1 } },
        ["phone", w @ ("check" | "update" | "sleep")] => {
            if w == "update" { to_phones("One moment…"); }
            let r = ask(&serde_json::json!({"do": "phone", "what": w}).to_string(), 3700).and_then(|l| serde_json::from_str::<serde_json::Value>(&l).ok()).unwrap_or_default();
            to_phones(r["text"].as_str().unwrap_or("Vertex Core isn't running on the PC right now."));
            0
        }
        _ => { eprintln!("usage: vertex-core run | ping | ask JSON | phone check|update|sleep"); 2 }
    };
    std::process::exit(code);
}
