#!/usr/bin/env bash
# Turns plain Fedora into the base Alloy is built on (see Containerfile).
set -euxo pipefail
CTX=/ctx; F="$(rpm -E %fedora)"
get() { curl -fsSL --retry 5 --retry-all-errors --max-time 300 "$@"; }

# ---------------------------------------------------------------- folders, as on every Alloy PC
# /opt and /usr/local live in /var, or what's there now would vanish on an existing PC.
for p in "opt:var/opt:/opt" "local:../var/usrlocal:/usr/local"; do
    IFS=: read -r _ to at <<< "$p"
    [ -L "$at" ] || { rm -rf "$at"; ln -s "$to" "$at"; }
done
mkdir -p /var/roothome /var/opt /var/usrlocal /var/tmp && chmod 1777 /var/tmp

# ---------------------------------------------------------------- where software comes from
dnf5 -y install dnf5-plugins rsync jq
# Fedora's desktop edition: its list of what starts by itself on a desktop PC
dnf5 -y install --allowerasing fedora-release-kinoite fedora-release-identity-kinoite redhat-systemd-presets-desktop redhat-systemd-presets-desktop-atomic
dnf5 config-manager setopt keepcache=0 install_weak_deps=False skip_if_unavailable=False
dnf5 config-manager setopt fedora-cisco-openh264.enabled=0 || true
dnf5 -y install --nogpgcheck --repofrompath "terra,https://repos.fyralabs.com/terra$F" terra-release terra-release-extras terra-release-mesa
# Terra keeps its keys in /usr/share/pki now, while its own list still looks in /etc:
# link the ones that are missing there, so every package is still checked.
mkdir -p /etc/pki/rpm-gpg
for k in /usr/share/pki/rpm-gpg/RPM-GPG-KEY-terra*; do
    [ -e "$k" ] || continue
    [ -e "/etc/pki/rpm-gpg/${k##*/}" ] || ln -s "$k" "/etc/pki/rpm-gpg/${k##*/}"
done
# (only these packages may come from the community builds, never a whole system part)
ONLY="bazaar,bees,ds-inhibit,egl-wayland2,oversteer-udev,ublue-os-media-automount-udev,ublue-os-selinux-workarounds,uupd,nerd-fonts"
for c in ublue-os/packages ublue-os/bazzite ublue-os/staging che/nerd-fonts; do
    dnf5 -y copr enable "$c"
    dnf5 config-manager setopt "copr:copr.fedorainfracloud.org:${c/\//:}.priority=98" "copr:copr.fedorainfracloud.org:${c/\//:}.includepkgs=$ONLY"
done
get https://negativo17.org/repos/fedora-multimedia.repo -o /etc/yum.repos.d/negativo17-fedora-multimedia.repo
get https://pkgs.tailscale.com/stable/fedora/tailscale.repo -o /etc/yum.repos.d/tailscale.repo
dnf5 config-manager setopt fedora-multimedia.enabled=1 fedora-multimedia.priority=4 terra.enabled=1 terra-extras.enabled=1 terra-mesa.enabled=1
dnf5 config-manager setopt "*terra*.priority=1" "*terra*.excludepkgs=nerd-fonts,libwacom-surface-data,terra-upower*,uresourced-dmemcg,t3code*"
dnf5 config-manager setopt "fedora-multimedia.excludepkgs=mesa-*,*xone*,gstreamer1-plugins-*" "fedora.excludepkgs=mesa-dri-drivers,mesa-filesystem,mesa-libEGL,mesa-libGL,mesa-libgbm,mesa-vulkan-drivers,mesa-va-drivers,steam,noopenh264" "updates.excludepkgs=mesa-dri-drivers,mesa-filesystem,mesa-libEGL,mesa-libGL,mesa-libgbm,mesa-vulkan-drivers,mesa-va-drivers,steam,noopenh264" "updates-archive.enabled=0"
dnf5 repolist

