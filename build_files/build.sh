#!/usr/bin/env bash
# Runs inside the image build (see Containerfile). Turns Bazzite into Facet OS.
set -euxo pipefail

CTX=/ctx
IMAGE_REF="${IMAGE_REF:-ghcr.io/example/sunholm-os:stable}"
ENABLE_PLYMOUTH="${ENABLE_PLYMOUTH:-0}"
FEDORA="$(rpm -E %fedora)"

# ---------------------------------------------------------------- files
cp -a "$CTX"/system_files/. /
chmod 0755 /usr/bin/facet-* /usr/libexec/facet/*
mkdir -p /usr/share/facet
printf '%s\n' "$IMAGE_REF" > /usr/share/facet/image-ref
FACET_VERSION="$(tr -d '[:space:]' < "$CTX/VERSION")"
[[ "$FACET_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
printf '%s\n' "$FACET_VERSION" > /usr/share/facet/version
# Release notes for the Facet Updates app ("What's new").
install -m 0644 "$CTX/CHANGELOG.md" /usr/share/facet/CHANGELOG.md

# ---------------------------------------------------------------- Quickshell
# Quickshell isn't in the Fedora repos for current releases, so it comes from
# COPR. Try the main COPR first, then a second one that also packages it.
install_quickshell() {
    local owner="$1"
    local project="$2"
    local repo="/etc/yum.repos.d/_facet_${project}.repo"
    curl -fsSL --retry 3 \
        "https://copr.fedorainfracloud.org/coprs/${owner}/${project}/repo/fedora-${FEDORA}/${owner}-${project}-fedora-${FEDORA}.repo" \
        -o "$repo" || { rm -f "$repo"; return 1; }
    if dnf5 -y install quickshell; then
        rm -f "$repo"          # updates arrive with the next image build
        return 0
    fi
    rm -f "$repo"
    return 1
}
install_quickshell errornointernet quickshell || install_quickshell avengemedia quickshell
command -v qs >/dev/null || command -v quickshell >/dev/null
# Some packages only ship "quickshell"; Facet's scripts call "qs".
if ! command -v qs >/dev/null; then ln -s "$(command -v quickshell)" /usr/bin/qs; fi

# Fonts used by the shell (optional: the shell falls back to the default font).
dnf5 -y install --skip-unavailable rsms-inter-fonts jetbrains-mono-fonts-all || true
# Alloy's own lettering, Barlow, is in /usr/share/fonts/barlow (SIL Open Font License)
fc-cache -s /usr/share/fonts/barlow && [ -n "$(fc-list | grep Barlow)" ]          # (grep -q stops early, and pipefail then fails the build)

# ---------------------------------------------------------------- security
# Virus scanner (ClamAV) with automatic definition updates.
dnf5 -y install --skip-unavailable clamav clamav-update clamav-freshclam
command -v clamscan >/dev/null
sed -i '/^Example/d' /etc/freshclam.conf 2>/dev/null || true
if [ -e /usr/lib/systemd/system/clamav-freshclam.service ]; then
    systemctl enable clamav-freshclam.service
fi
# Weekly scan of Downloads for every user.
systemctl --global enable facet-scan.timer facet-report.timer facet-anticheat.service facet-mail-check.timer facet-auto-restart.timer

# Firewall: Facet zone blocks all incoming connections except Steam Remote Play,
# local game transfers, KDE Connect and network discovery.
systemctl enable firewalld.service
if grep -q '^DefaultZone=' /etc/firewalld/firewalld.conf; then
    sed -i 's/^DefaultZone=.*/DefaultZone=facet/' /etc/firewalld/firewalld.conf
else
    echo 'DefaultZone=facet' >> /etc/firewalld/firewalld.conf
fi
if command -v firewall-offline-cmd >/dev/null; then
    firewall-offline-cmd --check-config
fi

# 1.2.0: Facet's own backgrounds only. Remove stock wallpapers that nothing in the
# system refers to (look-and-feel defaults, lock screen, login screen, Bazzite
# scripts); anything still referenced is kept so no screen ends up blank.
set +x
wp_dirs=""
for d in /usr/share/plasma /etc/xdg /etc/skel /usr/share/kde-settings /usr/share/ublue-os /usr/libexec /usr/share/sddm /usr/lib/plasmalogin; do
    [ -d "$d" ] && wp_dirs="$wp_dirs $d"
