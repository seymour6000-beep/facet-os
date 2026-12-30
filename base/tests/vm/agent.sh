#!/usr/bin/env bash
# Runs inside the test PC (see run.sh). Talks to the outside through one port.
export HOME=/root; S=/var/lib/alloy-vmtest; mkdir -p $S
OUT=/dev/virtio-ports/alloy.test
say() { echo "$*" > $OUT; }
U=tester
if [ "$1" = user ]; then
    id $U >/dev/null 2>&1 || { useradd -m -G wheel -c "Test Person" $U && echo "$U:alloytest1" | chpasswd; }
    exit 0
fi
[ -f $S/stage ] || { grep -q '^ID=bazzite' /etc/os-release && echo prep > $S/stage; }
stage="$(cat $S/stage 2>/dev/null || echo first)"
mode="$(cat $S/mode 2>/dev/null)"; [ -n "$mode" ] || { grep -q '^ID=bazzite' /etc/os-release && mode=upgrade || mode=fresh; echo $mode > $S/mode; }
base=new; grep -q '^ID=bazzite' /etc/os-release && base=old
say "BOOT stage=$stage mode=$mode base=$base version=$(cat /usr/share/facet/version) kernel=$(uname -r)"
ok() { say "CHECK ok   [$base] $1${2:+: $2}"; }
bad() { say "CHECK FAIL [$base] $1${2:+: $2}"; }
is() { local n="$1"; shift; local o; if o="$("$@" 2>&1)"; then ok "$n" "$(echo "$o" | tail -1 | cut -c1-160)"; else bad "$n" "$(echo "$o" | tail -3 | tr '\n' ' ' | cut -c1-400)"; fi; }
new_only() { # name file-old current  : things in "current" that the old one didn't have
    grep -vE 'nvidia-cdi-refresh|app-nvidia' "$3" > "$3.x"; mv "$3.x" "$3"; sort -u "$3" -o "$3"; # (those two need a real Nvidia card) [ $base = old ] && cp "$3" "$2"; [ -f "$2" ] || : > "$2"
    local d; d="$(comm -13 "$2" "$3" | tr '\n' ';' | cut -c1-900)"; [ -z "$d" ] && ok "$1" "$(wc -l < "$3") now, none new" || bad "$1" "$d"; }
as() { runuser -u $U -- env XDG_RUNTIME_DIR=/run/user/$(id -u $U) DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u $U)/bus WAYLAND_DISPLAY="$(ls /run/user/$(id -u $U) 2>/dev/null | grep -E '^wayland-[0-9]+$' | head -1)" HOME=/var/home/$U "$@"; }
dep() { bootc status --format=json 2>/dev/null | jq -r '.status | "booted=\(.booted.image.image.image) staged=\(.staged.image.image.image) rollback=\(.rollback.image.image.image) order=\(.spec.bootOrder)"'; }
# (the marks below are for finding out why an update didn't take)
if [ "$stage" = switched ]; then
    say "DEPLOY $(dep)"; journalctl -b -1 --no-pager -o short-monotonic -u ostree-finalize-staged -u ostree-finalize-staged-hold -u bazzite-hardware-setup -u greenboot-healthcheck -u greenboot-set-rollback-trigger 2>/dev/null | tail -40 | while read -r l; do say "PREV $l"; done
fi
# let start-up settle
for _ in $(seq 1 60); do [ "$(systemctl list-jobs --no-legend | grep -vc alloy-vmtest)" -le 0 ] && break; sleep 3; done
say "BOOTED $(systemd-analyze 2>/dev/null | head -1)"
if [ "$stage" = prep ]; then      # Bazzite's first-start script changes start-up settings: let it, then restart, as on a PC in use
    for _ in $(seq 1 60); do systemctl is-active -q bazzite-hardware-setup || break; [ "$(systemctl show -p SubState --value bazzite-hardware-setup)" = exited ] && break; sleep 3; done; sleep 10
    say "PREP $(dep) $(cat /etc/bazzite/hws_version 2>/dev/null)"; echo first > $S/stage; sync; say REBOOT; systemctl reboot; sleep 600
