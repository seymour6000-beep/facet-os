# Vertex OS 4.0.0: build status

Branch `release/4.0.0`. Nothing is merged, tagged or released until Greg says to send it.
Plan: session 1 (Wed Dec 23, 3 am Halifax), session 2 (Wed Dec 23, 2 pm), session 3 (Thu Dec 24, 3 am) finishes and tells Greg.

## GitHub access: solved (Wed Dec 23, 8:25 am)
The continued session 1 has push access. The bundle was restored (checksum and tip 1dfe8e2 verified), pushed, and draft PR **#64** opened, so trial builds run on every push. Open GitHub issues: none (the only issue ever, #35, was fixed in 3.9.4).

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

## Done and tested (session 1, continued, Wed Dec 23 from 8:20 am)
- **Code review finished.** Every file has now been read: the shell (all of quickshell/facet), greeter, usr/bin, usr/libexec/facet, Mail, Write, Photos, Player, BandBox, Browser, the two window-frame plugins, build.sh, Containerfile, installer and workflows (workflows not changed). Fixes are listed under "Bug fixes" (14 onward), tests in tests/test_400_scripts.py, test_400_apps.py and test_400_shell.py.
- **Graphics**: crystal icons recut (tools/make_icons.py, families of shades; folders untouched), start menu, control deck, weather, notifications, Settings (search, hero in your accent, real glow, own-photo background, "This PC" tiles), Vertex Updates notes, sign-in / lock, window frames, phone link, game bar, tour, menus and 13 new symbols. All checked by eye with tools/qs-preview at 3440x1440, also in Bubble, Leaf and Sharp corners and another accent.
- **qs-preview** now uses this tree's own icons and pictures and has realistic games, files, weather, updates, music and PC data, so it runs without anything installed in /usr. Notifications can be previewed too.
- **tests/run-all.sh now really fails** when a check fails (it hid failures behind `| tail` before).
- **CI smoke tests** cover the 4.0 pieces: open app on the taskbar, desktops, Show desktop, Vertex Files, Settings > Sound, snip bar.

## In progress / left to do
- [ ] 5g HDR: **not doing it**: released Niri (25.11, 26.04) has no HDR output support. Switch stays hidden. In the changelog.
- [ ] Sessions 2 and 3: nothing planned is left. The second read is done for niri-windows.py, windows.py, Files, Snip, taskbar/previews, Sound, Write, Mail, browser.py and BrowserWindow (bugs 38-45); worth a second look with the time: BandBox, the C++ browser host; merge main if it has moved; a last green build; then session 3 tells Greg it's done.
- [ ] CI's software drawing shows a faint ghost under the control deck and blank tinted symbols. Not real: the "gpu-" screenshots of the same panels are clean.
- [ ] Things only a real PC can show (nobody can test these before release): drag-to-edge snapping, Steam starting at sign-in, screen sharing, the frame's minimise button with several desktops.

## Trial builds
(newest last)
- 1dfe8e2: cancelled (newer push). caf6eeb: failed (the KDE smoke test called the Niri-only snip panel; test fixed). d0b7386: failed (window test expected no title field; now checks the real privacy point).
- b97129d (run 51344632898): **both jobs green**. 9930814 (run 51351243495): **both jobs green**, screenshots looked at (GPU-drawn control deck, weather, start menu, Settings, Updates; Vertex Files; frames; lock and sign-in; Christmas and New Year).
- cf54dbe (run 51357427220): failed: Vertex Files had a property set twice (my quick edit). Fixed; `tools/qs-preview/compile_all.py` now catches this before pushing.
- ece55ad (run 51365545133): **both jobs green**, Vertex Files opens under its own name and ends when closed.
- 5d68b56 and 2d55c6a: replaced by newer pushes before they finished (second-read fixes, bugs 37-45). The newest one's result is in "Hand-off".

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