# ---------------------------------------------------------------- kernel and its drivers
cd /usr/lib/kernel/install.d
for i in 05-rpmostree.install 50-dracut.install; do [ -e $i ] && mv $i $i.off; printf '#!/bin/sh\nexit 0\n' > $i; chmod +x $i; done
for p in $(rpm -qa --qf '%{NAME}\n' | grep -E '^kernel(-core|-modules.*|-tools.*|-devel.*|-uki.*)?$'); do rpm --erase --nodeps "$p"; done
rm -rf /usr/lib/modules
dnf5 -y install /run/akmods/kernel-rpms/kernel-{[0-9]*,core-*,modules-*,devel-*}.rpm
kmods() {   # like Bazzite's installer: the drivers and their settings, no compiling on the PC
    dnf5 -y install --allowerasing "$@"
}
A=/run/akmods/rpms X=/run/akmods-extra/rpms
shopt -s nullglob
want_a=(); for n in openrazer v4l2loopback xone zenergy nct6687d wl; do want_a+=($A/common/*$n*.rpm $A/kmods/*$n*.rpm); done
want_x=(); for n in gcadapter evdi kvmfr new-lg4ff hid-tmff2 t150-driver ryzen_smu sc0710 vhba trueforce hori; do want_x+=($X/extra/*$n*.rpm $X/kmods/*$n*.rpm); done
printf '%s\n' "${want_a[@]}" "${want_x[@]}" | sort -u > /tmp/kmods.txt; cat /tmp/kmods.txt
shopt -u nullglob
# the key the drivers are signed with (the one enrolled for Secure Boot)
dnf5 -y install $A/ublue-os/ublue-os-akmods-addons-*.rpm
dnf5 config-manager setopt "copr:copr.fedorainfracloud.org:ublue-os:akmods.enabled=0" || true
kmods $(cat /tmp/kmods.txt)
for i in 05-rpmostree.install 50-dracut.install; do rm -f $i; [ -e $i.off ] && mv $i.off $i; done
cd /

# ---------------------------------------------------------------- the rest of the system
# Files first where packages look at them (presets, accounts), then the packages.
grep -vE '^#|^$' $CTX/packages.txt > /tmp/pk
dnf5 -y install --allowerasing --skip-unavailable $(cat /tmp/pk)
grep -vE '^#|^$' $CTX/packages-32bit.txt | sed 's/$/.i686/' > /tmp/pk32
dnf5 -y install --allowerasing --skip-unavailable $(cat /tmp/pk32) terra-gamescope-libs.x86_64
dnf5 -y remove pipewire-config-raop firefox firefox-langpacks htop fedora-flathub-remote fedora-third-party gamemode plasma-discover-rpm-ostree 2>/dev/null || true

# Fedora's bare image is meant for servers: drop what a gaming PC has no use for.
gone=(); for p in 'qemu-user-static*' NetworkManager-cloud-setup WALinuxAgent-udev cloud-utils-growpart kdump-utils kexec-tools makedumpfile stalld irqbalance 'clevis*' 'console-login-helper-messages*' iptables-services sssd-ad sssd-ipa sssd-ldap sssd-krb5 adcli; do
    gone+=($(rpm -qa --qf '%{NAME}\n' "$p" | grep -vE '^qemu-user-static(-aarch64)?$')); done
dnf5 -y remove --no-autoremove "${gone[@]}"
for p in "${gone[@]}"; do ! rpm -q "$p"; done
grep -rlE 'clevis|kdump' /usr/lib/dracut/dracut.conf.d /etc/dracut.conf.d | while read -r f; do echo "== $f"; cat "$f"; sed -i -E 's/\b(clevis[a-z0-9-]*|kdump[a-z0-9-]*)\b//g' "$f"; echo "->"; cat "$f"; done
# (what is it that T3 Code would have been fetched for?)
dnf5 -q repoquery --setopt='*.excludepkgs=' --provides t3code 2>/dev/null | sort -u | head -40 || true
# nothing Alloy asked for may have gone with them
for p in $(cat /tmp/pk); do rpm -q --whatprovides "$p" >/dev/null || { echo "gone or never there: $p"; }; done

# ---------------------------------------------------------------- Nvidia
N=/run/akmods-nvidia/rpms
# shellcheck disable=SC1091
. $N/kmods/nvidia-vars
dnf5 -y install $N/ublue-os/ublue-os-nvidia-addons-*.rpm
dnf5 config-manager setopt "fedora-nvidia*.enabled=1" nvidia-container-toolkit.enabled=1 fedora-multimedia.enabled=0
dnf5 -y install --allowerasing $N/nvidia/*.rpm $N/kmods/kmod-nvidia-*.rpm nvidia-container-toolkit libva-nvidia-driver
dnf5 config-manager setopt "fedora-nvidia*.enabled=0" nvidia-container-toolkit.enabled=0 fedora-multimedia.enabled=1
[ "$(rpm -q --qf '%{VERSION}' kmod-nvidia)" = "$(rpm -q --qf '%{VERSION}' nvidia-driver)" ]
dnf5 -y remove nvidia-gpu-firmware || true
rm -f /usr/share/vulkan/icd.d/nouveau_icd.*.json
ln -sf libnvidia-ml.so.1 /usr/lib64/libnvidia-ml.so
semodule --verbose --install /usr/share/selinux/packages/nvidia-container.pp || true
# The driver must load at the very start (or a desktop PC gets a black screen), and the
# processor's own graphics before it (or browsers can't use hardware acceleration).
sed -i 's@omit_drivers@force_drivers@g; s@ nvidia @ i915 amdgpu nvidia @g; s/ nvidia_peermem\b//' /usr/lib/dracut/dracut.conf.d/99-nvidia.conf
cat /usr/lib/dracut/dracut.conf.d/99-nvidia.conf
grep -q 'force_drivers.*i915 amdgpu nvidia ' /usr/lib/dracut/dracut.conf.d/99-nvidia.conf
[ -f /etc/modprobe.d/nvidia-modeset.conf ] && cp /etc/modprobe.d/nvidia-modeset.conf /usr/lib/modprobe.d/nvidia-modeset.conf
rm -f /etc/modprobe.d/nvidia-modeset.conf

# ---------------------------------------------------------------- things that aren't packages
# Xbox wireless dongle: Microsoft's own firmware, checked against known sums by xone's script.
get https://raw.githubusercontent.com/dlundqvist/xone/master/install/firmware.sh -o /tmp/xone-fw.sh
command -v bsdtar >/dev/null || dnf5 -y install bsdtar
( cd /tmp && bash /tmp/xone-fw.sh --skip-disclaimer )
ls /usr/lib/firmware/xone_dongle_{02e6,02f9,02fe,091e}.bin
ln -sf xone_dongle_02fe.bin /usr/lib/firmware/xow_dongle.bin
ln -sf xone_dongle_02e6.bin /usr/lib/firmware/xow_dongle_045e_02e6.bin
# Steam's controller-as-mouse on Wayland
mkdir -p /usr/lib/extest /usr/lib64/extest
get https://github.com/ublue-os/extest/releases/latest/download/libextest.so -o /usr/lib/extest/libextest.so
get https://github.com/ublue-os/extest/releases/latest/download/libextest64.so -o /usr/lib64/extest/libextest.so
get https://raw.githubusercontent.com/Winetricks/winetricks/b76e1ee79ac57d7aceb384f74518fc423265810c/src/winetricks -o /usr/bin/winetricks
chmod 0755 /usr/bin/winetricks
mkdir -p /etc/flatpak/remotes.d
get https://dl.flathub.org/repo/flathub.flatpakrepo -o /etc/flatpak/remotes.d/flathub.flatpakrepo

# ---------------------------------------------------------------- Alloy's settings
cp -a $CTX/files/. /
chown -R root:root /usr/bin/alloy-steam /usr/bin/alloy-steam-bpm /usr/libexec/alloy-base
# The names people's own shortcuts and start-up entries already use.
ln -sf alloy-steam /usr/bin/bazzite-steam
ln -sf alloy-steam-bpm /usr/bin/bazzite-steam-bpm
for p in balanced balanced-battery powersave powersave-battery throughput-performance; do ln -sfn $p-alloy /usr/lib/tuned/profiles/$p-bazzite; done
sed -i -e 's/power-saver=powersave$/power-saver=powersave-alloy/' -e 's/balanced=balanced$/balanced=balanced-alloy/' \
    -e 's/performance=throughput-performance$/performance=throughput-performance-alloy/' \
    -e 's/balanced=balanced-battery$/balanced=balanced-battery-alloy\npower-saver=powersave-battery-alloy/' /etc/tuned/ppd.conf
grep -c -- '-alloy' /etc/tuned/ppd.conf | grep -qx 5
sed -i -e 's@/usr/bin/steam@/usr/bin/alloy-steam@g' -e 's@Exec=steam steam://open/bigpicture@Exec=/usr/bin/alloy-steam-bpm@' /usr/share/applications/steam.desktop
mkdir -p /etc/skel/.config/autostart
cp /usr/share/applications/steam.desktop /etc/skel/.config/autostart/steam.desktop
sed -i 's@/usr/bin/alloy-steam %U@/usr/bin/alloy-steam -silent %U@' /etc/skel/.config/autostart/steam.desktop
grep -q 'alloy-steam -silent' /etc/skel/.config/autostart/steam.desktop
for a in nvtop btop yad-icon-browser; do [ -f /usr/share/applications/$a.desktop ] && desktop-file-edit --set-key=Hidden --set-value=true /usr/share/applications/$a.desktop; done
desktop-file-edit --set-key=NoDisplay --set-value=true --set-key=Hidden --set-value=true /usr/share/applications/org.kde.foreground-booster.desktop
rm -f /usr/share/applications/com.microsoft.edit.desktop /etc/profile.d/toolbox.sh /usr/lib/systemd/system/service.d/50-keep-warm.conf
# whose updates to accept: Alloy's build adds its own address to this
[ -s /etc/containers/policy.json ] || printf '%s\n' '{"default": [{"type": "reject"}], "transports": {"docker": {"": [{"type": "insecureAcceptAnything"}]}, "docker-daemon": {"": [{"type": "insecureAcceptAnything"}]}, "containers-storage": {"": [{"type": "insecureAcceptAnything"}]}, "dir": {"": [{"type": "insecureAcceptAnything"}]}, "oci": {"": [{"type": "insecureAcceptAnything"}]}, "oci-archive": {"": [{"type": "insecureAcceptAnything"}]}, "docker-archive": {"": [{"type": "insecureAcceptAnything"}]}, "tarball": {"": [{"type": "insecureAcceptAnything"}]}}}' > /etc/containers/policy.json
jq -e .default /etc/containers/policy.json
sed -i 's/#UserspaceHID.*/UserspaceHID=true/' /etc/bluetooth/input.conf; grep -q '^UserspaceHID=true' /etc/bluetooth/input.conf
sed -i 's|grub_probe\} --target=device /`|grub_probe} --target=device /sysroot`|g' /usr/bin/grub2-mkconfig || true
cp -P /usr/lib/libdrm.so.2 /usr/lib/libdrm.so; cp -P /usr/lib64/libdrm.so.2 /usr/lib64/libdrm.so
[ -e /usr/bin/pulseaudio ] || ln -s /usr/bin/true /usr/bin/pulseaudio
sed -i 's/^#\?AutomaticUpdatePolicy=.*/AutomaticUpdatePolicy=none/' /etc/rpm-ostreed.conf
echo 'EDITOR=/usr/bin/msedit' >> /etc/environment
printf 'alias open="xdg-open &>/dev/null"\n' > /etc/profile.d/open.sh
printf 'export SUDO_ASKPASS=/usr/bin/ksshaskpass\n' > /etc/profile.d/askpass.sh
[ -f /usr/lib/systemd/system/flatpak-add-flathub-repos.service ] && mv -f /usr/lib/systemd/system/flatpak-add-flathub-repos.service /usr/lib/systemd/system/flatpak-add-fedora-repos.service
semodule -i /usr/share/selinux/packages/ublue_os_composefs_execmem.pp || true
# permissions games and phones need
setsebool -P -N virt_use_nfs=1 virt_sandbox_use_all_caps=1 selinuxuser_execmod=1 || true
sed -i 's/^#\?GREENBOOT_MAX_BOOT_ATTEMPTS=.*/GREENBOOT_MAX_BOOT_ATTEMPTS=3/; s/^DISABLED_HEALTHCHECKS=.*/DISABLED_HEALTHCHECKS=("01_repository_dns_check.sh" "01_update_platforms_check.sh")/' /etc/greenboot/greenboot.conf || true
authselect current || true

# ---------------------------------------------------------------- what starts by itself
# Fedora's bare image strips the helper that marks a start-up as good; put it back.
dnf5 -y reinstall grub2-tools grub2-common
test -f /usr/lib/systemd/user/grub-boot-success.timer
ln -sf /dev/null /etc/NetworkManager/dispatcher.d/04-iscsi
systemctl mask iscsi systemd-remount-fs.service fedora-atomic-desktop-appstream-cache-refresh.service
grep -vE '^#|^$' $CTX/services.txt | while read -r what unit; do
    case "$what" in
        on) systemctl enable "$unit" || echo "$unit" >> /tmp/no-service ;;
        off) systemctl disable "$unit" 2>/dev/null || true ;;
        useroff) systemctl --global disable "$unit" 2>/dev/null || true ;;
        user) systemctl --global enable "$unit" || echo "$unit (user)" >> /tmp/no-service ;;
    esac
