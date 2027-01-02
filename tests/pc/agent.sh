#!/usr/bin/env bash
# Runs inside the pretend PC (see run.py) and talks to the outside through one port.
#   fresh:   Sunholm, just installed: start, sign in, open everything.
#   update:  today's Alloy with a look and a file of its own, then Sunholm over it, then back.
export HOME=/root; S=/var/lib/alloy-vmtest; mkdir -p $S
say() { echo "$*" > /dev/virtio-ports/alloy.test; }
U=tester
if [ "$1" = user ]; then
    id $U >/dev/null 2>&1 || { useradd -m -G wheel -c "Test Person" $U && echo "$U:alloytest1" | chpasswd; }
    d=/var/home/$U/.local/state/facet; [ -d $d ] || { mkdir -p $d; echo 0 > $d/idle-drive; chown -R $U: /var/home/$U/.local; }     # no screensaver in the pictures
    exit 0
fi
here=alloy; grep -q sunholm-os /usr/share/facet/image-ref && here=sunholm
[ -f $S/stage ] || { [ $here = alloy ] && echo before || echo fresh; } > $S/stage
stage="$(cat $S/stage)"; R=/run/user/$(id -u $U)
say "BOOT stage=$stage system=$here version=$(cat /usr/share/facet/version) kernel=$(uname -r)"
ok() { say "CHECK ok   [$stage] $1${2:+: $2}"; }
bad() { say "CHECK FAIL [$stage] $1${2:+: $2}"; }
is() { local n="$1"; shift; local o; if o="$("$@" 2>&1)"; then ok "$n" "$(echo "$o" | tail -1 | cut -c1-160)"; else bad "$n" "$(echo "$o" | tail -4 | tr '\n' ' ' | cut -c1-500)"; fi; }
as() { runuser -u $U -- env XDG_RUNTIME_DIR=$R DBUS_SESSION_BUS_ADDRESS=unix:path=$R/bus WAYLAND_DISPLAY="$(ls $R 2>/dev/null | grep -E '^wayland-[0-9]+$' | head -1)" \
    NIRI_SOCKET="$(ls $R/niri.*.sock 2>/dev/null | head -1)" VERTEX_COMPOSITOR=niri QT_WAYLAND_DECORATION=vertex HOME=/var/home/$U "$@"; }
q() { as qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call "$@" 2>/dev/null | tail -1; }
pic() { sleep 4; say "SHOT $1"; sleep 5; }       # (time to open first: this PC draws without a graphics card)
run() { local l="$1"; shift; as niri msg action spawn -- sh -c "exec $* > /tmp/$l.log 2>&1" > /dev/null 2>&1; }      # as the desktop starts them
ST=/var/home/$U/.local/state/facet

for _ in $(seq 1 60); do [ "$(systemctl list-jobs --no-legend | grep -vc alloy-vmtest)" -le 0 ] && break; sleep 3; done
say "BOOTED $(systemd-analyze 2>/dev/null | head -1)"
systemctl --failed --no-legend --plain | awk '{print $1}' | grep -v nvidia-cdi | sort > $S/failed-$stage
if [ $stage = after ]; then n="$(comm -13 $S/failed-before $S/failed-after | tr '\n' ' ')"; else n="$(tr '\n' ' ' < $S/failed-$stage)"; fi
[ -z "${n// /}" ] && ok "every service started" || { [ $stage = before ] && say "INFO failed on Alloy: $n" || bad "services that didn't start" "$n"; for u in $n; do say "LOG $u: $(journalctl -b -u $u -o cat --no-pager | tail -5 | tr '\n' '|' | cut -c1-600)"; done; }
is "sign-in screen running" bash -c 'systemctl is-active greetd && pgrep -f greeter >/dev/null && echo up'
is "SELinux on" bash -c '[ "$(getenforce)" = Enforcing ] && echo enforcing'
say "READY-LOGIN"
for _ in $(seq 1 100); do pgrep -u $U -x niri >/dev/null && break; sleep 2; done
if ! pgrep -u $U -x niri >/dev/null; then
    bad "signed in with a password" "$(journalctl -b -u greetd --no-pager -o cat | tail -12 | tr '\n' '|' | cut -c1-1200)"; say DONE; systemctl poweroff; exit
fi
ok "signed in with a password"
for _ in $(seq 1 60); do [ -n "$(as qs list --all 2>/dev/null | grep facet)" ] && break; sleep 2; done; sleep 25
is "desktop running" bash -c "pgrep -u $U -af '^(/usr/bin/)?(qs|quickshell) ' | grep -v ' ipc ' | grep -m1 facet"

if [ $stage = before ] || [ $stage = back ]; then
    if [ $stage = before ]; then
        q welcome close; as facet-look theme night; as facet-look accent ember; as facet-wallpaper redrock >/dev/null 2>&1; as facet-look bar clock left
        echo "this stays" > /var/home/$U/my-file.txt; chown $U: /var/home/$U/my-file.txt; sleep 4; pic alloy
        say "SWITCHING"
        ( for i in $(seq 60); do sleep 60; say "PROGRESS $i min, received $(cat /sys/class/net/e*/statistics/rx_bytes | head -1 | awk '{print int($1/1048576)}') MB"; done ) & hb=$!
        if timeout 3000 bootc switch 10.0.2.2:5000/alloy-vm:new > /tmp/sw 2>&1; then kill $hb; echo after > $S/stage; ok "Sunholm downloads over Alloy"; sync; say REBOOT; systemctl reboot
        else kill $hb; bad "Sunholm downloads over Alloy" "$(tail -5 /tmp/sw | tr '\n' ' ' | cut -c1-600)"; say DONE; systemctl poweroff; fi
    else
        [ $here = alloy ] && ok "back on Alloy" || bad "back on Alloy"
        pic back-on-alloy; is "the file is still there" grep "this stays" /var/home/$U/my-file.txt; say DONE; systemctl poweroff
    fi
    exit
