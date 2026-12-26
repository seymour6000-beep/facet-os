#!/usr/bin/env bash
# Turns a finished Vertex image (built on standard Bazzite) into the slim one for the first
# Surface Go: 10 inch screen, 4 GB of memory, 64 GB of storage, no gaming parts.
# "rpm -e" is used on purpose: it refuses to remove anything another program still needs.
set -euo pipefail
echo "== before"; du -xsm /usr
mkdir -p /usr/share/vertex && touch /usr/share/vertex/slim

GONE="steam lutris ScopeBuddy kasumi-unicode gdb default-fonts-cjk-serif default-fonts-cjk-mono python3-boto3 python3-s3transfer umu-launcher umu-wrapper waydroid waydroid-selinux steamdeck-kde-presets-desktop vkBasalt
mangohud terra-mangohud gamescope terra-gamescope terra-gamescope-libs gamescope-libs scx-scheds scx-tools
rocm-opencl rocm-clinfo rocm-smi rocm-runtime rocm-comgr rocm-filesystem
openrazer kmod-openrazer openrazer-daemon input-remapper cosign tailscale stress-ng edk2-ovmf qemu-user-static-aarch64
plasma-workspace-wallpapers f45-backgrounds-base oxygen-cursor-themes oxygen-icon-theme plasma-oxygen
nvidia-gpu-firmware amd-gpu-firmware amd-ucode-firmware ath11k-firmware ath12k-firmware
libertas-firmware nxpwireless-firmware tiwilink-firmware qcom-wwan-firmware iwlegacy-firmware iwlwifi-dvm-firmware
iwlwifi-mvm-firmware iwlwifi-mld-firmware brcmfmac-firmware
akonadi-server akonadi-server-mysql mariadb-server mariadb-backup mariadb mariadb-server-utils mariadb-gssapi-server mariadb-cracklib-password-check mariadb-errmsg mariadb-common
kernel-devel-matched kernel-devel gcc gcc-c++ cpp gdb-headless gdb-minimal gum fish git-core-doc docbook-style-xsl kf6-kio-doc tesseract-devel
speech-dispatcher-utils flite anthy-unicode ibus-anthy ibus-anthy-python ibus-libpinyin libpinyin libpinyin-data ibus-hangul ibus-chewing
google-noto-serif-cjk-vf-fonts google-noto-sans-mono-cjk-vf-fonts google-noto-serif-fonts lato-fonts lpcnetfreedv onnxruntime
python3-botocore awscli2 bpftune cardwire cardwire-gui"
# What was only there for Steam's 32-bit games goes with it.
GONE="$GONE $(rpm -qa --qf '%{NAME}.%{ARCH}\n' | grep '\.i686$' | tr '\n' ' ')"

# Take away as much of that as can go together: whatever something else still needs stays.
cat > /tmp/plan.py <<'PY'
import re, subprocess, sys
def rpm(*a): return subprocess.run(["rpm", *a], capture_output=True, text=True)
names = [l.split() for l in rpm("-qa", "--qf", "%{NAME}.%{ARCH} %{NAME} %{NEVRA}\\n").stdout.splitlines()]
want = {na for na, n, _ in names if n in sys.argv[1:] or na in sys.argv[1:]}
kept = {}
for _ in range(300):
    r = rpm("-e", "--test", *sorted(want))
    if r.returncode == 0:
        break
    hit = False
    for cap, who in sorted(set(re.findall(r"^\s*(.+?) is needed by \(installed\) (\S+)$", r.stderr, re.M))):
        for c in (cap, cap.split(" ")[0]):
            prov = set(rpm("-q", "--qf", "%{NAME}.%{ARCH}\\n", "--whatprovides", c).stdout.split()) & want
            if prov:
                break
        for p in prov:
            want.discard(p); kept.setdefault(p, who); hit = True
    if not hit:
        sys.exit("can't work out what to keep:\n" + r.stderr[:3000])
else:
    sys.exit("gave up")
print("\n".join(sorted(want)))
for p, w in sorted(kept.items()):
    print("  stays: %s (for %s)" % (p, w), file=sys.stderr)
PY
# shellcheck disable=SC2086
python3 -I /tmp/plan.py $GONE > /tmp/gone.txt
echo "removing $(wc -l < /tmp/gone.txt) packages"
xargs rpm -e < /tmp/gone.txt 2>&1 | grep -v "^warning" || true
for p in steam lutris waydroid; do ! rpm -q "$p" >/dev/null 2>&1 || { echo "still here: $p"; exit 1; }; done

# Bazzite opens Steam at the first sign-in, with a "please wait" window; there's no Steam here.
grep -rIlE "Steam is opening|bazzite-steam" /usr/bin /usr/libexec /etc /usr/share/applications /usr/lib/systemd 2>/dev/null | sort > /tmp/steamy.txt || true
echo "about starting Steam:"; cat /tmp/steamy.txt
find /etc/skel/.config/autostart /etc/xdg/autostart -name '*team*.desktop' -print -delete 2>/dev/null || true
grep -E '^(/usr/bin/bazzite-steam|/etc/(skel/.config|xdg)/autostart/|/usr/share/applications/)' /tmp/steamy.txt | xargs -r rm -vf
echo "what starts by itself:"; ls /etc/skel/.config/autostart /etc/xdg/autostart 2>/dev/null || true

# Languages: English and French stay.
[ -e /usr/share/locale ] && find /usr/share/locale -mindepth 1 -maxdepth 1 -type d ! -name 'en*' ! -name 'fr*' ! -name 'C*' -exec rm -rf {} +
if rpm -q glibc-all-langpacks >/dev/null 2>&1; then
    dnf5 -y install --setopt=install_weak_deps=False glibc-langpack-en glibc-langpack-fr
    rpm -e glibc-all-langpacks || echo "all languages stay"
fi
rm -rf /usr/share/doc/* /usr/src/kernels/* /usr/share/help/*
dnf5 clean all >/dev/null 2>&1 || true
rm -rf /var/cache/* /var/log/* /tmp/* 2>/dev/null || true

# In a 10 inch tablet these only cost memory and battery.
for s in tailscaled.service input-remapper.service scx.service scx_loader.service bpftune.service libvirtd.service waydroid-container.service; do
    systemctl disable "$s" >/dev/null 2>&1 || true
done
systemctl --global disable facet-anticheat.service >/dev/null 2>&1 || true

# It must still be a whole Vertex.
for c in niri qs greetd vertex-core plasmashell dolphin pipewire wireplumber nmcli bluetoothctl flatpak bootc brightnessctl monitor-sensor \
         swayidle wl-copy grim playerctl fwupdmgr podman python3 xwayland-satellite fluidsynth; do
    command -v "$c" >/dev/null || { echo "MISSING after slimming: $c"; exit 1; }
done
for f in /usr/libexec/vertex-osk /usr/lib64/qt6/plugins/generic/vertextouch.so /usr/libexec/vertex-browser-host /usr/lib64/dri/iris_dri.so; do
    [ -e "$f" ] || { echo "MISSING after slimming: $f"; exit 1; }
done
python3 -c 'import evdev, dbus, gi'
ldd /usr/libexec/vertex-browser-host /usr/bin/niri /usr/bin/qs | grep "not found" && exit 1
ls /usr/lib/firmware/ath10k/QCA6174 && ls /usr/lib/firmware/i915 | grep -c kbl
rpm -q kernel-core
echo "== after"; du -xsm /usr; rpm -qa --qf "%{SIZE} %{NAME}\n" | sort -rn | awk 'NR <= 60 {printf "%d %s  ", $1/1048576, $2}'; echo