done
[ ! -s /tmp/no-service ] || { echo "MISSING services:"; cat /tmp/no-service; touch /usr/share/alloy-base-incomplete; }
systemctl set-default graphical.target

# ---------------------------------------------------------------- name
# shellcheck disable=SC1091
. /usr/lib/os-release
cat > /usr/lib/os-release <<EOF
NAME="Alloy OS"
VERSION="$VERSION_ID"
RELEASE_TYPE=stable
ID=alloy
ID_LIKE="fedora"
VERSION_ID=$VERSION_ID
PRETTY_NAME="Alloy OS"
ANSI_COLOR="0;38;2;150;160;170"
LOGO=fedora-logo-icon
CPE_NAME="cpe:/o:alloy:alloy:$VERSION_ID"
DEFAULT_HOSTNAME="alloy"
HOME_URL="https://github.com/seymour6000-beep/facet-os"
SUPPORT_URL="https://github.com/seymour6000-beep/facet-os/issues"
BUG_REPORT_URL="https://github.com/seymour6000-beep/facet-os/issues"
SUPPORT_END=${SUPPORT_END:-2027-12-08}
VARIANT="KDE"
VARIANT_ID=alloy-nvidia-open
EOF
echo "Alloy OS release $VERSION_ID" > /etc/system-release
# start-up files stay in the "fedora" folder of the boot partition, whatever the name
[ -f /usr/sbin/grub2-switch-to-blscfg ] && sed -i 's/^EFIDIR=.*/EFIDIR="fedora"/' /usr/sbin/grub2-switch-to-blscfg