14. The taskbar helper (niri-windows.py) crashed at sign-in, new in the 4.0 work: endless recursion before Niri had sent any workspaces. Everything on the taskbar would have been dead.
15. Window frames' own minimise button (vertexdeco.cpp) still used "workspace 99", which with desktops means a new desktop, not hidden. Now `vertex-hidden`. The frame also only knew 7 of 37 accents and only the Cut corner.
16. Start-up apps, clips and the portals never started on Niri (systemd refuses that target directly): new vertex-session.target. Steam's own "start at sign-in" works again. Chrome is masked so it never opens by itself, and so is Bazzite's own news window (bazzite-announcement). The trial build log lists everything that would start ("AUTOSTART" lines).
17. Dragging a window to a screen edge never snapped (vertex-snap crashed when Niri went quiet).
18. After "go back to the previous version" the newer one was downloaded again within minutes.
19. On Niri, crashes never reached the log, so no report card ever showed. They do now (expect a few real ones).
20. "Classic Plasma desktop" on Niri removed the taskbar for good. Hidden on Niri; the KDE desktop is still the version number on the sign-in screen.
21. All Vertex apps shared one taskbar button (all "org.quickshell"). Each has its own now (QS_APP_ID).
22. Pop-ups piled up during a game or Do not disturb and then all showed; closing the last with × left the next one on screen for good.
23. "Set as background" in Photos did nothing on Niri. Now works (facet-wallpaper picture FILE; a copy is kept).
24. Screenshot tool: pressing Esc while cropping broke Crop until the next restart; a failed save said nothing.
25. The phone link window closed and reopened whenever the phone's battery or messages changed.
26. The "restarting to install" card only counted down the first time.
27. Notification pictures reloaded in a loop (size and "loaded" chased each other).
28. Text from other apps (titles, songs, file names, mail subjects, web pages) was treated as HTML in many places; plain text now.
29. The Settings "glow" was a flat ellipse with a hard edge; cards' coloured edges stuck out past cut corners; the notification list cut off its last line.
30. Bluetooth, Sound and Date & time links opened KDE pages; they open Vertex's own.
31. Menus: Terminal and Task manager had other tools' symbols; "Taskbar settings" opened the wrong page (auto-hide moved next to the taskbar styles in Look & feel).
32. Update texts said "once a day"; it's every few minutes.
33. Scripts: 28 fixes (display settings kept when a screen is unplugged, KDE Connect commands kept, Trash on desktop links, copy to USB sticks, clipboard races, Latin American keyboard, recent KDE files, Wi-Fi names in reports, VPN profile deletion, scan wording, stalled update checks…).
34. Apps: about 60 fixes in Browser, Write, BandBox, Mail, Photos and Player (the big ones are in the changelog; each has a test in tests/test_400_apps.py or is described in the commit "slow review of the system scripts and bundled apps").
35. Vertex Files (new in 4.0, before release): right-click Open, Rename, Properties and Paste into folder did nothing; folders with # or % in the name wouldn't open; closed windows kept running; USB sticks only showed after reopening; no arrow keys. All fixed, plus mouse back/forward buttons, type-a-letter, and a Trash menu that leads to Dolphin's restore/empty.
36. Start menu: on an ultrawide the grid showed 20 apps across but Down jumped 14.
37. Installer image: the live desktop could be picked from Vertex's own session file (not built or tested here; ISO builds are by hand).
38. Settings > Sound: the Apps list would have shown apps that record, not apps that play. It now goes by PipeWire's own `media.class`. (The preview's stand-in and the old test had the same wrong guess; corrected.)
39. Taskbar: buttons for apps you haven't pinned, and the hover previews, were rebuilt every time any window's title changed (flicker, lost clicks). Now only when an app or window opens or closes.
40. Taskbar bridge: one odd Niri event or request could stop all taskbar clicks until sign-out.
41. Vertex Files: a slow search no longer covers the folder you went to since; a cut made during a long copy is kept; half-copied files (full drive) are taken away; moving folders to a USB stick; never into itself through a link; keyboard works after clicking a dialog away.
42. Screenshot tool: Print Screen pressed twice no longer photographs the tool itself; crop stays inside the picture.
43. Web page titles, file names and device names are always shown as plain text (previews, taskbar, Files, Sound, Mail, Photos, Player).
44. **Lock screen** (also wrong in 3.x): if the shell stopped while locked (a crash, or auto-restart after a live update), Niri stayed locked with no password box. LockScreen.qml keeps a note ($XDG_RUNTIME_DIR/facet/locked) and the next shell locks again; auto-restart waits while it's there, for the reload and for the restart countdown. smoke-niri.sh kills the shell while locked and checks (RELOCKED / UNLOCKED). Note for the release: the old 3.x shell doesn't write the note, so it's best to send 4.0.0 while Greg is at his PC.
45. vertex-snap woke up 20 times a second all the time; now only while a window is being dragged.