done
removed=0
for w in /usr/share/wallpapers/*; do
    n="$(basename "$w")"
    case "$n" in Sunholm*|Alloy*|Vertex*|Default) continue ;; esac   # our own backgrounds (Alloy's, and the ones from Vertex)
    stem="${n%.*}"
    rc=0
    # shellcheck disable=SC2086
    grep -rIqsF -e "$n" -e "wallpapers/$stem" $wp_dirs 2>/dev/null || rc=$?
    if [ "$rc" -ne 1 ]; then          # found (0) or unsure (2): keep it
        echo "facet: keeping wallpaper $n"
        continue
    fi
    rm -rf -- "$w"; removed=$((removed + 1))
done
echo "facet: removed $removed unused stock wallpapers"
set -x
for w in SunholmFarSun AlloyMetal AlloyBlades AlloyBladesNight AlloyNight AlloyCopper AlloySteel AlloyNightHaul AlloyFirstLight AlloyAurora AlloyRedRock AlloyDunes AlloyOcean AlloyLiquid AlloyHeat AlloyTurned; do test -f /usr/share/wallpapers/$w/contents/images/3440x1440.jpg; done

# 1.0.3: don't pop up the "Bazzite Portal" welcome app for new accounts (Facet has
# its own welcome). The app itself stays available in the launcher.
rm -f /etc/skel/.config/autostart/bazzite-portal.desktop

# No remote logins unless you turn them on yourself (sudo systemctl enable --now sshd).
systemctl disable sshd.service 2>/dev/null || true


# ---------------------------------------------------------------- services
systemctl enable facet-firstboot.service facet-boot.service
# 1.6.5: new versions are looked for every 5 minutes. 3.7: the daily update is for apps only
# (uupd.service.d/50-alloy-apps.conf), so make sure this uupd knows how to leave the system alone.
systemctl enable facet-update-watch.timer
[[ "$(uupd --help 2>&1)" == *--disable-module-system* ]]

# ---------------------------------------------------------------- image signing policy
# If you added keys/cosign.pub (and the SIGNING_SECRET repo secret), updates are
# verified with it. Without a key, the image is accepted unsigned.
# Vertex, Alloy and Sunholm can switch to each other, so all their addresses are accepted.
POLICY=/etc/containers/policy.json
for REPO_REF in "${IMAGE_REF%/*}/facet-os" "${IMAGE_REF%/*}/alloy-os" "${IMAGE_REF%/*}/sunholm-os"; do
    if [ -f "$CTX/keys/cosign.pub" ]; then
        install -Dm0644 "$CTX/keys/cosign.pub" /etc/pki/containers/facet-os.pub
        jq --arg r "$REPO_REF" '.transports.docker[$r] = [{
              "type": "sigstoreSigned",
              "keyPath": "/etc/pki/containers/facet-os.pub",
              "signedIdentity": {"type": "matchRepository"}}]' "$POLICY" > /tmp/policy.json
        mkdir -p /etc/containers/registries.d
        printf 'docker:\n  %s:\n    use-sigstore-attachments: true\n' "$REPO_REF" \
            > "/etc/containers/registries.d/${REPO_REF##*/}.yaml"
    else
        jq --arg r "$REPO_REF" '.transports.docker[$r] = [{"type": "insecureAcceptAnything"}]' \
            "$POLICY" > /tmp/policy.json
    fi
    mv /tmp/policy.json "$POLICY"
done

# ---------------------------------------------------------------- branding
# Only the display name changes; ID/VARIANT stay Bazzite's so its tools keep working.
# 3.9.3: just "Alloy OS x.y.z" (shown in the boot menu); the base is still Bazzite.
sed -i "s/^PRETTY_NAME=.*/PRETTY_NAME=\"Sunholm ${FACET_VERSION}\"/" /usr/lib/os-release
sed -i "s/^DEFAULT_HOSTNAME=.*/DEFAULT_HOSTNAME=\"sunholm\"/" /usr/lib/os-release          # a new PC's name on your network