# ---------------------------------------------------------------- accounts
# System accounts belong in /usr/lib, or a PC that updates to this image never gets them.
move() { # etc-file lib-file shadow keep reset
    out="$(grep -vE "^($4):" "$1" || true)"; [ -n "$out" ] || return 0
    printf '%s\n' "$out" | while IFS= read -r l; do grep -q "^${l%%:*}:" "$2" || printf '%s\n' "$l" >> "$2"; done
    printf "$5" > "$1"
    printf '%s\n' "$out" | cut -d: -f1 | while read -r n; do [ -f "$3" ] && sed -i "/^$n:/d" "$3"; done
}
move /etc/passwd /usr/lib/passwd /etc/shadow root 'root:x:0:0:root:/root:/bin/bash\n'
move /etc/group /usr/lib/group /etc/gshadow 'root|wheel' 'root:x:0:\nwheel:x:10:\n'
python3 -I $CTX/accounts.py $CTX/accounts.txt /usr/lib/passwd /usr/lib/group
# Alloy's own build adds more accounts (sign-in screen, virus scanner) and runs this again.
install -Dm644 $CTX/accounts.py /usr/libexec/alloy-base/accounts.py
install -Dm644 $CTX/accounts.txt /usr/libexec/alloy-base/accounts.txt

# ---------------------------------------------------------------- start-up image
sed -i 's/^DeviceTimeout=.*/DeviceTimeout=15/' /usr/share/plymouth/plymouthd.defaults || true
KVER="$(ls /usr/lib/modules)"; [ "$KVER" = "$KERNEL.x86_64" ]
depmod -a "$KVER"
DRACUT_NO_XATTR=1 dracut --no-hostonly --kver "$KVER" --reproducible --add "ostree fido2" -f "/usr/lib/modules/$KVER/initramfs.img"
chmod 0600 "/usr/lib/modules/$KVER/initramfs.img"