## Final session (Wed Dec 23, 2 pm)
Greg cancelled the 3 am session, so this one finishes the job. main had not moved; no open issues. Read again with fresh eyes: the sign-in and
session scripts, lock screen, window bridge and service, taskbar and previews, Snip, Sound, Vertex Files, BandBox, the C++ browser host and the
browser's pages, the window frame, Mail and Write helpers, start menu, notifications, Settings. Found and fixed (tests in test_400_shell.py, test_400_scripts.py):
46. Now that start-up apps work on Niri, Cinnamon's tray service (xapp-sn-watcher) would have started too and could have taken tray icons away from
    the taskbar. Kept off, as it was on 3.x. (Choice: off, because Vertex's taskbar is the tray.)
47. Clicking an app with several windows a second time opened its previews again instead of closing them.
48. With auto-hide on, the taskbar slid away under the previews as you moved up to them.
49. Vertex Files: changing only the capitals of a name on a USB stick said the name was taken.
50. (from the independent review, which said APPROVE) Vertex Files: moving a folder with "A.txt" and "a.txt" in it to a USB stick could lose one of them;
    a move to another drive now also waits until everything is really written before the originals go.
51. Alt+Tab to a minimised window could, rarely, go back without it. 52. Files hidden again with Ctrl+H stayed selected.
Left for later, on purpose: copy and paste between two Files windows, an Eject button (Dolphin has one), Show desktop bringing back only the last batch.
RESTART_AFTER still not touched (choice: the normal "restart when you like" pop-up; a forced restart isn't needed and Greg should be at the PC).
Results of the last trial build, the screenshots and the independent review are on PR #64, so this file doesn't start another build.

## Choices made on Greg's behalf ("just do the recommended option")
- Minimised windows go to a named hidden workspace (needed so desktops and minimise can live together).
- Window titles now go into the private taskbar file ($XDG_RUNTIME_DIR/facet/windows.json, folder 0700) for the previews; never into problem reports.
- Previews show the window's live spot on screen (overlapping windows can show in it) until Niri ships per-window capture; no clipboard tricks (niri's screenshot-window always overwrites the clipboard).
- Desktop switcher always visible on Niri as a small "+" (chips appear from 2 desktops) rather than a separate settings switch.
- No HDR switch (Niri can't do HDR yet).
- grim added to the image for the screenshot tool.
- Vertex Files is a Quickshell app like Vertex Write (same look, same build pattern), with Dolphin kept as fallback and under its menu. No drag-and-drop between windows yet (copy/cut/paste and keys instead); recorded as a possible later addition.
- Start-menu power buttons: two-by-two labelled buttons in the Today column (same place, much easier to hit).
- Icons: kept the navy crystal look and only recut the edges; the shade families stay inside blue, cyan and violet.
- Apps that start at sign-in: fixed as designed, so Steam starts quietly again. Chrome is held back because Greg said it must never open by itself.
- Auto-hide taskbar moved from Appearance to Look & feel, next to the taskbar styles.
- Your own picture as background: kept as a copy in ~/.local/state/facet/backgrounds, one at a time.
- "This PC" tiles in About: small addition, because the page was called "This PC" and showed nothing about it.
- RESTART_AFTER not touched: 4.0.0 changes the build, so it waits for a normal restart with the usual pop-up instead of restarting by itself. Session 3 can decide otherwise at release.
- Left alone on purpose: Chrome bookmarks edited in Vertex Browser come back at the next start (they mirror Chrome); Write drops headers and footers when it re-saves someone else's Word file; game mode always returns to "balanced".

## Hand-off
**State at the end of session 1 (Wed Dec 23, 12:35 pm):** everything planned is in. Code tip 06c3cab: `bash tests/run-all.sh` passes and
trial build run 51376912669 is **green on both jobs** (WINDOWS-OK, DESKTOPS-OK, SHOWDESK-OK, FILES-ENDED, RELOCKED=true, UNLOCKED=false,
both SMOKE OK, no QML errors). Its 3440×1440 screenshots were looked at (lock screen and the one that came back, start menu, taskbar with an
open app, snip bar, Sound, control deck, Vertex Files). Anything after 06c3cab is only this file. Draft PR: #64. main is still c476f52. No open GitHub issues.

Not provable in the trial build (no sound card there): Settings > Sound with real devices and playing apps. It's only been seen in the preview.

**Next session, start here:** clone, check out `release/4.0.0`, look at the newest trial build of PR #64 (both jobs) and at "In progress / left to do". The three rules: nothing merged, nothing tagged, nothing released until Greg says so.
Screenshots of a trial build: run page → Artifacts → "screenshots" (`gh api repos/seymour6000-beep/facet-os/actions/runs/RUN/artifacts`), or the VERTEX-SHOT blocks in the job log.
