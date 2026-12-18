# Vertex OS

*Formerly Facet OS (renamed in 1.6.0). Behind the scenes the repository, the update
images (`facet-os`, `facet-os-live`) and the file names keep the old `facet` name, so
installed PCs keep updating from the same place.*

**Welcome to the future of operating systems.** Vertex OS is [Bazzite](https://bazzite.gg)
(a gaming-ready Fedora Linux with Nvidia drivers, Steam and Proton built in) wearing the
Vertex glass desktop: a floating glass taskbar along the bottom, a search launcher, a control
deck with Wi-Fi, sound and power, a boot-up splash and a first-login tour.

This folder is everything needed to build it. GitHub's free build servers turn it into
an installer **ISO** that you put on a USB stick and install onto your new drive, next to
Windows.

---

## What you get

| Part | What it does |
|---|---|
| **Taskbar** (bottom) | Left: Facet button (launcher), Google Chrome, Steam, Files, Terminal, Software, Settings, Overview — a dot means the app is running. Right: tray icons (Steam, Discord…), the status button (Wi-Fi, volume, battery — scroll on it to change volume), the clock and the **power button**. |
| **Power menu** | Big buttons: Shut down, Restart, Sleep, Lock, Sign out, **Restart into Windows**. Shut down and restart count down 5 seconds with a Cancel button, so a misclick is harmless. Arrow keys + Enter work. |
| **Facet Updates** | Your version and what's new, Check / Download / Restart to finish, update apps, automatic updates on or off, and going back to the previous version. A small "Facet OS X is ready" card pops up when an update has downloaded (never during a game). |
| **Bug reports** | If Facet spots a problem (the desktop crashing, a background job failing), it asks "Report it?". You see the report first — network names, addresses, your name and passwords are removed — and it opens as a pre-filled GitHub issue that you submit. Fixes ship as small updates. |
| **Animated background** | The Facet aurora slowly drifts and glows; it stops while a game or any maximised window is open. Switch it off with the **Background** tile in the control deck. |
| **Launcher** | Click the Vertex button or press **Meta+Space**. Type to search apps; **Enter** opens the top match, or searches Google in Chrome when nothing matches. Typing a web address opens it. |
| **Control deck** | Short and calm: greeting, six tiles (**Internet**, Bluetooth, Night light, Screenshot, **Background**, **Updates**), the volume slider, and one line each for **Display** and **Security** that open their details (Wi-Fi list and passwords, hidden networks, hotel/café sign-in pages; size, refresh rate and HDR per monitor; firewall, scans, game hosting). **More** has Files, sound and controller settings, apps, **Report a problem** and the classic Plasma desktop. |
| **Every screen size** | Native resolution, the fastest refresh rate, and a scale picked from each screen's real pixel density, so nothing looks zoomed in: 1080p, 1440p, 4K, 21:9 and 32:9 ultrawides, laptops, TVs and portrait screens. New monitors get the same treatment when plugged in. The taskbar, launcher and panels reshape to fit, and the wallpaper has a version for every screen shape. |
| **Restart into Windows** | One click (plus your password) restarts once straight into Windows. |
| **Welcome tour** | Opens on your first login. Open it again any time: search "Facet Welcome". |
| **Splash** | Facet logo animation while the desktop starts. (An optional boot-time splash is described below.) |
| **Chrome** | Installed automatically from Flathub the first time the PC is online, and set as your default browser. |
| **Updates** | The image rebuilds every day on GitHub with the latest Bazzite and security fixes; your PC picks them up in the background. |
| **Safety net** | If the Facet shell ever crashes 3 times in a row, Plasma's normal taskbar comes back by itself. |
| **Name + PIN** | First-boot setup asks your name and a 4-digit PIN. The lock screen opens the moment you type the 4th digit, and automatic sign-in at power-on goes straight to it. |
| **Security** | Firewall, virus scanner with weekly scans, hardened network and kernel settings, PIN lock, and a Security card in the control deck. See [Security](#security). |
| **Classic mode** | Control deck → *Classic Plasma desktop* turns Facet off for your account. Search "Facet Shell" in the app menu to turn it back on. |

Under the hood: Facet is a [Quickshell](https://quickshell.org) shell running on Bazzite's
KDE Plasma session (stable with Nvidia). Wi-Fi goes through NetworkManager, sound through
PipeWire.

---

## Gaming

Everything a Windows game needs is already built in:

| Need | Provided by |
|---|---|
| **DirectX 12** | VKD3D-Proton (inside Proton) |
| **DirectX 9, 10, 11** | DXVK (inside Proton) |
| **DirectX 8 and older, OpenGL, Vulkan** | Proton / Wine, Mesa and the Nvidia driver |
| Visual C++ runtimes, .NET, XAudio, media codecs | Proton installs them per game automatically |
| Steam games | Steam with Proton. In Steam: *Settings → Compatibility → Enable Steam Play for all other titles* |
| Epic, GOG, Amazon | **Heroic Games Launcher** (installed on first boot) |
| Battle.net, EA app, Ubisoft Connect, emulators | **Lutris** (installed on first boot) |
| Any other Windows program (.exe) | **Bottles** (installed on first boot) |
| Newer or tweaked Proton (Proton-GE) | **ProtonUp-Qt** (installed on first boot) |
| **HDR** | KDE Plasma HDR. Turn it on per monitor in the control deck → Display, then use the `facet-game %command%` launch option (below) |
| High refresh rates, G-Sync / FreeSync (VRR) | Picked automatically. Change them in control deck → Display |
| Controllers (Xbox incl. wireless dongle, PlayStation, Switch, 8BitDo) | Steam Input plus Bazzite's controller drivers. Control deck → Controllers |
| Performance mode, FPS overlay | GameMode, MangoHud and Gamescope (Bazzite) |
| Nvidia drivers, 32-bit libraries, anti-cheat runtimes (EAC/BattlEye where allowed) | Bazzite |

**`facet-game` launch option.** In Steam, right-click a game → *Properties* → *Launch Options*
and enter `facet-game %command%`. It turns on HDR for DirectX 9–12 games when your screen's
HDR is on, makes sure **Nvidia DLSS** (and Reflex) are available, and asks the PC for full
performance while the game runs. Add an FPS counter with `FACET_HUD=1 facet-game %command%`.
`FACET_NVAPI=0` turns the DLSS layer off for one game; `FACET_DLSS_UPGRADE=1` asks GE-Proton
for the newest DLSS version.

**Mouse acceleration is off** (flat), so the pointer moves exactly as far as your mouse —
what most players want for aiming. It's applied to every mouse at each sign-in. Turn
acceleration back on with `facet-mouse adaptive` (and off again with `facet-mouse flat`).

**Honest note: no Linux system can run every game.** A few online games use kernel
anti-cheat that refuses Linux, for example Valorant, Fortnite, Call of Duty, Apex Legends,
Battlefield 6, Rainbow Six Siege and GTA Online. That isn't something an OS can fix; the
publisher has to allow it. Facet OS handles this two ways:

- Check a game first at **areweanticheatyet.com** and **protondb.com**.
- For blocked games, the control deck's **Windows** button restarts straight into Windows.
  Then come back.

Single-player games and most online games (including many with Easy Anti-Cheat or BattlEye)
work. That's roughly 9 in 10 Windows games, and Steam Deck "Verified/Playable" titles
almost always run.

## Security

Protection that's on from the first boot, with nothing to set up:

| Layer | What it stops |
|---|---|
| **Read-only system** | Apps and viruses can't change the system's core files, and every update is a complete, verified system image. A bad update can be undone with `sudo bootc rollback`. |
| **Firewall** (Facet zone) | Blocks every incoming connection except replies to your own traffic, Steam Remote Play / local game transfers, KDE Connect and network discovery. Outgoing traffic, online games and Discord are unaffected. |
| **Virus scanner** (ClamAV) | Definitions update automatically. Your Downloads folder is scanned every week. Right-click any file in Files → **Scan for viruses**. Threats go to a private quarantine folder and are never deleted, so a false alarm can be undone. It also catches Windows viruses before you copy files to Windows. |
| **App sandboxing** | Store apps (Flatpak) run in a sandbox. SELinux stops programs from touching what they shouldn't. |
| **Secure Boot** | Blocks boot-level malware (enroll the key at install; see Step 5). |
| **Automatic updates** | Security fixes for the system, apps and firmware install in the background. |
| **Network privacy** | Encrypted DNS when your network supports it, and a different Wi-Fi hardware address per network so public hotspots can't track the PC between places. |
| **Hardening** | Ignores spoofed network traffic, hides kernel internals from apps, stops apps from reading other apps' memory, no remote login (SSH) unless you enable it. |
| **Screen & lock** | The screen never turns off and the PC never sleeps by itself; the PIN is asked at sign-in and whenever the PC wakes from sleep. |

The control deck's **Security** card shows all of this with ✓ marks, runs scans, and has
a **Game hosting** switch that opens ports while you host a game server (asks for your
password; turn it off afterwards). A warning shield appears in the taskbar if anything
needs attention.

**What you still control:** no computer is hack-proof. The biggest risks are phishing
emails and fake downloads, not the OS. Use a password manager and two-factor sign-in on your
accounts (Steam Guard, Google, Discord). Only install apps from the Software store or the
developer's own site. Choose **Encrypt my data** when installing if this is a laptop that leaves the house.

## Everyday apps

Installed automatically on first boot: **Google Chrome** (default browser), **Discord**,
**VLC** (for the rare file Facet Player can't play), **LibreOffice** (opens and saves Word, Excel and
PowerPoint files), **OBS Studio** (recording and streaming) and **Bottles**. Bazzite adds a
file manager, screenshots (**Print Screen**), clipboard history, Bluetooth, printers and the
**Software** store (taskbar) for thousands more apps. Updates for the system, apps and firmware
run on their own; control deck → **Updates** runs them right now.

Built in (1.3.0): **Facet Photos** (pictures and screenshots) and **Facet Player** (videos and
music). Double-clicking a picture, video or song opens them.

Built in (2.0.0): **BandBox**, a backing band. Type chords, pick one of 17 styles, and drums, bass,
piano, guitar, strings and a soloist play along. It has looping, tempo, transpose, and MIDI/WAV export.
The app is in `/usr/share/vertex/bandbox` and runs on the Electron runtime in `/usr/lib/vertex/electron`.
Its sounds are downloaded at build time from pinned sources (`build_files/bandbox-sounds.txt`).

---

## Step 1 — The update server (already set up)

This repository, **github.com/seymour6000-beep/facet-os**, is Facet OS's free update server:

- Every change pushed here (by you, or by Claude from chat) rebuilds the system image
  automatically on GitHub's free build servers (about 5–10 minutes).
- It also rebuilds **every day**, so Bazzite's fixes and security updates flow in.
- Your PC checks for a new image every 5 minutes and installs it; Vertex's own changes go in right
  away (1.8.0), anything deeper is used from the next restart.
- A bad update? Run `sudo bootc rollback` and restart to go back one version.

## Step 2 — Make the image public (once)

So your PC can download updates without a password:
**github.com/seymour6000-beep → Packages → facet-os → Package settings → Change visibility → Public.**

### Which graphics card do you have?
The default build is for **Nvidia GTX 16xx and all RTX cards**. If yours is older or different,
set a repository variable **before** building (Settings → Secrets and variables → Actions →
*Variables* → New variable), name `FACET_BASE_IMAGE`:

| Your GPU | Value |
|---|---|
| RTX 20/30/40/50, GTX 16xx | *(nothing — this is the default)* |
| GTX 9xx / 10xx | `ghcr.io/ublue-os/bazzite-nvidia:stable` |
| AMD or Intel | `ghcr.io/ublue-os/bazzite:stable` |

Not sure? On Windows press **Ctrl+Shift+Esc → Performance → GPU**; the name is at the top right.

## Step 3 — Get the installer (no build needed)

Facet OS installs in two parts: first **Bazzite** (the official, tested installer), then one
command that turns it into Facet OS. This is the route Universal Blue recommends for custom
images, and it's the same way your PC receives every future update.

1. Go to **bazzite.gg** and choose: **Desktop** → your GPU (**Nvidia**, newer cards = the
   "open" option) → **KDE Plasma** desktop. Download the ISO.
2. *(Optional, experimental)* A one-piece Facet OS ISO can also be built: Actions →
   **Build Facet OS installer ISO** → Run workflow. It currently fails on Fedora 45 because
   the ISO tool is being replaced upstream. Use the Bazzite ISO for now.

## Step 4 — Make the USB stick (Windows)

You need a USB stick of **16 GB or more** (everything on it will be erased).

1. Install **Fedora Media Writer** (fedoraproject.org/workstation/download), or **Rufus**.
2. Fedora Media Writer: *Select .iso file* → pick the Bazzite ISO you downloaded → choose your USB stick →
   **Write**. (In Rufus, when asked, pick **DD Image mode**.)

## Step 5 — Install on your new drive (keeps Windows)

**Before you start, in Windows:**
- Back up anything important.
- If Windows uses **BitLocker**, write down your recovery key (Settings → Privacy & security →
  Device encryption, or search "Manage BitLocker"). Firmware changes can make Windows ask for it.
- Turn off **Fast Startup**: Control Panel → Power Options → *Choose what the power buttons do* →
  *Change settings that are currently unavailable* → untick *Turn on fast startup*.

**Install:**
1. Fit the new drive, plug in the USB stick, and restart.
2. Press your PC's **boot menu key** while it starts (often **F12**, **F11**, **F8** or **Esc**)
   and choose the USB stick (the "UEFI" entry).
3. In the installer, at **Installation Destination**, tick **only the new drive**. Check its
   size and name so you don't pick the Windows drive. If it says there isn't enough space:
   **Reclaim space → Delete all → Reclaim space**. That only affects the drive you ticked.
   Optional: *Encrypt my data*.
4. Create your user (tick **administrator**), set the time zone, and install. Reboot when done.

**Secure Boot (first restart only):** a blue **MOK management** screen appears.
Choose **Enroll MOK → Continue → Yes**, type the password **`universalblue`**, then **Reboot**.

**Switch to Facet OS (once):** sign in, open **Konsole** (the terminal) from the app menu, and run:

```
sudo bootc switch ghcr.io/seymour6000-beep/facet-os:stable
```

Type your password when asked. When it finishes, restart. Facet OS starts with its splash
and Welcome tour. If that command complains about the image signature, use this instead:
`sudo rpm-ostree rebase ostree-unverified-registry:ghcr.io/seymour6000-beep/facet-os:stable`

## Step 6 — First boot

1. Sign in. The Facet splash plays and the **Welcome tour** opens.
2. **Get online:** click the status icons at the **bottom right** → **Internet** → pick your Wi-Fi → type the
   password → **Connect**. (Ethernet connects by itself.)
3. Within a few minutes **Google Chrome** installs in the background (you can also click Chrome
   on the taskbar, which installs it in a window you can watch). Chrome becomes your default browser.
4. Open **Steam** from the taskbar and sign in. For online games, check
   areweanticheatyet.com and protondb.com — some anti-cheat games only run on Windows.

**Switching between Windows and Facet OS:**
- From Facet: control deck → **Windows** (click twice, then enter your password).
- At power-on: your boot menu key, or set the drive you want by default in your PC's firmware
  (BIOS) boot order.

---

## Your name and PIN

The first time Facet OS starts, a setup screen asks for:

1. **Your name**: how Facet greets you.
2. **A 4-digit PIN**, typed twice. Each entry moves on the moment the 4th digit is in.
3. **Sign in automatically at power-on** (on by default): the PC skips the sign-in screen
   and goes straight to your lock screen.

Then it asks once for the password you made in the installer; after that the PIN replaces it.
The lock screen unlocks **as soon as the 4th digit is typed**, with no Enter needed, after
power-on, after sleep, and whenever the PC locks itself. To change your name, PIN or auto
sign-in later, search **Facet Account Setup** in the launcher.

Good to know: the PIN is also your admin password (for `sudo` and installing system
settings). Because auto sign-in starts the session before you type your PIN, Chrome stores its
saved passwords itself instead of in KDE Wallet. Choose *Encrypt my data* at install if the
PC could be stolen.

## Everyday tips

- **Screen too big or too small?** Control deck → Display → pick a size. ★ marks the sharpest
  one for that screen. *Auto* resets every monitor to its best resolution, refresh rate and size.
  A new refresh rate asks you to click **Keep** within 15 seconds; otherwise it switches back by
  itself, so a mode your monitor can't show never leaves you with a blank screen.
- **Meta+Space** — launcher. **Meta** on its own — Overview (all windows + search).
- **Updates** install in the background. Since 1.8.0, an update that only changes Vertex's own
  files (shell, apps, icons, scripts — everything listed in `/usr/share/facet/live-files`) goes in
  right away without a restart: `/usr/libexec/facet/live-update.py` copies those files into a
  temporary writable layer over `/usr` (`bootc usr-overlay`), and the downloaded system, which has
  the same files, takes over at the next restart. Changes to Bazzite, packages, `/etc` defaults or
  the build recipe wait for a restart. To undo a bad update, run `sudo bootc rollback` and restart.
- **Classic desktop:** control deck → *Classic Plasma desktop*. Back to Facet: search "Facet Shell".
- **Command line:** `qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call launcher toggle`, `... deck toggle`, `... welcome open`.

## Optional extras

- **Boot-time splash (Plymouth):** set the repository variable `FACET_PLYMOUTH` to `1`, then
  rebuild the image. It's off by default because it rebuilds the boot image.
- **Signed updates:** see `keys/README.md`.
- **Try it first in a virtual machine:** VirtualBox → New → Fedora (64-bit), 8 GB RAM, 64 GB
  disk, **Enable EFI**, attach the ISO. It runs slowly without a real GPU, but you can test the installer and desktop.

## Troubleshooting

| Problem | Fix |
|---|---|
| Build fails at "Check signing setup" | You committed `keys/cosign.pub` without the `SIGNING_SECRET` secret. Remove the file or add the secret. |
| `bootc switch` says "unauthorized" or "denied" | The package isn't public yet. See the end of Step 2. |
| No ISO artifact | The experimental ISO build currently fails on Fedora 45; use the Bazzite ISO (Step 3). |
| ISO build can't download the builder | The ISO tool is moving to a new home. Set the repository variable `FACET_ISO_BUILDER` to the new image name (see osbuild.org) and run it again. |
| Black screen / no Nvidia driver | Do the MOK enrollment above, or turn Secure Boot off in the firmware. Check the GPU table in Step 2. |
| No taskbar at all | Press **Alt+Space**, type *Terminal*, and run `facet-session --facet`; if Facet keeps crashing, Plasma's panel returns by itself. |
| Wi-Fi list is empty | Click the refresh arrow in the Internet section, or *Network settings…* for the full KDE settings. |
| "Restart into Windows" says Windows isn't found | Windows was installed in old BIOS/legacy mode. Use the boot menu key instead. |

## Project layout

```
Containerfile                 image recipe (starts FROM Bazzite)
build_files/build.sh          installs Quickshell, Facet files, services, branding
system_files/                 copied into the OS as-is
  usr/share/vertex/quickshell/facet/   the Facet shell (QML)
  usr/bin/facet-*             helpers: network, Chrome, power, session, Windows reboot
  usr/libexec/facet/          first-boot and first-login setup
disk_config/iso.toml.in       installer settings (never partitions by itself)
.github/workflows/            image build (daily) and ISO build (on demand)
tests/run-all.sh              checks that run without a real PC
```