# ---------------------------------------------------------------- boot splash (3.9.3: on)
# The Alloy boot screen instead of Bazzite's. This rebuilds the boot image
# (initramfs) the same way Bazzite builds its own, then checks that everything
# that was in Bazzite's (every kernel module, the NVIDIA driver above all, and
# every tool) is still in ours. Anything missing fails the build, never the PC.
# A repository variable FACET_PLYMOUTH=0 still turns it off.
if [ "$ENABLE_PLYMOUTH" = "1" ]; then
    KVER="$(find /usr/lib/modules -mindepth 1 -maxdepth 1 -printf '%f\n' | sort -V | tail -n1)"
    INITRD="/usr/lib/modules/$KVER/initramfs.img"
    lsinitrd "$INITRD" 2>/dev/null | awk '{print $NF}' | grep -E '\.ko(\.(xz|zst|gz))?$|^usr/(s?bin|lib/systemd)/' \
        | sed -E 's/\.(xz|zst|gz)$//' | sort -u > /tmp/initrd-before.txt
    [ -s /tmp/initrd-before.txt ] || { echo "facet: couldn't read Bazzite's boot image to compare"; exit 1; }
    echo "facet: Bazzite's boot image has $(wc -l < /tmp/initrd-before.txt) modules and tools"
    rpm -q plymouth-plugin-script plymouth-plugin-label >/dev/null 2>&1 \
        || dnf5 -y install plymouth-plugin-script plymouth-plugin-label
    plymouth-set-default-theme facet
    dracut --no-hostonly --kver "$KVER" --reproducible --zstd -v --add ostree -f "$INITRD"
    chmod 0600 "$INITRD"
    lsinitrd "$INITRD" 2>/dev/null | awk '{print $NF}' | grep -E '\.ko(\.(xz|zst|gz))?$|^usr/(s?bin|lib/systemd)/' \
        | sed -E 's/\.(xz|zst|gz)$//' | sort -u > /tmp/initrd-after.txt
    missing="$(comm -23 /tmp/initrd-before.txt /tmp/initrd-after.txt)"
    if [ -n "$missing" ]; then
        echo "facet: the new boot image is missing:"; echo "$missing"; exit 1
    fi
    lsinitrd "$INITRD" > /tmp/initrd-list.txt 2>/dev/null || true   # (whole list first: grep -q on a pipe trips pipefail)
    grep -q "usr/share/plymouth/themes/facet/facet.script" /tmp/initrd-list.txt \
        || { echo "facet: Alloy boot screen not in the boot image:"; grep -i plymouth /tmp/initrd-list.txt | head -40; exit 1; }
    if ls /usr/lib/modules/"$KVER"/extra/nvidia* /usr/lib/modules/"$KVER"/extra/*/nvidia* >/dev/null 2>&1 \
       && grep -q "/nvidia" /tmp/initrd-before.txt; then
        grep -q "/nvidia.ko" /tmp/initrd-after.txt || { echo "facet: NVIDIA driver not in the boot image"; exit 1; }
    fi
    echo "facet: Alloy boot screen on; boot image has $(wc -l < /tmp/initrd-after.txt) modules and tools, nothing missing"
fi

# ---------------------------------------------------------------- Facet Photos + Player (1.3.0)
# 2.6.1: the folder list that doesn't miss a file
for a in facet-files facet-media; do cp /usr/share/vertex/quickshell/facet/FolderList.qml /usr/share/vertex/quickshell/$a/FolderList.qml; done
# The two apps share Facet's look: copy the shell's building blocks next to them.
for f in Theme Glass HaloLine Icon IconButton FSlider; do
    cp /usr/share/vertex/quickshell/facet/$f.qml /usr/share/vertex/quickshell/facet-media/$f.qml
done
# Facet Mail (1.5.0) shares them too.
for f in Theme Glass HaloLine Icon IconButton; do
    cp /usr/share/vertex/quickshell/facet/$f.qml /usr/share/vertex/quickshell/facet-mail/$f.qml
done
# Alloy Write (1.6.0) too.
for f in Theme Glass HaloLine Icon IconButton FButton; do
    cp /usr/share/vertex/quickshell/facet/$f.qml /usr/share/vertex/quickshell/facet-write/$f.qml
done
# Alloy Files (4.0) too.
for f in Theme Prism HaloLine VCard Icon IconButton FButton; do
    cp /usr/share/vertex/quickshell/facet/$f.qml /usr/share/vertex/quickshell/facet-files/$f.qml
done
# Alloy Store (5.3) too.
for f in Theme Prism HaloLine VCard Icon IconButton FButton; do
    cp /usr/share/vertex/quickshell/facet/$f.qml /usr/share/vertex/quickshell/facet-store/$f.qml
done
# Task Manager (5.2) too.
for f in Theme Prism HaloLine VCard Icon FButton; do
    cp /usr/share/vertex/quickshell/facet/$f.qml /usr/share/vertex/quickshell/facet-tasks/$f.qml
done
# Alloy's own shapes, plates and menus: every one of its apps uses them.
for d in facet-media facet-mail facet-write facet-files facet-store facet-tasks facet-bandbox; do
    cp /usr/share/vertex/quickshell/facet/{Shapes.js,grain.frag.qsb} /usr/share/vertex/quickshell/facet/{SlantBox,MenuStrip,Grain}.qml /usr/share/vertex/quickshell/$d/
done
# Pictures open in Facet Photos, videos and music in Facet Player. Merged into the
# image's own default-apps lists so nothing else the base image sets is lost.
python3 -I - /usr/share/facet/mimeapps-facet.list /etc/xdg/mimeapps.list /etc/xdg/kde-mimeapps.list <<'PY'
import sys, configparser
ours = configparser.ConfigParser(interpolation=None, strict=False); ours.optionxform = str
ours.read(sys.argv[1])
for target in sys.argv[2:]:
    cfg = configparser.ConfigParser(interpolation=None, strict=False); cfg.optionxform = str
    cfg.read(target)
    if not cfg.has_section("Default Applications"):
        cfg.add_section("Default Applications")
    for k, v in ours.items("Default Applications"):
        cfg.set("Default Applications", k, v)
    with open(target, "w") as f:
        cfg.write(f, space_around_delimiters=False)
    print("facet: default apps set in", target)
PY

# ---------------------------------------------------------------- Alloy Write (1.6.0)
# KDE's file window, in case Alloy's can't open (usually already there).
dnf5 -y install --skip-unavailable kdialog || true
command -v kdialog >/dev/null || echo "facet: kdialog not available; the file window's fallback in Alloy's own apps needs it"

# ---------------------------------------------------------------- BandBox (2.1.0)
# The band's parts become sound through FluidSynth and the FluidR3 General MIDI
# soundfont (real recorded piano, bass, drums, guitar, strings, horns).
dnf5 -y install fluidsynth fluid-soundfont-gm
command -v fluidsynth >/dev/null
test -f /usr/share/soundfonts/FluidR3_GM.sf2 || test -f /usr/share/soundfonts/default.sf2
for f in Theme Glass HaloLine Icon IconButton FButton FSlider FSwitch; do
    cp /usr/share/vertex/quickshell/facet/$f.qml /usr/share/vertex/quickshell/facet-bandbox/$f.qml
done
# .bbox songs: their own file type and icon
update-mime-database /usr/share/mime
# A real take of the first example song, so a broken sound engine fails the build, not the PC.
BB_HOME="$(mktemp -d)"
HOME="$BB_HOME" XDG_CACHE_HOME="$BB_HOME/cache" XDG_CONFIG_HOME="$BB_HOME/config" \
    python3 -I /usr/libexec/facet/bandbox.py render < /dev/null > "$BB_HOME/take.json"
python3 -I -c 'import json, sys; r = json.load(open(sys.argv[1])); assert r["ok"] and r["duration"] > 30, r' "$BB_HOME/take.json"
rm -rf "$BB_HOME"

# ---------------------------------------------------------------- Alloy Browser
# Qt WebEngine (Chromium) for the browser; its program is built in the Containerfile's
# "browser" stage. Shares Prism (the cut-corner panel) with the shell.
dnf5 -y install qt6-qtwebengine qt6-qtwebchannel
cp /usr/share/vertex/quickshell/facet/Prism.qml /usr/share/vertex/browser/Prism.qml
cp /usr/share/vertex/quickshell/facet/HaloLine.qml /usr/share/vertex/browser/HaloLine.qml          # 5.0
cp /usr/share/vertex/quickshell/facet/{Shapes.js,grain.frag.qsb,SlantBox.qml,Grain.qml} /usr/share/vertex/browser/          # Alloy's icons and plates
# 2.2.3: the ad blocker's list (StevenBlack's hosts, fetched by CI; built-in fallback)
ab=-; [ -s "$CTX/build_files/adblock-hosts.txt" ] && ab="$CTX/build_files/adblock-hosts.txt"
python3 -I "$CTX/build_files/make-adblock-list.py" "$ab" "$CTX/build_files/adblock-builtin.txt" /usr/share/vertex/browser/adblock-domains.txt
chmod 0755 /usr/bin/vertex-browser
command -v xdg-settings >/dev/null || dnf5 -y install --skip-unavailable xdg-utils || true

# ---------------------------------------------------------------- clip recorder (1.4.0)
# GPU Screen Recorder (NVENC on Nvidia) for Alt+F10 clips. If the package isn't in
# the repos today, facet-clips installs the Flatpak the first time clips are switched on.
dnf5 -y install gpu-screen-recorder || echo "facet: gpu-screen-recorder package not available; Flatpak on demand"

# ---------------------------------------------------------------- Needs Windows check (1.4.0)
aw=-; [ -s "$CTX/build_files/awacy-games.json" ] && aw="$CTX/build_files/awacy-games.json"
python3 -I "$CTX/build_files/make-anticheat-list.py" "$aw" /usr/share/facet/anticheat-builtin.json /usr/share/facet/anticheat.json

# ---------------------------------------------------------------- updates without a restart (1.8.0)
# List every file Alloy owns, and what the rest of the system was built with, so
# a later update can tell whether it only changes Alloy's own files (then it is
# put in place right away, see /usr/libexec/facet/live-update.py) or needs a restart.
python3 -I - "$CTX" <<'PY'
import hashlib, os, subprocess, sys
ctx = sys.argv[1]
owned = set()
sf = os.path.join(ctx, "system_files")
for d, _, fs in os.walk(sf):
    for f in fs:
        owned.add("/" + os.path.relpath(os.path.join(d, f), sf))
for root in ("/usr/share/vertex", "/usr/share/facet", "/usr/libexec/facet", "/usr/share/icons/Facet"):
    for d, _, fs in os.walk(root):
        for f in fs:
            owned.add(os.path.join(d, f))
owned.add("/usr/share/facet/restart-after")      # written by the Containerfile after this
owned.add("/usr/share/facet/live-files")
owned.add("/usr/share/facet/live-env")
owned = {p for p in owned if "/__pycache__/" not in p}
with open("/usr/share/facet/live-files", "w") as f:
    f.write("\n".join(sorted(owned)) + "\n")
# The build recipe: if it changes, the update may add packages or change system
# settings, so it waits for a restart.
h = hashlib.sha256()
bf = os.path.join(ctx, "build_files")
for dirpath, dirs, files in sorted(os.walk(bf)):   # 2.0.2: sub-folders too (vertex-prism)
    dirs.sort()
    for fn in sorted(files):
        name = os.path.relpath(os.path.join(dirpath, fn), bf)
        if name in ("awacy-games.json", "adblock-hosts.txt"):   # downloaded lists change daily
            continue
        h.update(name.encode() + b"\0" + open(os.path.join(dirpath, fn), "rb").read())
cf = os.path.join(ctx, "Containerfile")
if os.path.exists(cf):
    h.update(b"Containerfile\0" + open(cf, "rb").read())
qs = subprocess.run(["rpm", "-q", "--qf", "%{NEVRA}", "quickshell"], capture_output=True, text=True).stdout.strip()
with open("/usr/share/facet/live-env", "w") as f:
    f.write("recipe=%s\nquickshell=%s\n" % (h.hexdigest(), qs or "unknown"))
print("facet: %d Alloy files listed for live updates" % len(owned))
PY

# ---------------------------------------------------------------- Alloy 3.0 on Niri
# Niri is the window manager; KDE Plasma stays installed as "Alloy (KDE)", a
# safety net you can pick on the sign-in screen. greetd shows the Alloy sign-in
# screen (Quickshell) instead of KDE's.
dnf5 -y install niri xwayland-satellite greetd
# Screen sharing/screenshots on Niri go through GNOME's portal; Open/Save windows are Alloy's
# own since 5.1 (pick.py, with KDE's behind it).
dnf5 -y install --setopt=install_weak_deps=False xdg-desktop-portal-gnome xdg-desktop-portal-gtk
# 3.3.0: the Windows key on its own opens Start (reads keyboards with python-evdev)
dnf5 -y install --setopt=install_weak_deps=False python3-evdev wl-clipboard wtype swayidle wlsunset
# 4.0: the Alloy screenshot tool takes the picture with grim (facet-snip)
dnf5 -y install --setopt=install_weak_deps=False grim
# 4.2: the emoji picker needs a colour emoji font (Fedora has it already; make sure)
dnf5 -y install --skip-unavailable google-noto-color-emoji-fonts
command -v grim >/dev/null
python3 -c 'import evdev'
# 5.2: Settings > Printers finds printers with ippfind; ipp-usb makes USB ones show up too
dnf5 -y install --skip-unavailable cups-ipptool cups-client ipp-usb avahi
systemctl enable vertex-superkey.service
command -v niri >/dev/null && command -v xwayland-satellite >/dev/null && command -v greetd >/dev/null
niri --version
# Niri 25.11 or newer: true maximise (maximize-window-to-edges) and the rest of
# Alloy's settings need it.
nv="$(niri --version | grep -oE '[0-9]+\.[0-9]+' | head -1)"
python3 -I -c 'import sys; v = tuple(int(x) for x in sys.argv[1].split(".")); sys.exit(0 if v >= (25, 11) else 1)' "$nv"
chmod 0755 /usr/bin/vertex-niri-session /usr/bin/vertex-niri-display /usr/libexec/facet/niri-windows.py \
    /usr/libexec/facet/niri-lock-watch.py /usr/libexec/facet/niri-startup \
    /usr/libexec/facet/clipboard.py /usr/libexec/facet/idle /usr/libexec/facet/nightlight \
    /usr/libexec/facet/niri-config /usr/libexec/facet/desktop-items.py \
    /usr/bin/vertex-snap /usr/libexec/facet/superkey.py \
    /usr/libexec/facet/start-session /usr/libexec/facet/restart-windows \
    /usr/libexec/facet/greeter-start /usr/libexec/facet/greetd-setup /usr/libexec/facet/early-unlocked /usr/libexec/facet/wallet-open.py /usr/libexec/facet/signin-times.py /usr/libexec/facet/curtain /usr/libexec/facet/shell-ready /usr/libexec/facet/boot-full
# Both settings files must be valid, or the build stops here (never on the PC).
niri validate -c /usr/share/vertex/niri/config.kdl
niri validate -c /usr/share/vertex/greeter/niri.kdl
# (and with a screen's size and refresh rate added, as greeter-start does)
{ cat /usr/share/vertex/greeter/niri.kdl; echo 'output "DP-2" { mode "3440x1440@165.000"; }'; } > /tmp/greeter-test.kdl
niri validate -c /tmp/greeter-test.kdl && rm -f /tmp/greeter-test.kdl
# The sign-in screen shares the shell's look.
for f in Theme Prism HaloLine HaloStroke Icon FacetLogo SignInView Osk FacePic SlantBox Grain Curtain LightLine; do
    cp /usr/share/vertex/quickshell/facet/$f.qml /usr/share/vertex/greeter/$f.qml
done
cp /usr/share/vertex/quickshell/facet/{Shapes.js,grain.frag.qsb,mark.png,boot-back.png} /usr/share/vertex/greeter/
# greetd's account for the sign-in screen (the package makes "greetd" or "greeter").
GREETER="$(getent passwd greetd >/dev/null && echo greetd || echo greeter)"
getent passwd "$GREETER" >/dev/null
sed "s/@GREETER@/$GREETER/" /etc/greetd/vertex.toml > /etc/greetd/config.toml
sed -i "s/@GREETER@/$GREETER/g" /usr/lib/tmpfiles.d/vertex-greeter.conf
cp /etc/greetd/config.toml /usr/share/vertex/greetd.toml          # what greetd-setup starts from at every boot
systemctl cat greetd.service
# KDE Wallet opens with your sign-in password (no extra wallet prompt), as with KDE's sign-in.
# 6.0.1: Fedora's own file (in /usr/lib/pam.d now) has the wallet's lines, but skips it when
# it doesn't know the session is a desktop, and greetd doesn't say. It must work, or the build stops.
for f in /etc/pam.d/greetd /usr/lib/pam.d/greetd; do [ -f "$f" ] && break; done
echo "== $f"; cat "$f"
ls /usr/lib64/security/pam_kwallet5.so /usr/libexec/pam_kwallet_init
command -v socat >/dev/null || dnf5 -y install socat
python3 -I "$(dirname "$0")/greetd-pam.py" "$f" > /tmp/greetd.pam
install -m 0644 /tmp/greetd.pam /etc/pam.d/greetd && rm -f /tmp/greetd.pam
echo "== /etc/pam.d/greetd"; cat /etc/pam.d/greetd
# 6.2.2: the lock screen's check needs the system's own rules by their whole path.
for a in /etc/pam.d/system-auth /usr/lib/pam.d/system-auth; do [ -e "$a" ] && break; done
[ -e "$a" ]
sed -i "s#/etc/pam.d/system-auth#$a#" /usr/share/vertex/pam/vertex-lock
python3 -m py_compile /usr/libexec/facet/wallet-open.py /usr/libexec/facet/signin-times.py
echo "== the lock screen's check"; cat /usr/share/vertex/pam/vertex-lock "$a"
# KDE's sign-in program off, greetd on.
for dm in plasmalogin sddm; do systemctl disable "$dm.service" 2>/dev/null || true; done
systemctl enable greetd.service
ln -sf /usr/lib/systemd/system/greetd.service /etc/systemd/system/display-manager.service
# Only "Alloy" and "Alloy (KDE)" are offered; KDE's own entry is renamed.
if [ -f /usr/share/wayland-sessions/plasma.desktop ]; then
    sed -i 's/^Name=.*/Name=Sunholm (KDE)/' /usr/share/wayland-sessions/plasma.desktop
