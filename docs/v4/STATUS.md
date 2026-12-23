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

- **5f Vertex Files** (facet-files, quickshell/facet-files/, libexec/facet/files.py, vertex-files.desktop): sidebar (places + drives with fullness bars), grid/list views with sorting, picture thumbnails, search (helper, hidden folders skipped), cut/copy/paste, rename, new folder, Move to Trash (gio trash only, never deletes), Properties, Copy path, open terminal here, Open in Dolphin, keyboard shortcuts. Default for folders (mimeapps inode/directory), facet-open files → facet-files → Dolphin fallback if Quickshell is missing.
- **Start menu**: labelled Lock / Sleep / Restart / Shut down buttons (PowerPill.qml, two by two); the "Today" date now follows the clock (it froze at the day the shell started).
- **Taskbar glass**: depth gradient toward the bottom edge and a soft accent glow under the lit top edge (Vertex style).
- **VERSION 4.0.0** and a CHANGELOG "## 4.0.0" draft (no date) — keep it up to date as work lands.
- **QML preview harness** (tools/qs-preview, dev only): PySide6 + stand-in Quickshell types, 3440×1440, prints every QML warning and saves a PNG. It caught a real bug (taskbar buttons' `bar: bar` binding to itself). Used to check by eye: taskbar, hover previews, start menu, Sound page, Vertex Files, screenshot editor (incl. drawing, crop and a full-size save). Run: `xvfb-run -a -s "-screen 0 3440x1440x24" python3 tools/qs-preview/preview.py out.png "Taskbar { id: tb; screen: Quickshell.screens[0] }" steps.json` (needs `pip install PySide6` and apt libxcb-cursor0 libgl1-mesa-dri).

## In progress / left to do
- [ ] 5g HDR: **not doing it** — released Niri (25.11, 26.04) has no HDR output support (only resets HDR metadata). Switch stays hidden. Recorded for the changelog.
- [ ] Rest of the slow code review (step 3). Done so far: Windows/taskbar/bridge, Icon, Apps, Menus, facet-open, deck, facet-dnd, niri config + niri-startup, KDE-leftover sweep. Still to read slowly: ControlDeck, Notifications, SettingsWindow (SettingRow radius ignores corner styles), Wallpaper, LockScreen, greeter, Updates/UpdatesWindow, PowerMenu, the rest of usr/bin and libexec, build_files/vertex-prism + vertex-qtdeco, installer/, .github/workflows (don't touch their safety conditions). Open GitHub issues still unread (no access in session 1).
- [ ] Graphical upgrades (step 4) still to do: crystal icon refresh via tools/make_icons.py (keep tools/make_folders.py output = 1.6.0 folder icons, light polish only); start menu search field + app grid tiles + open/close motion; tray/weather layout; prism window frames; notifications; Settings rows (corner styles); update app; sign-in screen; menus; animations. Use tools/qs-preview to check each by eye.
- [ ] VERSION 4.0.0 + CHANGELOG "## 4.0.0" (no date).
- [ ] Draft PR "Vertex OS 4.0.0 (HOLD — waiting for Greg)" + trial build (needs repo access).
- [ ] Screenshots at 3440×1440 checked by eye.

## Bug fixes (4.0.0)
(numbers continue below)
9. Taskbar buttons: `bar: bar` inside the new TaskButton bound the property to itself (caught by the preview harness before it shipped).
10. Start menu "Today" date never changed after the shell started (`new Date()` in a binding).
11. Game mode wrote KDE's Do not disturb setting even on Niri (no effect there; Vertex pop-ups already hide in game mode).
12. Vertex Files list/grid: search results vs folder detection.
13. Settings rows, control-deck tiles, buttons and text fields were always round, whatever the Corner style; the main button's hover was fixed blue.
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
- Vertex Files is a Quickshell app like Vertex Write (same look, same build pattern), with Dolphin kept as fallback and under its menu. No drag-and-drop between windows yet (copy/cut/paste and keys instead); recorded as a possible later addition.
- Start-menu power buttons: two-by-two labelled buttons in the Today column (same place, much easier to hit).

## Hand-off
**Next session, start here:**
1. If the repo is now attached with push access: clone, then restore this work (below), push `release/4.0.0`, and open the DRAFT PR "Vertex OS 4.0.0 (HOLD — waiting for Greg)" so the trial build runs. Watch both jobs; the Niri stage compiles the changed niri-minimize.patch (cargo check passed locally for v25.11 and v26.04) and `niri validate` checks the new `workspace "vertex-hidden"` and key binds.
2. Check the CI smoke screenshots (tests/smoke-niri.sh) for the taskbar, previews, start menu, Settings > Sound, Files. Consider adding `qs ipc call snip open <file> <output>` and a facet-files start to smoke-niri.sh.
3. Carry on with "left to do" above (code review of the remaining files, icon refresh, the other graphical upgrades), keeping CHANGELOG "## 4.0.0" in step.
4. Read the open GitHub issues (session 1 had no access) and fix the real ones.

- Session 1 ended about 4 am Halifax (it stopped early to keep the hand-off clean; plenty of the day's window was left).
- Session 1 could not push. The full branch is saved as a git bundle inside a private artifact page ("Vertex OS 4.0.0 hand-off"), base = main @ c476f52. To restore: decode the base64 block to v4.bundle, then `git fetch v4.bundle release/4.0.0:release/4.0.0`.
