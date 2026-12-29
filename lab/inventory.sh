#!/usr/bin/env bash
# Runs inside an image: prints everything it is made of, one "KIND|value" per line.
# Only reads. Used to compare Alloy on Bazzite with Alloy on its own base.
set +e
rpm -qa --qf 'RPM|%{NAME}|%{EPOCHNUM}:%{VERSION}-%{RELEASE}|%{ARCH}|%{VENDOR}|%{SIZE}\n' | sort
for s in system global; do
  a=; [ $s = global ] && a=--global
  systemctl $a list-unit-files --no-legend --no-pager 2>/dev/null | awk -v s=$s '{print "UNIT|" s "|" $1 "|" $2}' | sort
done
rpm -qa --qf '[%{=NAME}|%{FILENAMES}\n]' | awk -F'|' '$2 ~ /^\/usr\/(bin|sbin|libexec)\//{print $2"|"$1}' | sed 's#^/usr/sbin/#/usr/bin/#' | sort -u -t'|' -k1,1 > /tmp/own
for d in /usr/bin /usr/sbin/. /usr/libexec; do find $d -maxdepth 2 \( -type f -o -type l \) -perm /111 -printf '%p\n'; done | sed 's#^/usr/sbin/\(\./\)\?#/usr/bin/#' | sort -u | awk -F'|' 'NR==FNR{o[$1]=$2;next}{print "BIN|" $1 "|" (($1 in o)?o[$1]:"UNOWNED")}' /tmp/own -
cat /etc/passwd /usr/lib/passwd 2>/dev/null | awk -F: '{print "USER|" $1 "|" $3 "|" $4}' | sort -u
cat /etc/group /usr/lib/group 2>/dev/null | awk -F: '{print "GROUP|" $1 "|" $3}' | sort -u
for d in /usr/lib/udev/rules.d /etc/udev/rules.d /usr/lib/sysctl.d /etc/sysctl.d /usr/lib/modprobe.d /etc/modprobe.d /usr/lib/modules-load.d /etc/modules-load.d /usr/lib/bootc/kargs.d /usr/lib/tmpfiles.d /usr/lib/sysusers.d /usr/lib/dracut/dracut.conf.d /etc/dracut.conf.d /usr/share/wireplumber /etc/wireplumber /usr/share/pipewire /etc/pipewire /usr/lib/environment.d /etc/environment.d /etc/profile.d /etc/xdg/autostart /usr/lib/systemd/zram-generator.conf /etc/systemd /usr/lib/firewalld /etc/security /etc/pki/akmods /etc/pki/containers /etc/containers /etc/yum.repos.d /usr/share/ublue-os /usr/lib/ostree /etc/skel /etc/polkit-1 /usr/share/polkit-1/rules.d; do
  find "$d" -type f 2>/dev/null
done | sort -u | while read -r f; do o="$(rpm -qf --qf '%{NAME} ' "$f" 2>/dev/null)" || o=UNOWNED; echo "CONF|$f|$o|$(sha256sum < "$f" | cut -c1-12)"; done
for f in /usr/lib/bootc/kargs.d/* /etc/sysctl.d/* /usr/lib/modprobe.d/* /etc/modprobe.d/*  /usr/lib/ostree/* /usr/lib/systemd/zram-generator.conf /usr/lib/os-release /etc/environment /etc/containers/policy.json /etc/default/* /usr/lib/udev/rules.d/*; do
  [ -f "$f" ] && rpm -qf "$f" >/dev/null 2>&1; [ $? = 0 ] || { [ -f "$f" ] && sed "s#^#TEXT|$f|#" "$f"; }
done
for f in /usr/lib/bootc/kargs.d/* /usr/lib/ostree/prepare-root.conf /usr/lib/os-release; do [ -f "$f" ] && sed "s#^#TEXT|$f|#" "$f"; done
k="$(ls /usr/lib/modules | sort -V | tail -1)"; echo "KERNEL|$k"
find /usr/lib/modules/$k -name '*.ko*' -printf 'KMOD|%P\n' | sed -E 's/\.(xz|zst|gz)$//' | sort
m="$(find /usr/lib/modules/$k -name 'nvidia.ko*' | head -1)"; [ -n "$m" ] && modinfo "$m" 2>/dev/null | grep -E '^(version|license|signer|sig_key)' | sed 's/^/NVMOD|/'
modinfo -k "$k" xpad 2>/dev/null | grep -E '^(signer|filename)' | sed 's/^/XPAD|/'
lsinitrd /usr/lib/modules/$k/initramfs.img 2>/dev/null | awk '{print $NF}' | grep -E '\.ko(\.(xz|zst|gz))?$|^usr/(s?bin|lib/systemd)/' | sed -E 's/\.(xz|zst|gz)$//; s/^/INITRD|/' | sort -u
lsinitrd /usr/lib/modules/$k/initramfs.img 2>/dev/null | sed -n '/^dracut modules/,/^=====/p' | grep -vE '=|dracut' | sed 's/^/DRACUT|/'
modprobe -c 2>/dev/null | grep -E '^(blacklist|options|softdep|install) ' | sort -u | sed 's/^/MODCONF|/'
find /usr/share/applications -name '*.desktop' | xargs grep -LE '^(NoDisplay|Hidden)=true' | sed 's#.*/#APP|#' | sort
fc-list : family | sort -u | sed 's/^/FONT|/'
flatpak remotes --system 2>/dev/null | sed 's/^/FLATPAK|/'
find / -xdev \( -path /proc -o -path /sys -o -path /usr/lib/modules -o -path /usr/share/vertex -o -path /usr/share/facet -o -path /usr/libexec/facet -o -path /sysroot -o -path /ostree -o -path /var -o -path /tmp -o -path /usr/share/icons/Facet \) -prune -o -type f -print 2>/dev/null | sort > /tmp/all
rpm -qal | sort -u > /tmp/owned; comm -23 /tmp/all /tmp/owned | grep -vE '__pycache__|/icons/(Halo|Vertex|Alloy)|\.cache$|/wallpapers/|/rpm/|/dnf|/locale/' | sed 's/^/UNOWNED|/'
find /usr /etc -xdev -type l -printf 'LINKS|%p\n' 2>/dev/null | grep -vE '/(share/(icons|doc|licenses|zoneinfo|man)|lib/\.build-id)/' | sort