fi
# 6.0: Alloy Core. Not enabled: niri-startup starts it (KDE keeps the timers).
chmod 0755 /usr/bin/facet-core /usr/libexec/facet/core-fallback /usr/libexec/facet/eq.py /usr/libexec/facet/gear.py /usr/libexec/facet/tablet.py
# 6.2: what remapped buttons press goes through /dev/uinput (Steam's rules usually allow it already)
grep -rqE 'KERNEL=="uinput".*uaccess' /usr/lib/udev/rules.d || echo 'KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput"' >> /usr/lib/udev/rules.d/70-vertex-corsair.rules
# 6.3: turning the screen with the tablet needs its motion sensor
command -v monitor-sensor >/dev/null || dnf5 -y install --setopt=install_weak_deps=False iio-sensor-proxy
# 6.3: and its screen's brightness (the control deck's slider and the keys)
command -v brightnessctl >/dev/null || dnf5 -y install --setopt=install_weak_deps=False brightnessctl
# 6.3: the play, pause and next keys, and "what's playing" in the control deck, need playerctl (Bazzite has none)
command -v playerctl >/dev/null || dnf5 -y install --setopt=install_weak_deps=False playerctl
command -v brightnessctl >/dev/null && command -v playerctl >/dev/null
command -v wpctl >/dev/null && command -v pactl >/dev/null || echo "facet: wpctl or pactl is missing; settings per game can't change the sound"
test -x /usr/libexec/plasma-dbus-run-session-if-needed || echo "facet: KDE session starter moved; check start-session kde"

