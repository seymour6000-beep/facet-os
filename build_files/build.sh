#!/usr/bin/env bash
# Runs inside the image build (see Containerfile). Turns Bazzite into Facet OS.
set -euxo pipefail

CTX=/ctx
IMAGE_REF="${IMAGE_REF:-ghcr.io/example/facet-os:stable}"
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
    case "$n" in FacetAurora|FacetSignIn|Default) continue ;; esac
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
test -d /usr/share/wallpapers/FacetAurora && test -d /usr/share/wallpapers/FacetSignIn

# 1.0.3: don't pop up the "Bazzite Portal" welcome app for new accounts (Facet has
# its own welcome). The app itself stays available in the launcher.
rm -f /etc/skel/.config/autostart/bazzite-portal.desktop

# No remote logins unless you turn them on yourself (sudo systemctl enable --now sshd).
systemctl disable sshd.service 2>/dev/null || true


# ---------------------------------------------------------------- services
systemctl enable facet-firstboot.service facet-boot.service
# 1.6.5: new updates are looked for every 5 minutes (only while automatic updates are on).
systemctl enable facet-update-watch.timer

# ---------------------------------------------------------------- image signing policy
# If you added keys/cosign.pub (and the SIGNING_SECRET repo secret), updates are
# verified with it. Without a key, the image is accepted unsigned.
REPO_REF="${IMAGE_REF%:*}"
POLICY=/etc/containers/policy.json
if [ -f "$CTX/keys/cosign.pub" ]; then
    install -Dm0644 "$CTX/keys/cosign.pub" /etc/pki/containers/facet-os.pub
    jq --arg r "$REPO_REF" '.transports.docker[$r] = [{
          "type": "sigstoreSigned",
          "keyPath": "/etc/pki/containers/facet-os.pub",
          "signedIdentity": {"type": "matchRepository"}}]' "$POLICY" > /tmp/policy.json
    mkdir -p /etc/containers/registries.d
    printf 'docker:\n  %s:\n    use-sigstore-attachments: true\n' "$REPO_REF" \
        > /etc/containers/registries.d/facet-os.yaml
else
    jq --arg r "$REPO_REF" '.transports.docker[$r] = [{"type": "insecureAcceptAnything"}]' \
        "$POLICY" > /tmp/policy.json
fi
mv /tmp/policy.json "$POLICY"

# ---------------------------------------------------------------- branding
# Only the display name changes; ID/VARIANT stay Bazzite's so its tools keep working.
sed -i "s/^PRETTY_NAME=.*/PRETTY_NAME=\"Vertex OS ${FACET_VERSION} (Bazzite)\"/" /usr/lib/os-release

# ---------------------------------------------------------------- boot splash (opt-in)
# Rebuilding the initramfs is the one risky step, so it is off unless the
# ENABLE_PLYMOUTH build argument is 1. A failure here fails the build, never the PC.
if [ "$ENABLE_PLYMOUTH" = "1" ]; then
    plymouth-set-default-theme facet
    KVER="$(find /usr/lib/modules -mindepth 1 -maxdepth 1 -printf '%f\n' | sort -V | tail -n1)"
    dracut --no-hostonly --kver "$KVER" --reproducible --zstd -v --add ostree \
        -f "/usr/lib/modules/$KVER/initramfs.img"
    chmod 0600 "/usr/lib/modules/$KVER/initramfs.img"
fi

# ---------------------------------------------------------------- Facet Photos + Player (1.3.0)
# The two apps share Facet's look: copy the shell's building blocks next to them.
for f in Theme Glass Icon IconButton FSlider; do
    cp /usr/share/vertex/quickshell/facet/$f.qml /usr/share/vertex/quickshell/facet-media/$f.qml
done
# Facet Mail (1.5.0) shares them too.
for f in Theme Glass Icon IconButton; do
    cp /usr/share/vertex/quickshell/facet/$f.qml /usr/share/vertex/quickshell/facet-mail/$f.qml
done
# Vertex Write (1.6.0) too.
for f in Theme Glass Icon IconButton FButton; do
    cp /usr/share/vertex/quickshell/facet/$f.qml /usr/share/vertex/quickshell/facet-write/$f.qml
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

# ---------------------------------------------------------------- Vertex Write (1.6.0)
# KDE's file window for Open / Save as / Insert picture (usually already there).
dnf5 -y install --skip-unavailable kdialog || true
command -v kdialog >/dev/null || echo "facet: kdialog not available; Vertex Write's Open window needs it"

# ---------------------------------------------------------------- BandBox (2.0.0)
# Greg's backing-band app runs on Electron. The runtime and the instrument sounds
# are downloaded from pinned versions and checked against their SHA-256 first;
# a mismatch stops the build rather than shipping something unexpected.
ELECTRON_V=45.8.2
ELECTRON_SHA=fac4e412c83c71d4fe78c098aba46486db84e76e7511bce28dfe914ee2c737a3
command -v unzip >/dev/null || dnf5 -y install unzip
curl -fsSL --retry 3 -o /tmp/electron.zip \
    "https://github.com/electron/electron/releases/download/v${ELECTRON_V}/electron-v${ELECTRON_V}-linux-x64.zip"