# ---------------------------------------------------------------- tidy up
for r in /etc/yum.repos.d/*.repo; do case "$r" in */fedora.repo|*/fedora-updates.repo) ;; *) sed -i 's/^enabled=1/enabled=0/' "$r" ;; esac; done
rm -f /etc/dnf/repos.override.d/99-config_manager.repo
# (Alloy's own build adds packages later: it must never swap these)
dnf5 config-manager setopt "fedora.excludepkgs=mesa-dri-drivers,mesa-filesystem,mesa-libEGL,mesa-libGL,mesa-libgbm,mesa-vulkan-drivers,mesa-va-drivers,steam,noopenh264" "updates.excludepkgs=mesa-dri-drivers,mesa-filesystem,mesa-libEGL,mesa-libGL,mesa-libgbm,mesa-vulkan-drivers,mesa-va-drivers,steam,noopenh264" "updates-archive.excludepkgs=mesa-dri-drivers,mesa-filesystem,mesa-libEGL,mesa-libGL,mesa-libgbm,mesa-vulkan-drivers,mesa-va-drivers,steam,noopenh264"
dnf5 config-manager setopt skip_if_unavailable=1 "*terra*.enabled=0" fedora-cisco-openh264.enabled=0 "fedora-nvidia*.enabled=0" nvidia-container-toolkit.enabled=0
dnf5 repolist
# Folders in /var that packages expect. /var isn't part of an update, so list them for
# start-up to make: without this the power profile helper and others can't start.
rpm -qa --qf '[%{FILEMODES:perms} %{FILEUSERNAME} %{FILEGROUPNAME} %{FILENAMES}\n]' | python3 -I -c '
import sys
seen = {}
for l in sys.stdin:
    p, u, g, f = l.rstrip("\n").split(" ", 3)
    if p[0] != "d" or not f.startswith("/var/") or f in ("/var/tmp", "/var/run", "/var/lock") or f.startswith(("/var/lib/dnf", "/var/lib/rpm", "/var/tmp/", "/var/run/", "/var/lib/selinux")): continue
    b = [p[1:4], p[4:7], p[7:10]]; m = 0
    for x in b: m = m * 8 + (4 if x[0] == "r" else 0) + (2 if x[1] == "w" else 0) + (1 if x[2] in "xst" else 0)
    m += 0o4000 * (p[3] in "sS") + 0o2000 * (p[6] in "sS") + 0o1000 * (p[9] in "tT")
    seen[f] = "d %s %04o %s %s - -" % (f.replace(" ", "\\x20"), m, u, g)
