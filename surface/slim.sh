#!/usr/bin/env bash
# Turns a finished Vertex image (built on standard Bazzite) into the slim one for the first
# Surface Go: 10 inch screen, 4 GB of memory, 64 GB of storage, no gaming parts.
# "rpm -e" is used on purpose: it refuses to remove anything another program still needs.
set -euo pipefail
echo "== before"; du -xsm /usr
mkdir -p /usr/share/vertex && touch /usr/share/vertex/slim

GONE="steam lutris umu-launcher umu-wrapper waydroid waydroid-selinux steamdeck-kde-presets-desktop vkBasalt
mangohud terra-mangohud gamescope terra-gamescope terra-gamescope-libs gamescope-libs scx-scheds scx-tools
rocm-opencl rocm-clinfo rocm-smi rocm-runtime rocm-comgr rocm-filesystem
openrazer kmod-openrazer openrazer-daemon input-remapper cosign tailscale stress-ng edk2-ovmf qemu-user-static-aarch64
plasma-workspace-wallpapers f45-backgrounds-base oxygen-cursor-themes oxygen-icon-theme plasma-oxygen
nvidia-gpu-firmware amd-gpu-firmware amd-ucode-firmware ath11k-firmware ath12k-firmware
libertas-firmware nxpwireless-firmware tiwilink-firmware qcom-wwan-firmware iwlegacy-firmware iwlwifi-dvm-firmware
iwlwifi-mvm-firmware iwlwifi-mld-firmware brcmfmac-firmware
akonadi-server akonadi-server-mysql mariadb-server mariadb-backup mariadb mariadb-server-utils mariadb-gssapi-server mariadb-cracklib-password-check mariadb-errmsg mariadb-common
kernel-devel-matched kernel-devel gcc gcc-c++ cpp gdb-headless gdb-minimal glow gum fish git-core-doc docbook-style-xsl kf6-kio-doc tesseract-devel
speech-dispatcher-utils flite anthy-unicode ibus-anthy ibus-anthy-python ibus-libpinyin libpinyin libpinyin-data ibus-hangul ibus-chewing
google-noto-serif-cjk-vf-fonts google-noto-sans-mono-cjk-vf-fonts google-noto-serif-fonts lato-fonts lpcnetfreedv onnxruntime
python3-botocore awscli2 bpftune cardwire cardwire-gui"
# What was only there for Steam's 32-bit games goes with it.
GONE="$GONE $(rpm -qa --qf '%{NAME}.%{ARCH}\n' | grep '\.i686$' | tr '\n' ' ')"

todo=""; for p in $GONE; do rpm -q "$p" >/dev/null 2>&1 && todo="$todo $p"; done
# Several rounds: some can only go once what used them is gone.
for round in 1 2 3 4 5 6; do
    left=""; removed=0
    # shellcheck disable=SC2086
    if [ -n "$todo" ] && rpm -e --test $todo >/dev/null 2>&1; then rpm -e $todo 2>&1 | grep -v "^warning" || true; todo=""; break; fi
    for p in $todo; do
        if rpm -e "$p" >/dev/null 2>&1; then removed=$((removed + 1)); else left="$left $p"; fi
    done
    echo "round $round: removed $removed"; todo="$left"
    [ "$removed" -gt 0 ] || break
done
echo "kept, because something needs them:"; for p in $todo; do echo "  $p <- $(rpm -e --test "$p" 2>&1 | sed -n 's/.*needed by (installed) //p' | sort -u | head -4 | tr '\n' ' ')"; done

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
rpm -qa --qf '%{NAME}\n' | grep -qx kernel-core || rpm -qa --qf '%{NAME}\n' | grep kernel
echo "== after"; du -xsm /usr; rpm -qa --qf "%{SIZE} %{NAME}\n" | sort -rn | head -60 | awk '{printf "%d %s  ", $1/1048576, $2}'; echo