fi
systemctl --failed --no-legend --plain | awk '{print $1}' > /tmp/f; new_only "no service failed to start" $S/failed-old /tmp/f
for u in $(cat /tmp/f); do say "LOG $u: $(journalctl -b -u $u -o cat --no-pager | tail -6 | tr '\n' '|' | cut -c1-700)"; done
is "sign-in screen running" bash -c 'systemctl is-active greetd && pgrep -f greeter >/dev/null && echo up'
is "SELinux on" bash -c '[ "$(getenforce)" = Enforcing ] && echo enforcing'
is "internet" curl -fsS -o /dev/null --max-time 20 https://flathub.org
for s in NetworkManager firewalld tuned tuned-ppd upower udisks2 systemd-resolved polkit rtkit-daemon input-remapper avahi-daemon chronyd; do is "service $s" systemctl is-active $s; done
is "Bluetooth switched on for when there is some" systemctl is-enabled bluetooth
systemctl start cups.service 2>/dev/null; is "printing" lpstat -r
is "firewall zone" bash -c 'z=$(firewall-cmd --get-default-zone); echo $z; [ $z = facet ]'
is "power profile" bash -c 'powerprofilesctl get 2>/dev/null || tuned-adm active; tuned-adm active | grep -q "Current active profile"'
is "compressed memory swap" bash -c 'swapon --show --noheadings | grep zram'
is "gaming memory setting" bash -c '[ "$(sysctl -n vm.max_map_count)" = 2147483642 ] && echo set'
find /var -xdev \( -nouser -o -nogroup \) -printf '%u:%g %p\n' 2>/dev/null | grep -v '/containers/\|/alloy-vmtest\|/flatpak/' > /tmp/f; new_only "files whose owner vanished" $S/orphans-old /tmp/f
for p in cups:lp colord:colord geoclue:geoclue; do d=/var/lib/${p%:*}; [ -d $d ] && say "OWNER $(stat -c '%U:%G %n' $d)"; done
is "updates know this PC" bash -c 'facet-update status'
is "roll back possible to read" bash -c 'rpm-ostree status --json | jq -r ".deployments|length"'
is "Store source" flatpak remotes --system
is "virus scanner" clamscan --version
is "Steam program" bash -c 'head -1 $(command -v steam) && command -v alloy-steam bazzite-steam | head -1'
is "old Steam shortcut still works" bash -c 'command -v bazzite-steam'
is "game overlay and scope" bash -c 'mangohud --version && gamescope --version 2>&1 | head -1'
say "READY-LOGIN"
for _ in $(seq 1 100); do pgrep -u $U -x niri >/dev/null && break; sleep 2; done
if pgrep -u $U -x niri >/dev/null; then
    ok "signed in with a password"
    for _ in $(seq 1 60); do as qs list --all 2>/dev/null | grep -q facet && break; sleep 2; done; sleep 20
    is "desktop shell running" bash -c "pgrep -u $U -af '^(/usr/bin/)?(qs|quickshell) ' | grep -v ' ipc ' | grep -m1 facet"
    say "DESKTOP-READY"; sleep 25
    as systemctl --user --failed --no-legend --plain | awk '{print $1}' > /tmp/f; new_only "nothing failed for the person signed in" $S/ufailed-old /tmp/f
    for u in $(cat /tmp/f); do say "ULOG $u: $(journalctl -b _UID=$(id -u $U) --user-unit $u -o cat --no-pager 2>/dev/null | tail -5 | tr '\n' '|' | cut -c1-600)"; done
    for s in pipewire wireplumber pipewire-pulse xdg-desktop-portal; do is "person's $s" as systemctl --user is-active $s; done
    is "sound output" bash -c "$(declare -f as); U=$U; as pactl list short sinks | grep -m1 alsa"
    # (called vertex-core before 2.6, and only one of the two exists)
    core=vertex-core; [ -f /usr/lib/systemd/user/alloy-core.service ] && core=alloy-core
    is "Alloy Core" bash -c "$(declare -f as); U=$U; as systemctl --user is-active $core && [ \$(as systemctl --user show -p MainPID --value $core) -gt 1 ] && as systemctl --user show -p SubState --value $core"
    for c in "facet-net status" "facet-display list" "facet-security status" "facet-system" "facet-drives list"; do is "$c" bash -c "$(declare -f as); U=$U; as timeout 30 $c | head -c 150"; done
    is "Files opens" bash -c "$(declare -f as); U=$U; as timeout 12 facet-files >/tmp/files.log 2>&1; ! grep -iE 'ReferenceError|TypeError|failed to load|is not installed' /tmp/files.log"
    is "Browser opens" bash -c "$(declare -f as); U=$U; as timeout 15 vertex-browser >/tmp/br.log 2>&1; ! grep -iE 'ReferenceError|TypeError|failed to load|is not installed|cannot open shared' /tmp/br.log"
    st=bazzite-steam; command -v alloy-steam >/dev/null && st=alloy-steam
    as systemd-run --user --collect --unit=steam-test $st --disable-firstrun >/dev/null 2>&1; for _ in $(seq 1 84); do pgrep -u $U steamwebhelper >/dev/null && break; sleep 5; done
    pgrep -u $U steamwebhelper >/dev/null && { ok "Steam downloads itself and opens"; sleep 20; say "STEAM-READY"; sleep 12; } || bad "Steam downloads itself and opens" "$(journalctl -b _UID=$(id -u $U) --user-unit steam-test -o cat --no-pager | tail -8 | tr '\n' '|' | cut -c1-500)"
    pkill -u $U steam