# ---------------------------------------------------------------- sanity checks
test -f /usr/share/vertex/quickshell/facet/shell.qml
test ! -e /etc/xdg/quickshell/facet
test -s /usr/share/facet/live-files && grep -q "^recipe=" /usr/share/facet/live-env
test -f /usr/share/vertex/quickshell/facet-media/Theme.qml
test -f /usr/share/vertex/quickshell/facet-mail/Theme.qml
test -f /usr/share/vertex/quickshell/facet-write/FButton.qml
test -f /usr/share/vertex/quickshell/facet-files/VCard.qml
# 5.3: the Store
test -f /usr/share/vertex/quickshell/facet-store/VCard.qml && test -x /usr/bin/vertex-store && python3 -m py_compile /usr/libexec/facet/store.py
# 5.2: Task Manager, controllers, printers, the terminal's colours
python3 -m py_compile /usr/libexec/facet/controllers.py /usr/libexec/facet/printer-admin.py
test -s /usr/share/vertex/terminal/vertex-halo.palette && test -x /usr/libexec/facet/terminal-look
command -v ippfind >/dev/null && command -v lpadmin >/dev/null || echo "facet: ippfind or lpadmin is missing; Settings > Printers can't find printers"
test -f /usr/share/vertex/quickshell/facet-tasks/VCard.qml && test -x /usr/bin/vertex-tasks /usr/bin/vertex-store && python3 -m py_compile /usr/libexec/facet/tasks.py
# 5.1: the Open and Save windows, the password window and the mouse pointer
test -f /usr/share/vertex/quickshell/facet-files/PickerShell.qml && test -x /usr/libexec/facet/pick.py && test -x /usr/libexec/facet/polkit-fallback
python3 -m py_compile /usr/libexec/facet/pick.py /usr/libexec/facet/phone-live.py /usr/libexec/facet/truck.py /usr/libexec/facet/doctor.py /usr/libexec/facet/company.py /usr/libexec/facet/dash.py /usr/libexec/facet/ford.py && test -x /usr/libexec/facet/phone-live.py && test -x /usr/libexec/facet/truck.py && python3 -c 'import dbus, dbus.mainloop.glib; from gi.repository import GLib'
test -s /usr/share/icons/Vertex/cursors/left_ptr
test -f /usr/share/xdg-desktop-portal/portals/kde.portal || echo "facet: KDE's portal file moved; the Open window has no fallback"
test -f /usr/share/vertex/quickshell/facet-bandbox/FSwitch.qml
test -f /usr/share/vertex/browser/Browser.qml && test -f /usr/share/vertex/browser/Prism.qml
test -f /usr/share/vertex/greeter/Prism.qml && test -s /etc/greetd/config.toml && ! grep -q @GREETER@ /etc/greetd/config.toml
python3 -m py_compile /usr/bin/facet-media /usr/bin/facet-anticheat /usr/bin/facet-drives /usr/bin/facet-phone \
    /usr/bin/facet-weather /usr/bin/facet-steam-recent /usr/bin/facet-recent-files /usr/libexec/facet/write.py \
    /usr/libexec/facet/bandbox.py /usr/libexec/facet/browser.py
