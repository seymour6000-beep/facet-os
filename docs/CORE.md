# Vertex Core (6.0)

One Rust program per signed-in user (`build_files/vertex-core`, `/usr/bin/vertex-core`,
`vertex-core.service`). It runs on Niri only; the KDE session keeps the separate helpers.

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

**Socket:** `$XDG_RUNTIME_DIR/vertex/core.sock`, one JSON object per line. `{"do": "watch"}` gets the
state and events. Actions are a fixed list (`actions.rs`); nothing sent or saved is ever run as a command.
Changes for a game are written to `~/.local/state/vertex-core/put-back.json` before they're made.

Not possible yet: HDR per game (Niri has no HDR).
