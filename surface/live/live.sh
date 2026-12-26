#!/usr/bin/env bash
# Makes the slim image start from a USB stick, straight to the desktop. (What a live stick
# needs is the same as in installer/, minus everything that installs.)
set -exuo pipefail
mkdir -p "$(realpath /root)"
mount -o remount,rw /proc/sys || true
dnf -qy versionlock clear || true

# Fedora's own kernel: it's signed, so the Surface starts it with Secure Boot on.
mapfile -t k < <(rpm -qa --qf '%{NAME}\n' | grep -E '^(kernel|kernel-core|kernel-modules.*|kernel-devel.*|kmod-.*)$' | grep -vx kmod-libs | sort -u)
dnf --setopt=protect_running_kernel=False -y remove "${k[@]}"
(cd /usr/lib/modules && rm -rf -- ./*)
dnf -y --repo fedora,updates --setopt=tsflags=noscripts install kernel kernel-core kernel-modules-extra
kernel="$(find /usr/lib/modules -maxdepth 1 -type d -printf '%P\n' | grep .)"
depmod "$kernel"
dnf install -y dracut-live grub2-efi-x64-cdboot
DRACUT_NO_XATTR=1 dracut --force --reproducible --no-hostonly --add "dmsquash-live dmsquash-live-autooverlay" "/usr/lib/modules/${kernel}/initramfs.img" "${kernel}"

echo "Vertex OS try-out" > /etc/facet-live
touch /etc/vertex-try
install -m 0755 /src/vertex-try-user /usr/libexec/facet/vertex-try-user
cat > /usr/lib/systemd/system/vertex-try-user.service <<'U'
[Unit]
Description=The try-out stick's account
After=systemd-tmpfiles-setup.service local-fs.target
Before=greetd.service display-manager.service systemd-user-sessions.service
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/libexec/facet/vertex-try-user
[Install]
WantedBy=multi-user.target
U
systemctl enable vertex-try-user.service
cat >> /etc/greetd/config.toml <<'U'

[initial_session]
command = "/usr/bin/vertex-niri-session"
user = "surface"
U

# Chrome isn't on the stick (it would download into memory): the browser button opens Vertex Browser.
printf '#!/usr/bin/env bash\nfor a in "$@"; do case "$a" in http*|/*) exec vertex-browser "$a" ;; esac; done\nexec vertex-browser\n' > /usr/bin/facet-chrome
chmod 0755 /usr/bin/facet-chrome; command -v vertex-browser

# Nothing that belongs to an installed PC runs from the stick.
for s in rpm-ostree-countme.service bazzite-hardware-setup.service ublue-hardware-setup.service bootloader-update.service \
         brew-upgrade.timer brew-update.timer brew-setup.service rpm-ostreed-automatic.timer uupd.timer ublue-guest-user.service \
         ublue-os-media-automount.service ublue-system-setup.service bazzite-flatpak-manager.service ublue-flatpak-manager.service \
         flatpak-add-fedora-repos.service greenboot-set-rollback-trigger.service greenboot-healthcheck.service check-sb-key.service \
         facet-firstboot.service facet-boot.service facet-update-watch.timer clamav-freshclam.service fwupd-refresh.timer; do
    systemctl disable "$s" >/dev/null 2>&1 || true
done
for s in podman-auto-update.timer facet-scan.timer facet-report.timer facet-anticheat.service facet-mail-check.timer facet-auto-restart.timer \
         bazzite-user-setup.service ublue-user-setup.service; do
    systemctl --global disable "$s" >/dev/null 2>&1 || true
done
rm -rf /usr/lib/clamav /var/lib/clamav/* || true

# What the ISO maker needs
mkdir -p /boot/efi && cp -a /usr/lib/efi/*/*/EFI /boot/efi/
mkdir -p /usr/lib/bootc-image-builder && cp /src/iso.yaml /usr/lib/bootc-image-builder/iso.yaml
cp -v /boot/efi/EFI/fedora/grubx64.efi /boot/efi/EFI/BOOT/fbx64.efi
rm -f /etc/localtime; ln -s ../usr/share/zoneinfo/America/Halifax /etc/localtime
rm -rf /var/tmp; mkdir -m 1777 /var/tmp
cat > /etc/systemd/system/var-tmp.mount <<'U'
[Unit]
Description=Room for temporary files on the stick
[Mount]
What=tmpfs
Where=/var/tmp
Type=tmpfs
Options=size=25%%,nr_inodes=1m
[Install]
WantedBy=local-fs.target
U
systemctl enable var-tmp.mount
dnf clean all