echo "${ELECTRON_SHA}  /tmp/electron.zip" | sha256sum -c -
rm -rf /usr/lib/vertex/electron
mkdir -p /usr/lib/vertex/electron
unzip -q /tmp/electron.zip -d /usr/lib/vertex/electron
rm -f /tmp/electron.zip
find /usr/lib/vertex/electron/locales -type f ! -name 'en-US.pak' -delete
# Chromium's sandbox helper must be owned by root with the setuid bit to work.
chown root:root /usr/lib/vertex/electron/chrome-sandbox
chmod 4755 /usr/lib/vertex/electron/chrome-sandbox
python3 -I "$CTX/build_files/fetch-bandbox-sounds.py" "$CTX/build_files/bandbox-sounds.txt" /usr/share/vertex/bandbox/app
# .bbox songs: register the file type so they open in BandBox and show their icon.
update-mime-database /usr/share/mime

# ---------------------------------------------------------------- clip recorder (1.4.0)
# GPU Screen Recorder (NVENC on Nvidia) for Alt+F10 clips. If the package isn't in
# the repos today, facet-clips installs the Flatpak the first time clips are switched on.
dnf5 -y install gpu-screen-recorder || echo "facet: gpu-screen-recorder package not available; Flatpak on demand"

# ---------------------------------------------------------------- Needs Windows check (1.4.0)
aw=-; [ -s "$CTX/build_files/awacy-games.json" ] && aw="$CTX/build_files/awacy-games.json"
python3 -I "$CTX/build_files/make-anticheat-list.py" "$aw" /usr/share/facet/anticheat-builtin.json /usr/share/facet/anticheat.json

# ---------------------------------------------------------------- updates without a restart (1.8.0)
# List every file Vertex owns, and what the rest of the system was built with, so
# a later update can tell whether it only changes Vertex's own files (then it is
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
for name in sorted(os.listdir(bf)):
    if name == "awacy-games.json":
        continue
    h.update(name.encode() + b"\0" + open(os.path.join(bf, name), "rb").read())
cf = os.path.join(ctx, "Containerfile")
if os.path.exists(cf):
    h.update(b"Containerfile\0" + open(cf, "rb").read())
qs = subprocess.run(["rpm", "-q", "--qf", "%{NEVRA}", "quickshell"], capture_output=True, text=True).stdout.strip()
with open("/usr/share/facet/live-env", "w") as f:
    f.write("recipe=%s\nquickshell=%s\n" % (h.hexdigest(), qs or "unknown"))
print("facet: %d Vertex files listed for live updates" % len(owned))
PY

# ---------------------------------------------------------------- sanity checks
test -f /usr/share/vertex/quickshell/facet/shell.qml
test ! -e /etc/xdg/quickshell/facet
test -s /usr/share/facet/live-files && grep -q "^recipe=" /usr/share/facet/live-env
test -f /usr/share/vertex/quickshell/facet-media/Theme.qml
test -f /usr/share/vertex/quickshell/facet-mail/Theme.qml
test -f /usr/share/vertex/quickshell/facet-write/FButton.qml
test -x /usr/lib/vertex/electron/electron && test -u /usr/lib/vertex/electron/chrome-sandbox
test -f /usr/share/vertex/bandbox/main.js && test -s /usr/share/vertex/bandbox/app/sf/acoustic_bass-mp3.js && test -s /usr/share/vertex/bandbox/app/drums/lm2/kick.ogg
python3 -m py_compile /usr/bin/facet-media /usr/bin/facet-anticheat /usr/bin/facet-drives /usr/bin/facet-phone \
    /usr/bin/facet-weather /usr/libexec/facet/write.py
test -x /usr/bin/facet-net
python3 -m py_compile /usr/bin/facet-net /usr/bin/facet-display /usr/bin/facet-security /usr/libexec/facet/redact.py
for s in /usr/bin/facet-chrome /usr/bin/facet-open /usr/bin/facet-power /usr/bin/facet-session \
         /usr/bin/facet-plasma-panel /usr/bin/facet-reboot-windows /usr/bin/facet-game /usr/bin/facet-scan /usr/bin/facet-lock-at-login \
         /usr/bin/facet-update /usr/bin/facet-report /usr/bin/facet-wallpaper /usr/bin/facet-mouse /usr/bin/facet-taskbar /usr/bin/facet-settings /usr/bin/facet-photos /usr/bin/facet-player /usr/bin/facet-files-look /usr/bin/facet-mail /usr/bin/facet-write /usr/bin/facet-bandbox /usr/bin/facet-clips /usr/bin/facet-overlay /usr/libexec/facet/*; do
    [ -f "$s" ] || continue
    case "$s" in *.py) continue ;; esac
    bash -n "$s"
done
rm -rf /usr/bin/__pycache__ /usr/libexec/facet/__pycache__