print("\n".join(seen[k] for k in sorted(seen)))' > /usr/lib/tmpfiles.d/rpm-ostree-autovar.conf
wc -l /usr/lib/tmpfiles.d/rpm-ostree-autovar.conf; grep -E 'log/tuned|lib/geoclue|lib/bluetooth ' /usr/lib/tmpfiles.d/rpm-ostree-autovar.conf
grep -q '/var/log/tuned ' /usr/lib/tmpfiles.d/rpm-ostree-autovar.conf
rm -rf /boot/* /boot/.[!.]* /etc/.pwd.lock /etc/{passwd,group,shadow,gshadow,subuid,subgid}- /usr/lib/sysimage/libdnf5/* /run/dnf /run/selinux-policy
if [ -d /usr/etc ]; then find /usr/etc -type f -exec rpm -qf {} + | sort -u; cp -an /usr/etc/. /etc/; rm -rf /usr/etc; fi
find /run -mindepth 1 -maxdepth 1 ! -name 'akmods*' ! -name secrets ! -name .containerenv -exec rm -rf {} + 2>/dev/null || true
find /var -mindepth 1 -maxdepth 1 ! -name cache ! -name log ! -name tmp -exec rm -rf {} +
mkdir -p /var/tmp && chmod 1777 /var/tmp
for f in rpmdb.sqlite rpmdb.sqlite-shm rpmdb.sqlite-wal; do
    [ -f /usr/share/rpm/$f ] && [ -f /usr/lib/sysimage/rpm-ostree-base-db/$f ] && ln -f /usr/share/rpm/$f /usr/lib/sysimage/rpm-ostree-base-db/$f || true
done
