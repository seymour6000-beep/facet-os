# Vertex OS 2.0 — "Prism" design (NOT FOR RELEASE until Greg approves)

Branch: design/v2. Never merge to main or push a version image from here without Greg's yes.

## Look
- Cut corners at the logo's angle (top-left and bottom-right) on every panel, button and tile, in place of rounded ones. Option in Settings to go back to rounded.
- Edges lit blue at the top-left cut, violet at the bottom-right.
- New wallpaper "Ridgeline": faceted blue-violet ridges with a chevron peak (Aurora stays available).
- Taskbar: three floating islands along the bottom — Vertex button + search | pinned apps | phone, weather, status, clock. Open apps marked with a small chevron.
- Motion: panels rise and unfold from their cut corner. Nothing dims behind the start menu.

## Screens (docs/v2/screens, 3440x1440 mock-ups)
01 sign-in · 02 desktop · 03 start · 04 control deck · 05 Settings · 06 Files · 07 Updates · 08 pop-ins · 09 power · 10 phone link · 11 game mode

## Built so far
- Theme.qml: v2 tokens (cut, cutSmall, ink, edgeLit, islandGap, barHeight2, roundCorners switch)
- Prism.qml: the cut-corner glass panel (drop-in for Glass)
- Ridgeline wallpaper at 3440x1440, 2560x1440, 3840x2160, 1920x1080
- BandBox (Greg's backing-band app) built in: app in /usr/share/vertex/bandbox, Electron runtime in /usr/lib/vertex/electron (pinned and SHA-256 checked), sounds fetched at build time (build_files/bandbox-sounds.txt), launcher facet-bandbox, .bbox file type, crystal icon; Vertex colours and cut corners. Tests: tests/test_bandbox.py
- VERSION stays 1.8.0 on this branch until release (2.0.0 set when Greg approves)

## Next, after approval
Swap Glass -> Prism across the shell; rebuild Taskbar as islands; new Launcher with "Jump back in" (Steam recent games); simpler ControlDeck; Settings hero headers + Look & feel page; power menu strip with hold-to-shut-down; game mode bar (Super+G); real screenshots from a trial build; then a release time from Greg.

## Known
- tests/test_update.sh "what's in this update" check fails on main too (pre-existing, not v2).

## Merged in
- 1.8.0 (PR #29, not yet released on main): updates that install without a restart. Shell files now live in /usr/share/vertex/quickshell.
