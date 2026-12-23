# Vertex OS 4.0.0: build status

Branch `release/4.0.0`. Nothing is merged, tagged or released until Greg says to send it.
Plan: session 1 (Wed Dec 23, 3 am Halifax), session 2 (Wed Dec 23, 2 pm), session 3 (Thu Dec 24, 3 am) finishes and tells Greg.

## Blocker (session 1)
- **This run had no GitHub access to seymour6000-beep/facet-os** (the scheduled task wasn't given the repo).
  Cloning works (public), but push, issues and pull requests were refused by the git proxy. So:
  - the branch could not be pushed; the work is handed over as a patch series (see "Hand-off" below);
  - open GitHub issues could not be read (the review below is of the code only);
  - no draft PR / trial build could be started.
- Greg was notified at ~3:05 am. Fix: in a new claude.ai chat, add the repo with push access and recreate the three scheduled tasks there.

## Done and tested (session 1)
`bash tests/run-all.sh` is green after every step below. New checks: tests/test_400.py, more in tests/test_niri_windows.py and tests/test_windows.py.
- **5a Show desktop** (Super+D, taskbar menu): really minimises every window on the desktop; pressing again brings the same ones back. niri-windows.py `showdesktop`.
- **Minimise model**: minimised windows now live on a named Niri workspace `vertex-hidden` (config.kdl), so other workspaces can be desktops. The Niri patch (build_files/niri-minimize.patch) sends app minimise buttons there too; falls back to the old index-98 way if the workspace is missing. **`cargo check --locked` passes for niri v25.11 and v26.04 with the patch** (checked in session 1). The bridge "bounces" you off the hidden workspace (overview, stray keys) and restores a minimised window you pick there. niri-startup focuses workspace 2 at sign-in.
- **5b Taskbar previews + grouping** (TaskButton.qml, WindowPeek.qml, BarPopup.qml): hover an open app → glass card with one preview per window (title, ×, click to pick). Several windows: click shows the previews. Live picture = the window's spot on screen (ScreencopyView of the output, cropped to the window geometry that Niri reports). Minimised / other-desktop windows show the app icon. Real per-window capture (ext-image-copy-capture) exists only on Niri's unreleased main, not 25.11/26.04.
- **5c Settings > Sound** (SoundSection.qml, VolumeRow.qml, DeviceRow.qml): output devices + volume, microphone + level, per-app volume and mute (Quickshell PipeWire). No live mic meter (no safe Quickshell API for peaks in the shipped version).
- **5d Screenshot tool** (facet-snip, Snip.qml, SnipEditor.qml): Print / Super+Shift+S freeze the screen (grim, added to the image) → snip bar (Region / Window / Full screen) → editor (crop, pen, highlighter, arrow, box, 4 colours, undo, Copy, Save to Pictures/Screenshots, notification with "Open folder"). Alt+Print unchanged. Falls back to Niri's own picker if grim fails.
- **5e Virtual desktops**: taskbar switcher after the overview button (numbered chips with window dots + "+"), Super+Ctrl+Left/Right (go), Super+Ctrl+Shift+Left/Right (take the window along), right-click an app → "Move to desktop N / a new desktop". Empty desktops close by themselves when you leave them (Niri). Max 9. Quick slide animation for switching (was off).

## In progress / left to do
- [ ] 5f Vertex Files (file manager), default for folders, Dolphin as fallback.
- [ ] 5g HDR: **not doing it** — released Niri (25.11, 26.04) has no HDR output support (only resets HDR metadata). Switch stays hidden. Recorded for the changelog.
- [ ] Rest of the slow code review (step 3): Launcher, ControlDeck, Notifications, SettingsWindow, Wallpaper, LockScreen, greeter, scripts in usr/bin and libexec, vertex-prism, installer, workflows.
- [ ] Graphical upgrades (step 4): taskbar glass/texture/depth, start menu, crystal icon refresh (keep 1.6.0 folder icons), prism frames, notifications, settings, update app, sign-in, menus, animations.
- [ ] VERSION 4.0.0 + CHANGELOG "## 4.0.0" (no date).
- [ ] Draft PR "Vertex OS 4.0.0 (HOLD — waiting for Greg)" + trial build (needs repo access).
- [ ] Screenshots at 3440×1440 checked by eye.

## Bug fixes (4.0.0)
1. Clicking an open app on the taskbar never brought its window back, focused it or minimised it (it just launched the app again, e.g. a new Files window). Now: one window → restore / focus / minimise; several → pick from previews; middle-click → new window.
2. Open apps that aren't pinned (Vertex Browser, Discord, …) never appeared on the taskbar, so once minimised they were unreachable. They now show after the pins while open (games stay in the game bar).
3. Taskbar hover cards (weather, clock, update) were drawn outside the taskbar's window and cut off, so they never showed. Now their own layer (BarPopup).
4. Many highlights ignored the accent colour (fixed Vertex blue): taskbar search, weather and phone chips, deck tiles/switches, text fields, start menu selection, power menu, settings sidebar, game bar, network list, Mail/Photos/Write/Band-in-a-Box. New Theme.acc()/acc2().
5. Icon.qml: a Vertex icon that failed to load broke its `facet` binding for good (e.g. Wi-Fi strength icon could get stuck).
6. Rounded corner styles (Soft, Leaf, Bubble) weren't followed by taskbar islands/floating bar (always 16px round). New VCard.qml follows every style per corner; removed 4 copies of the same card code.
7. facet-open screenshot only worked on KDE (Spectacle); facet-open show-desktop opened the overview on Niri.
8. niri-windows.py: focus not cleared on a full window-list refresh; event buffer not reset when the event stream restarts; `is_active` not updated on WorkspaceActivated.

## Choices made on Greg's behalf ("just do the recommended option")
- Minimised windows go to a named hidden workspace (needed so desktops and minimise can live together).
- Window titles now go into the private taskbar file ($XDG_RUNTIME_DIR/facet/windows.json, folder 0700) for the previews; never into problem reports.
- Previews show the window's live spot on screen (overlapping windows can show in it) until Niri ships per-window capture; no clipboard tricks (niri's screenshot-window always overwrites the clipboard).
- Desktop switcher always visible on Niri as a small "+" (chips appear from 2 desktops) rather than a separate settings switch.
- No HDR switch (Niri can't do HDR yet).
- grim added to the image for the screenshot tool.

## Hand-off
- Session 1 could not push. The full branch is saved as a git bundle inside a private artifact page ("Vertex OS 4.0.0 hand-off"), base = main @ c476f52. To restore: decode the base64 block to v4.bundle, then `git fetch v4.bundle release/4.0.0:release/4.0.0`.
