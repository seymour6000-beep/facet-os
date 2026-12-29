#!/usr/bin/env bash
# Prints (as a tar) the small loose settings and scripts that Bazzite adds outside any package.
cd /
{ for f in usr/lib/bootc usr/lib/dracut/dracut.conf.d usr/lib/modprobe.d usr/lib/udev/rules.d usr/lib/sysctl.d usr/lib/systemd usr/lib/tmpfiles.d usr/lib/sysusers.d usr/lib/tuned etc/profile.d etc/security etc/systemd etc/skel etc/xdg etc/default etc/geoclue etc/modprobe.d etc/distrobox etc/nvidia-container-runtime etc/pam.d etc/sudoers.d etc/NetworkManager etc/bluetooth etc/firewalld usr/share/wireplumber usr/share/polkit-1 usr/libexec usr/bin usr/share/applications usr/lib/environment.d usr/share/glib-2.0/schemas usr/share/vulkan etc/vulkan usr/share/pipewire etc/polkit-1 usr/lib/NetworkManager usr/etc usr/lib/ostree usr/lib/repart.d usr/lib/bootupd; do find "$f" -type f -size -60k 2>/dev/null; done; } | sort -u > /tmp/c
rpm -qal | sed 's#^/##' | sort -u > /tmp/o
comm -23 /tmp/c /tmp/o | grep -vE 'facet|vertex|/just|__pycache__' > /tmp/l
# changed package settings too
rpm -qac | sed 's#^/##' | sort -u | while read -r f; do [ -f "$f" ] || continue; rpm -Vf --nomtime --nouser --nogroup --nomode --nodeps "/$f" 2>/dev/null | grep -E "^..5.* /$f\$" >/dev/null && echo "$f"; done | sort -u | tee /tmp/changed | sed 's/^/CHANGED /' >&2
cat /tmp/changed >> /tmp/l
grep -vE '^etc/(shadow|gshadow|passwd|group)' /tmp/l | tar --ignore-failed-read -czf - -T -
