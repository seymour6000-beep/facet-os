# Alloy Core

Made for Vertex 6.0 as Vertex Core; Alloy's own since 2.6. `core-move` moves what the old name kept
(undo points, save copies) and leaves links, so the version before still finds them.

One Rust program per signed-in user (`build_files/alloy-core`, `/usr/bin/alloy-core`,
`alloy-core.service`).

**What it does itself:** the schedule, starting stopped helpers again (Guard), drives, which game
is running, rules, settings per game, save backups, the update check, the phone's answers.

**What it runs as helpers:** `niri-windows.py`, `vertex-snap watch`, `niri-lock-watch.py`, `nightlight`,
`idle`, `wl-paste --watch` twice, `mail.py watch`; and on a schedule `facet-weather`, `auto-restart`,
`facet-report detect`, `reports.py check`, `backup.py snapshot`. A helper that ends with code 0 has
nothing to do here and isn't started again.

**Still separate:** the commands Settings and the panels call when you open them, the needs-Windows
check, clips, the weekly virus scan, the Open/Save windows, and the apps.

**If it stops:** systemd starts it again; after 5 times in 3 minutes, or when switched off
(`facet-core off`), `core-fallback` starts the same helpers and the three timers. A new helper in
`engine.rs` must also go in `core-fallback` (tests/test_600.py checks).

**Socket:** `$XDG_RUNTIME_DIR/alloy/core.sock`, one JSON object per line. `{"do": "watch"}` gets the
state and events. Actions are a fixed list (`actions.rs`); nothing sent or saved is ever run as a command.
Changes for a game are written to `~/.local/state/alloy-core/put-back.json` before they're made.

Game saves are in `~/.local/share/alloy/saves`.

Not possible yet: HDR per game (Niri has no HDR).
