# Vertex OS 3.0: from KDE Plasma to Niri (test branch `v3/niri`)

Started Sat Dec 19, 2026, 3 pm (Greg's request). Nothing from this branch is
merged, released or sent to Greg's PC until he has seen screenshots and said
yes. The weekly bug check (Tuesdays 1 am) must not ship anything from here.

## Greg's rules
- Vertex looks **exactly** as it does on KDE: the same taskbar, start menu, control deck,
  apps, icons, window frames, animations, colours and wallpaper.
- The one exception is the **sign-in screen**, which becomes the Vertex 2 design
  (docs/v2/screens/01-signin.jpg). KDE's sign-in program wouldn't allow that layout.
- If something can't look the same on Niri, tell Greg. Don't redesign it.
- Keep Bazzite underneath, Nvidia + DLSS, 3440x1440 @ 165 Hz, Ethernet, and the Windows dual boot.

## Safety net
KDE Plasma stays installed. On the sign-in screen, clicking the version
number (bottom-left) switches between **Vertex** (Niri) and **Vertex on KDE**
(2.x as it is today). If the Niri desktop ever fails, Greg can sign in on KDE.

## What is tied to KDE today, and the plan for each

| Piece | On KDE (2.x) | On Niri (3.0) | Status |
|---|---|---|---|
| Window manager | KWin | Niri 25.11+, every window floating (overlapping, like KDE) | **Started**: `usr/share/vertex/niri/config.kdl` |
| Session start | Plasma autostart runs `facet-session` | Niri runs `facet-session` (same splash, same crash restart) | **Started**: `vertex-niri-session`, `facet-session` |
| Sign-in screen | plasmalogin, KDE layout | greetd + Quickshell greeter, Vertex 2 design | **Built**: `usr/share/vertex/greeter/` |
| Wallpaper | Plasma wallpaper plugin `org.facet.aurora` | Shell draws the same pictures + animation (`Wallpaper.qml`) | **Built** |
| Taskbar window list, Close, Close all | KWin script `facetwindows` | `niri-windows.py` feeds the same windows service | **Built** (tests pass) |
| Minimise | KWin | Niri has none: windows move to a hidden workspace and come back on click | **Built**, needs a real-PC check |
| Taskbar hover previews | KWin effect | Niri has no live thumbnails for other apps | **Gap**: tell Greg |
| Window frames (Vertex 2 Prism frame) | KDE decoration plugin | Qt/KDE apps: a Qt Wayland decoration plugin drawing the same frame (`build_files/vertex-qtdeco`). Chrome/Steam draw their own (unchanged) | **Built** |
| Window open/close animations | KWin effects | Niri animations, tuned to Vertex timings | First pass in config |
| Lock screen | kscreenlocker (Ridgeline) | Quickshell `WlSessionLock` + PAM, sign-in screen layout (`LockScreen.qml`); locks on Super+L, loginctl, phone, before sleep (`niri-lock-watch.py`) | **Built** |
| Display settings (size, 165 Hz, scale, HDR) | kscreen-doctor | `facet-display` talks to `niri msg output` and remembers the choice | **Built** (HDR switch hidden) |
| HDR | KDE | Niri's HDR is not finished | **Gap**: tell Greg |
| Notifications | Plasma's pop-ups at top right | Vertex 2 pop-ups (`Notifications.qml`), Do not disturb respected | **Built** |
| Files | Dolphin | Keep Dolphin, with the Vertex frame | Checked in CI smoke test |
| Phone link | KDE Connect | KDE Connect daemon started by `niri-startup` | **Built** |
| KDE Wallet prompt | kwallet | Keep kwallet; unlocked at sign-in through PAM (greetd) | **Built** |
| Global keys (Super, Super+G, Ctrl+Alt+Del, Alt+F10…) | kglobalaccel | Niri binds | **Built**, except Super key alone (Niri can't bind a lone modifier: Super+Space opens Start) |
| Show desktop | KWin | Niri has none; overview instead | **Gap** |
| Volume pop-up | Plasma OSD | Vertex OSD in the shell (`VolumeOsd.qml`) | **Built** |
| Screen sharing / screenshots | KDE portal | GNOME portal for sharing; KDE's Open/Save windows kept | **Built** |
| Power: no idle dim/sleep | powerdevil | Nothing dims on Niri by default | Matches |
| Polkit password prompts | KDE agent | Same KDE agent, started by `niri-startup` (looks the same) | **Built** |

## Lock screen note
KDE's lock screen used KDE's layout over the Ridgeline picture. On Niri the
lock screen uses the new sign-in screen's layout (same picture), since it is
the same kind of screen. Ask Greg if he'd rather have the old layout.

## Testing
`tests/smoke-niri.sh` (CI, every trial build): Niri inside a virtual 3440x1440
KWin screen, the Vertex shell on Niri, every 3.0 piece opened, screenshots
printed into the log (VERTEX-SHOT-BEGIN … END, base64 JPEG).

## Status (Dec 19, evening)
All pieces built; the Niri smoke test passes and real screenshots came out of
the trial build (sign-in, desktop + Files with the Vertex frame, start menu,
control deck, notifications, volume, Settings > Display, lock screen).
Minimise and restore through the taskbar checked on Niri.
In CI screenshots only (not on a real PC): tinted icons are blank (software
drawing), app icons show as magenta squares (no icon theme in the test
container), Files is light (runs as root without your KDE colours).
Waiting for Greg's go-ahead before any release.

## Order of work
1. Foundation (done today): Niri config, session, wallpaper, windows bridge, sign-in screen, build changes.
2. Trial build on the branch (draft PR, never merged) and fix whatever Niri/greetd reject.
3. Lock screen, notifications, OSD, polkit prompt, portals.
4. Window frames (Qt decoration plugin), Display settings page on Niri.
5. Real screenshots of every screen on a test PC → Greg decides.