test -x /usr/bin/facet-net
python3 -m py_compile /usr/libexec/facet/niri-windows.py /usr/bin/vertex-niri-display /usr/libexec/facet/niri-lock-watch.py /usr/libexec/facet/desktop-items.py /usr/bin/vertex-snap /usr/libexec/facet/superkey.py /usr/libexec/facet/clipboard.py /usr/bin/facet-system /usr/bin/facet-find-files
python3 -m py_compile /usr/bin/facet-net /usr/bin/facet-display /usr/bin/facet-security /usr/libexec/facet/redact.py
for s in /usr/bin/facet-chrome /usr/bin/facet-open /usr/bin/facet-power /usr/bin/facet-session \
         /usr/bin/facet-plasma-panel /usr/bin/facet-reboot-windows /usr/bin/facet-game /usr/bin/facet-scan /usr/bin/facet-lock-at-login \
         /usr/bin/facet-update /usr/bin/facet-report /usr/bin/facet-wallpaper /usr/bin/facet-mouse /usr/bin/facet-taskbar /usr/bin/facet-settings /usr/bin/facet-photos /usr/bin/facet-player /usr/bin/facet-files-look /usr/bin/facet-look /usr/bin/facet-core /usr/bin/facet-mail /usr/bin/facet-write /usr/bin/facet-bandbox /usr/bin/facet-clips /usr/bin/facet-overlay /usr/bin/facet-files /usr/bin/facet-snip /usr/bin/facet-windows /usr/bin/vertex-browser /usr/bin/vertex-tasks /usr/bin/vertex-niri-session /usr/libexec/facet/*; do
    [ -f "$s" ] || continue
    case "$s" in *.py) continue ;; esac
    bash -n "$s"
done
# On Alloy's own base: the accounts added here get the numbers every Alloy PC has.
if [ -f /usr/libexec/alloy-base/accounts.py ]; then
    for d in /usr/lib /etc; do
        python3 -I /usr/libexec/alloy-base/accounts.py /usr/libexec/alloy-base/accounts.txt $d/passwd $d/group
    done
fi
rm -rf /usr/bin/__pycache__ /usr/libexec/facet/__pycache__
