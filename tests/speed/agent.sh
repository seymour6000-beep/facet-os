#!/usr/bin/env bash
# Runs inside the test PC (base/tests/vm/run.py types the password). The first start sets
# things up, as on a new PC; the second one is measured.
export HOME=/root; S=/var/lib/alloy-vmtest; mkdir -p $S
OUT=/dev/virtio-ports/alloy.test
say() { echo "$*" > $OUT; }
each() { while IFS= read -r l || [ -n "$l" ]; do say "$1 $l"; done; }
U=tester
if [ "$1" = user ]; then
    id $U >/dev/null 2>&1 || { useradd -m -G wheel -c "Test Person" $U && echo "$U:alloytest1" | chpasswd; }
    # as on a PC in use: the one-time setup is long done, and nothing covers the desktop meanwhile
    mkdir -p /var/lib/facet; touch /var/lib/facet/firstboot-done
    d=/var/home/$U/.local/state/facet; [ -d $d ] || { mkdir -p $d; echo 0 > $d/idle-drive; echo 0 > $d/idle-screen; chown -R $U: /var/home/$U/.local; }
    exit 0
fi
turn="$(cat $S/turn 2>/dev/null || echo 1)"
say "BOOT turn=$turn version=$(cat /usr/share/facet/version)"
as() { runuser -u $U -- env WAYLAND_DISPLAY="$(cd /run/user/$(id -u $U) 2>/dev/null && ls -d wayland-[0-9] | head -1)" XDG_RUNTIME_DIR=/run/user/$(id -u $U) DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u $U)/bus HOME=/var/home/$U "$@"; }
for _ in $(seq 1 50); do [ "$(systemctl list-jobs --no-legend | grep -vc alloy-vmtest)" -le 0 ] && break; sleep 3; done
systemctl list-jobs --no-legend --no-pager | grep -v alloy-vmtest | each WAITS
if [ "$turn" = 2 ]; then
    systemd-analyze 2>&1 | each TIME
    systemd-analyze blame --no-pager | head -40 | each BLAME
    systemd-analyze critical-chain --no-pager 2>&1 | head -40 | each CHAIN
    /usr/libexec/alloy-look mem | each SIGNIN
    # where the start stands still for a moment
    journalctl -b -o short-monotonic --no-pager | awk -F'[][]' '{t=$2+0; if (t-p > 0.5 && t < 60) print p " -> " t "  " substr(l, 1, 150) "  ##  " substr($0, 1, 170); p=t; l=$0}' | head -30 | each GAP
fi
say "READY-LOGIN"
for _ in $(seq 1 100); do [ -e /run/user/$(id -u $U)/facet/shell-ready ] && [ ! -e /run/user/$(id -u $U)/facet/early ] && break; sleep 2; done
say "DESKTOP-READY"
if [ "$turn" = 1 ]; then sleep 240; echo 2 > $S/turn; sync; say REBOOT; systemctl reboot; sleep 600; fi
for p in greetd niri qs quickshell alloy-core; do for i in $(pgrep -x $p); do say "START $(awk -v h=$(getconf CLK_TCK) '{sub(/.*\) /,""); print $20/h}' /proc/$i/stat)s $(ps -o user=,args= -p $i | cut -c1-120)"; done; done
say "START shell-ready $(( $(stat -c %Y /run/user/$(id -u $U)/facet/shell-ready) - $(awk '/btime/ {print $2}' /proc/stat) ))s"
sleep 150                                                       # settled: nobody touches it from here
/usr/libexec/alloy-look mem | each MEM
/usr/libexec/alloy-look cpu 180 | each CPU
/usr/libexec/alloy-look new 180 | each NEW
for n in first second; do
    t0=$(date +%s%N); as qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call settings page sound >/dev/null 2>&1 || say "CHECK FAIL the desktop did not hear it"; say "OPEN Settings, the $n time: $(( ($(date +%s%N) - t0) / 1000000 )) ms"; sleep 4
    as qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call settings close >/dev/null 2>&1; sleep 2
done
systemctl list-units --type=service --state=running --no-legend --plain --no-pager | awk '{print $1}' | each SYS
as systemctl --user list-units --type=service --state=running --no-legend --plain --no-pager | awk '{print $1}' | each USR
systemctl list-timers --no-legend --no-pager | each TIMER
as systemctl --user list-timers --no-legend --no-pager | each UTIMER
rpm -qa --qf '%{SIZE} %{NAME}\n' | sort -rn | head -90 | awk '{printf "%d MB %s\n", $1/1048576, $2}' | each PKG
for p in python3-botocore mariadb-server ibus unicode-ucd kernel-devel gcc fluid-soundfont-gm oxygen-cursor-themes oxygen-icon-theme glibc-all-langpacks plasma-workspace-wallpapers scx-scheds webkitgtk6.0 webkit2gtk4.1 clang22-libs llvm22-libs; do rpm -q $p >/dev/null && say "NEEDS $p: $(rpm -q --whatrequires $p --qf '%{NAME} ' 2>/dev/null | cut -c1-200)"; done
du -xm --max-depth=3 /usr 2>/dev/null | sort -rn | head -50 | each DU
say DONE; systemctl poweroff