else
    bad "signed in with a password" "$(journalctl -b -u greetd --no-pager -o cat | tail -12 | tr '\n' '|' | cut -c1-1200)"
fi
ausearch -m avc -ts boot 2>/dev/null | grep -oE 'comm="[^"]*".*scontext=[^ ]*' | sed -E 's/ (pid|ino|dev)=[^ ]*//g' | sort -u | cut -c1-220 > /tmp/f; new_only "SELinux blocked nothing new" $S/avc-old /tmp/f
journalctl -b -p err --no-pager -o cat | sed -E 's/[0-9a-fx]{4,}/N/g' | sort | uniq -c | sort -rn | head -25 | while read -r l; do say "ERR [$base] $l"; done
case "$mode/$stage" in
    upgrade/first)
        echo "alloy keeps this" > /var/home/$U/my-file.txt; chown $U: /var/home/$U/my-file.txt
        say "SWITCHING"
        # says every minute how far it is; stuck for good = over 50 minutes
        ( for i in $(seq 60); do sleep 60; say "PROGRESS $i min, disk used $(df -BM --output=used /sysroot | tail -1 | tr -d ' '), received $(cat /sys/class/net/e*/statistics/rx_bytes | head -1 | awk '{print int($1/1048576)}') MB"; done ) & hb=$!
        timeout 3000 bootc switch 10.0.2.2:5000/alloy-vm:new > /tmp/sw 2>&1; r=$?; kill $hb
        if [ $r = 0 ]; then echo switched > $S/stage; ok "update to the new base downloads"; say "DEPLOY $(dep)"; sync; say "REBOOT"; systemctl reboot; else sed -i "s/upgrade/fresh/" $S/mode; bad "update to the new base downloads" "$(tail -5 /tmp/sw | tr '\n' ' ' | cut -c1-600)"; say DONE; systemctl poweroff; fi ;;
    upgrade/switched)
        [ $base = new ] && ok "started on the new base after the update" || bad "started on the new base after the update"
        is "person's files kept" grep -q "keeps this" /var/home/$U/my-file.txt
        say "KARGS $(cat /proc/cmdline)"
        if bootc rollback > /tmp/sw 2>&1; then echo back > $S/stage; say "REBOOT"; systemctl reboot; else bad "roll back" "$(tail -3 /tmp/sw)"; say DONE; systemctl poweroff; fi ;;
    upgrade/back) [ $base = old ] && ok "rolled back to the old Alloy" || bad "rolled back to the old Alloy"; say DONE; systemctl poweroff ;;
    fresh/*) say "DRIVERS (last, since loading them all can upset a PC that has none of the hardware)"
        # every extra driver must load (Nvidia needs a real card: "No such device" is right here)
        K=/usr/lib/modules/$(uname -r)/extra; n=0
        for m in $(find $K -name '*.ko*' -printf '%f\n' | sed 's/\.ko.*//' | sort -u); do
            case $m in ryzen_smu|gcadapter_oc|nvidia*|ayaneo*|system76*|sc0710|evdi) e="$(modprobe $m 2>&1)"; case "$e" in ""|*"No such device"*|*"No such file"*|*"Operation not"*|*peermem*) n=$((n+1)) ;; *) bad "driver $m" "$e" ;; esac ;;
            *) e="$(modprobe $m 2>&1)" && n=$((n+1)) || case "$e" in *"No such device"*) n=$((n+1)) ;; *) bad "driver $m" "$e" ;; esac ;; esac
        done; ok "extra drivers accepted by the kernel" "$n"
        for m in xpad hid_playstation hid_nintendo btusb iwlwifi mt7921e r8169 igc e1000e snd_hda_intel snd_usb_audio uinput ntsync nvme amdgpu i915; do e="$(modprobe $m 2>&1)" || bad "driver $m" "$e"; done; ok "common hardware drivers load"
        modprobe hid-logitech-new; modprobe hid-logitech-dd; is "wheel drivers loaded" bash -c 'lsmod | grep -oE "^(hid_logitech_new|hid_logitech_dd)" | sort | tr "\n" " " | grep "dd.*new"'
        say "KARGS $(cat /proc/cmdline)"; say DONE; systemctl poweroff ;;
    *) say "KARGS $(cat /proc/cmdline)"; say DONE; systemctl poweroff ;;
esac
