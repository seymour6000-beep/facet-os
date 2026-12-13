# Facet OS

**Welcome to the future of operating systems.** Facet OS is [Bazzite](https://bazzite.gg)
(a gaming-ready Fedora Linux with Nvidia drivers, Steam and Proton built in) wearing the
Facet glass desktop: a floating app rail, a glass top bar, a search launcher, a control
deck with Wi-Fi, sound and power, a boot-up splash and a first-login tour.

This folder is everything needed to build it. GitHub's free build servers turn it into
an installer **ISO** that you put on a USB stick and install onto your new drive, next to
Windows.

---

## What you get

| Part | What it does |
|---|---|
| **Rail** (left) | Facet button (launcher), Google Chrome, Steam, Files, Terminal, Software, Settings, Overview. A dot = app is running. |
| **Top bar** | Overview, clock, tray icons (Steam, Discord…), and the status button (Wi-Fi, volume, battery, power). Scroll on it to change volume. |
| **Launcher** | Click the hexagon or press **Meta+Space**. Type to search apps; **Enter** opens the top match, or searches Google in Chrome when nothing matches. Typing a web address opens it. |
| **Control deck** | Greeting, **Quick actions** (Bluetooth, Screenshot, Updates, Controllers, Night light, Sound, Files, Apps), **Internet** (Wi-Fi list, password, hidden networks, hotel/café sign-in pages, Ethernet status), sound slider, **Display** (size, refresh rate, HDR for each monitor), Lock / Sleep / Sign out / Restart / **Windows** / Shut down. |
| **Every screen size** | Native resolution, the fastest refresh rate, and a scale picked from each screen's real pixel density, so nothing looks zoomed in: 1080p, 1440p, 4K, 21:9 and 32:9 ultrawides, laptops, TVs and portrait screens. New monitors get the same treatment when plugged in. The rail, bar, launcher and panels reshape to fit, and the wallpaper has a version for every screen shape. |
| **Restart into Windows** | One click (plus your password) restarts once straight into Windows. |
| **Welcome tour** | Opens on your first login. Open it again any time: search "Facet Welcome". |
| **Splash** | Facet logo animation while the desktop starts. (An optional boot-time splash is described below.) |
| **Chrome** | Installed automatically from Flathub the first time the PC is online, and set as your default browser. |
| **Updates** | The image rebuilds every day on GitHub with the latest Bazzite and security fixes; your PC picks them up in the background. |
| **Safety net** | If the Facet shell ever crashes 3 times in a row, Plasma's normal taskbar comes back by itself. |
| **Security** | Firewall, virus scanner with weekly scans, hardened network and kernel settings, auto-lock, and a Security card in the control deck. See [Security](#security). |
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
HDR is on, and asks the PC for full performance while the game runs. Add an FPS counter with
`FACET_HUD=1 facet-game %command%`.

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
| **Auto-lock** | The screen locks after 10 minutes idle and whenever the PC wakes from sleep. |

The control deck's **Security** card shows all of this with ✓ marks, runs scans, and has
a **Game hosting** switch that opens ports while you host a game server (asks for your
password; turn it off afterwards). A warning shield appears in the top bar if anything
needs attention.

**What you still control:** no computer is hack-proof. The biggest risks are phishing
emails and fake downloads, not the OS. Use a password manager and two-factor sign-in on your
accounts (Steam Guard, Google, Discord). Only install apps from the Software store or the
developer's own site. Choose **Encrypt my data** when installing if this is a laptop that leaves the house.

## Everyday apps

Installed automatically on first boot: **Google Chrome** (default browser), **Discord**,
**VLC** (plays any video or music file), **LibreOffice** (opens and saves Word, Excel and
PowerPoint files), **OBS Studio** (recording and streaming) and **Bottles**. Bazzite adds a
file manager, screenshots (**Print Screen**), clipboard history, Bluetooth, printers and the
**Software** store (rail) for thousands more apps. Updates for the system, apps and firmware
run on their own; control deck → **Updates** runs them right now.

---

## Step 1 — Put this project on GitHub (once, about 10 minutes)

You need a free GitHub account.

1. Go to **github.com/new**. Name the repository `facet-os`, choose **Public** (public
   repos get free build time and free storage for the ISO), and click **Create repository**.
2. Upload the files. The easiest way on Windows is **GitHub Desktop**:
   *File → Add local repository →* choose this unzipped `facet-os` folder →
   *create a repository here* → **Publish repository** (untick "Keep this code private").
   Or with Git:
   ```
   cd facet-os
   git init -b main
   git add .
   git commit -m "Facet OS"
   git remote add origin https://github.com/YOUR-NAME/facet-os.git
   git push -u origin main
   ```
   Make sure the hidden `.github` folder was uploaded. On github.com you should see
   `.github/workflows/build.yml`.
3. Open the **Actions** tab. If GitHub asks, click **I understand my workflows, enable them**.

## Step 2 — Build the system image (automatic, about 30–60 minutes)

Pushing the files starts **Build Facet OS image** by itself. Wait for the green check ✔.
(If it didn't start: Actions → *Build Facet OS image* → **Run workflow**.)

Then make the image public so your PC can download updates:
**your profile → Packages → facet-os → Package settings → Change visibility → Public.**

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

## Step 3 — Build the ISO (one click, about 40–90 minutes)

Actions → **Build Facet OS installer ISO** → **Run workflow** → **Run workflow**.

When it's green, open the run and scroll to **Artifacts**. Download **Facet-OS-ISO**
(about 6–9 GB). It downloads as a `.zip`: right-click → *Extract All*. Inside are
`Facet-OS-<date>.iso` and a `.sha256` checksum.

GitHub keeps the download for **90 days**. If you need it after that, just run the ISO
workflow again — it always builds from the newest image.

## Step 4 — Make the USB stick (Windows)

You need a USB stick of **16 GB or more** (everything on it will be erased).

1. Install **Fedora Media Writer** (fedoraproject.org/workstation/download), or **Rufus**.
2. Fedora Media Writer: *Select .iso file* → pick `Facet-OS-<date>.iso` → choose your USB stick →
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
2. Press your PC's **boot menu key** while it starts (often **F12**, **F11**, **F8** or **Esc**;
   check your motherboard's manual) and choose the USB stick (the "UEFI" entry).
3. The Facet OS installer opens. Pick your language.
4. **Installation Destination — read this carefully.** Tick **only the new drive**. Check its
   size and name so you don't pick the Windows drive. Leave *Automatic* selected; if it says
   there isn't enough space, click **Reclaim space → Delete all → Reclaim space**. That only
   affects the drive you ticked. Optional: tick *Encrypt my data* to protect the disk with a password.
5. **User Creation:** your name, username and password. Tick **Make this user administrator**.
6. Set your **Time & Date** (e.g. America/Halifax), then **Begin Installation**. When it's done,
   click **Reboot System** and remove the USB stick.

**Secure Boot (first restart only):** a blue **MOK management** screen appears.
Choose **Enroll MOK → Continue → Yes**, type the password **`universalblue`**, then **Reboot**.
This lets the Nvidia driver load with Secure Boot on, so Windows games with anti-cheat that
need Secure Boot keep working. If you miss the screen, open a terminal later and run
`ujust enroll-secure-boot-key`.

## Step 6 — First boot

1. Sign in. The Facet splash plays and the **Welcome tour** opens.
2. **Get online:** click the status icons at the **top right** → pick your Wi-Fi → type the
   password → **Connect**. (Ethernet connects by itself.)
3. Within a few minutes **Google Chrome** installs in the background (you can also click Chrome
   on the rail, which installs it in a window you can watch). Chrome becomes your default browser.
4. Open **Steam** from the rail and sign in. For online games, check
   areweanticheatyet.com and protondb.com — some anti-cheat games only run on Windows.

**Switching between Windows and Facet OS:**
- From Facet: control deck → **Windows** (click twice, then enter your password).
- At power-on: your boot menu key, or set the drive you want by default in your PC's firmware
  (BIOS) boot order.

---

## Everyday tips

- **Screen too big or too small?** Control deck → Display → pick a size. ★ marks the sharpest
  one for that screen. *Auto* resets every monitor to its best resolution, refresh rate and size.
  A new refresh rate asks you to click **Keep** within 15 seconds; otherwise it switches back by
  itself, so a mode your monitor can't show never leaves you with a blank screen.
- **Meta+Space** — launcher. **Meta** on its own — Overview (all windows + search).
- **Updates** install in the background and apply when you restart. To undo a bad update, run
  `sudo bootc rollback` in a terminal and restart.
- **Classic desktop:** control deck → *Classic Plasma desktop*. Back to Facet: search "Facet Shell".
- **Command line:** `qs -c facet ipc call launcher toggle`, `... deck toggle`, `... welcome open`.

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
| No ISO artifact | The image build must finish (green ✔) before you run the ISO workflow. |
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
  etc/xdg/quickshell/facet/   the Facet shell (QML)
  usr/bin/facet-*             helpers: network, Chrome, power, session, Windows reboot
  usr/libexec/facet/          first-boot and first-login setup
disk_config/iso.toml.in       installer settings (never partitions by itself)
.github/workflows/            image build (daily) and ISO build (on demand)
tests/run-all.sh              checks that run without a real PC
```