fi

# ── on Sunholm ──
[ $here = sunholm ] && ok "this is Sunholm" "$(. /etc/os-release; echo "$PRETTY_NAME")" || bad "this is Sunholm"
is "its name when the network gives it none" bash -c '. /usr/lib/os-release; echo "$DEFAULT_HOSTNAME (now $(hostname))"; [ "$DEFAULT_HOSTNAME" = sunholm ]'
pic desktop-first; q welcome close; sleep 2; pkill -u $U steam; sleep 3; pic desktop
for k in theme accent wallpaper; do v="$(cat $ST/$k 2>/dev/null)"; [ "$v" = farsun ] && ok "Far Sun $k" || bad "Far Sun $k" "it is '$v'"; done
if [ $stage = after ]; then
    is "what you had before is kept" bash -c "grep -qx theme=night $ST/look-before && grep -qx accent=ember $ST/look-before && grep -x wallpaper=redrock $ST/look-before"
    is "the taskbar choice stayed" grep -x clock=left $ST/taskbar-options
    is "the file is still there" grep "this stays" /var/home/$U/my-file.txt
fi
is "Core" bash -c "$(declare -f as); U=$U R=$R; as systemctl --user is-active alloy-core"
q launcher open; pic start; q launcher close; sleep 2
q deck open; pic quick-controls; q deck close; sleep 2
q settings page look; pic settings; q settings close; sleep 2
run files facet-files /var/home/$U; sleep 9; pic files
run write facet-write; sleep 9; pic two-windows
n=$(as niri msg --json windows 2>/dev/null | python3 -c 'import json,sys; w=json.load(sys.stdin); print(len(w), *sorted(x["title"] for x in w))'); case "$n" in [2-9]*) ok "windows open" "$n" ;; *) bad "windows open" "$n" ;; esac
as niri msg action close-window >/dev/null 2>&1; sleep 3; pkill -u $U -f quickshell/facet-write; pkill -u $U -f quickshell/facet-files; sleep 2
run konsole konsole; sleep 8; pic terminal; pkill -u $U konsole; sleep 2
run browser vertex-browser; sleep 14; pic browser; pkill -u $U -f vertex-browser; sleep 2
# what came back from Vertex: the moving accent, cut corners and the other taskbars
as facet-look accent-animate on; as env VERTEX_COMPOSITOR=niri facet-look corners cut; sleep 3; pic accent-1; pic accent-2
run files2 facet-files /var/home/$U; sleep 9; pic cut-window; as niri msg action close-window >/dev/null 2>&1; pkill -u $U -f quickshell/facet-files; sleep 2
q deck open; pic cut-controls; q deck close; sleep 2
grep -q "geometry-corner-radius 14 14 3 3" /var/home/$U/.config/vertex/niri.kdl && ok "windows have cut corners" || bad "windows have cut corners"
for s in crystal floating islands dock clear solid tinted glow; do as facet-look bar style $s; sleep 1; pic bar-$s; done
as facet-look bar style islands; q deck open; pic islands-controls; q deck close; sleep 1; q launcher open; pic islands-start; q launcher close; sleep 2
as facet-look bar style line; as env VERTEX_COMPOSITOR=niri facet-look corners round; as facet-look accent-animate off; sleep 2; pic as-before
q power open; pic power; q power close; sleep 2
q lock lock; sleep 3; pic lock; [ "$(q lock locked)" = true ] && ok "the screen locks" || bad "the screen locks"
say "UNLOCK"; for _ in $(seq 1 15); do sleep 2; [ "$(q lock locked)" = false ] && break; done; [ "$(q lock locked)" = false ] && ok "the password unlocks it" || { bad "the password unlocks it"; pic still-locked; }
for f in files write browser; do e="$(grep -hE 'ReferenceError|TypeError|failed to load|is not installed|cannot open shared' /tmp/$f.log | head -3 | tr '\n' ' ')"; [ -z "$e" ] && ok "$f has no errors" || bad "$f" "$(echo "$e" | cut -c1-400)"; done
journalctl -b _UID=$(id -u $U) -o cat --no-pager | grep -E '/usr/share/vertex/[^ ]*\.qml[^ ]*:[0-9]+' | grep -iE 'error|unavailable|not a type|cannot assign|binding loop' | sort | uniq -c | sort -rn | head -12 > /tmp/e
[ -s /tmp/e ] && while read -r l; do bad "the desktop's own log" "$(echo "$l" | cut -c1-300)"; done < /tmp/e || ok "the desktop's own log is clean"
as systemctl --user --failed --no-legend --plain | awk '{print $1}' > /tmp/f; while read -r u; do say "ULOG $u: $(journalctl -b _UID=$(id -u $U) --user-unit $u -o cat --no-pager 2>/dev/null | tail -5 | tr '\n' '|' | cut -c1-500)"; done < /tmp/f
[ -s /tmp/f ] && say "INFO failed for the person: $(tr '\n' ' ' < /tmp/f)"
say "MEMORY $(free -m | awk '/^Mem/ {print $3 " MB used of " $2}')"
journalctl -b -p err --no-pager -o cat | sed -E 's/[0-9a-fx]{4,}/N/g' | sort | uniq -c | sort -rn | head -15 | while read -r l; do say "ERR $l"; done
if [ $stage = after ]; then
    if bootc rollback > /tmp/sw 2>&1; then echo back > $S/stage; say REBOOT; systemctl reboot; else bad "going back" "$(tail -3 /tmp/sw)"; say DONE; systemctl poweroff; fi
else say DONE; systemctl poweroff; fi
