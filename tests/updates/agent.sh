#!/usr/bin/env bash
# 3.7: a whole optional update on a (virtual) PC, with the real bootc: offered but not taken, stopped
# halfway, downloaded, started, and back again. Run by base/tests/vm/run.py.
export HOME=/root; S=/var/lib/alloy-vmtest; mkdir -p $S
OUT=/dev/virtio-ports/alloy.test; U=tester; NEW=3.99.0
say() { echo "$*" > $OUT; }
each() { while IFS= read -r l || [ -n "$l" ]; do say "$1 $l"; done; }
check() { if eval "$2"; then say "ok   $1"; else say "CHECK FAIL $1"; fi; }
if [ "$1" = user ]; then
    id $U >/dev/null 2>&1 || { useradd -m -G wheel -c "Test Person" $U && echo "$U:alloytest1" | chpasswd; }
    mkdir -p /var/lib/facet; touch /var/lib/facet/firstboot-done
    d=/var/home/$U/.local/state/facet; [ -d $d ] || { mkdir -p $d; echo 0 > $d/idle-drive; echo 0 > $d/idle-screen; chown -R $U: /var/home/$U/.local; }
    exit 0
fi
as() { runuser -u $U -- env WAYLAND_DISPLAY="$(cd /run/user/$(id -u $U) 2>/dev/null && ls -d wayland-[0-9] | head -1)" XDG_RUNTIME_DIR=/run/user/$(id -u $U) DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u $U)/bus HOME=/var/home/$U "$@"; }
ipc() { as qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call updates "$@" 2>&1 | each IPC; }
st() { as facet-update status 2>/dev/null; }
get() { jq -r ".$1" /run/facet/update.json; }
crashes() { # every crash of the desktop, with where it was
    for d in /var/home/$U/.cache/quickshell/crashes/*/; do [ -d "$d" ] && [ ! -e "$d/told" ] || continue; touch "$d/told"; say "CRASH $d at $(stat -c %y "$d")"
        for f in "$d"*; do case "$f" in *.dmp|*told) ;; *) say "CRASH file $f"; case "$f" in *report.txt) { sed -n "/Instance Info/,/Log Tail/p" "$f"; tail -60 "$f"; } | cut -c1-260 | each TRACE;; esac ;; esac; done; done
    for p in $(coredumpctl list --no-legend --no-pager 2>/dev/null | grep -iE "qs|quickshell" | awk '{print $5}'); do [ -e $S/core-$p ] && continue; touch $S/core-$p
        coredumpctl info --no-pager $p 2>&1 | head -90 | cut -c1-200 | each CORE; done; }
staged() { bootc status --format=json 2>/dev/null | jq -r '.status.staged.image.imageDigest // ""'; }
turn="$(cat $S/turn 2>/dev/null || echo 1)"; v="$(cat /usr/share/facet/version)"
say "BOOT turn=$turn version=$v"
for _ in $(seq 1 50); do [ "$(systemctl list-jobs --no-legend | grep -vc alloy-vmtest)" -le 0 ] && break; sleep 3; done
[ -e /etc/vmtest-firsts ] && { n=$(( $(cat $S/n 2>/dev/null || echo 0) + 1 )); echo $n > $S/n; }
say READY-LOGIN
for _ in $(seq 1 100); do [ -e /run/user/$(id -u $U)/facet/shell-ready ] && [ ! -e /run/user/$(id -u $U)/facet/early ] && break; sleep 2; done
say DESKTOP-READY; sleep 20
if [ -e /etc/vmtest-firsts ]; then                              # a brand-new person signs in for the first time, again and again
    c=$(ls -d /var/home/$U/.cache/quickshell/crashes/*/ 2>/dev/null | wc -l); crashes
    [ $c -gt 0 ] && { echo x >> $S/bad; say "FIRST $n crashed"; } || say "FIRST $n fine"
    [ -e /etc/vmtest-once ] && { say DONE; systemctl poweroff; exit; }      # the next start is from the fresh install again
    if [ $n -ge 22 ]; then say "FIRSTS crashed $(wc -l < $S/bad 2>/dev/null || echo 0) of $n"; say DONE; systemctl poweroff; exit; fi
    loginctl terminate-user $U; sleep 3; userdel -rf $U >/dev/null 2>&1; rm -rf /var/home/$U /var/lib/vertex-greeter/last-user /var/lib/vertex/accent/$U* /var/lib/facet/early* /var/lib/facet/*early*; find /var/lib -maxdepth 3 -name "*early-ok*" -delete 2>/dev/null
    rm -f $S/core-*; sync; say REBOOT; systemctl reboot; sleep 600
fi
crashes
if [ -e /etc/vmtest-restarts ]; then                            # the desktop started again and again, Start opened right away
    D=/var/home/$U/.local/state/facet; SH=/usr/share/vertex/quickshell/facet/shell.qml
    for i in $(seq 1 30); do
        as bash -c "date +%s > $D/shell-reload"; old=$(pgrep -u $U -of "qs -p $SH"); kill -TERM $old
        for _ in $(seq 1 60); do n=$(pgrep -u $U -of "qs -p $SH"); [ -n "$n" ] && [ "$n" != "$old" ] && as qs -p $SH ipc show >/dev/null 2>&1 && break; sleep 0.5; done
        [ $((i % 2)) = 0 ] && sleep 2
        as qs -p $SH ipc call launcher open >/dev/null 2>&1; sleep 3; as qs -p $SH ipc call launcher close >/dev/null 2>&1; sleep 2
        [ "$(pgrep -u $U -of "qs -p $SH")" = "$n" ] && say "RESTART $i fine ($n)" || say "RESTART $i gone ($n)"
    done
    sleep 5; crashes; say "RESTARTS crashed $(ls -d /var/home/$U/.cache/quickshell/crashes/*/ 2>/dev/null | wc -l) of 30"
    # and the list of apps changing while Start opens, which is what happens at the first sign-in
    A=/var/home/$U/.local/share/applications; as mkdir -p $A; c=0
    for i in $(seq 1 80); do
        as qs -p $SH ipc call launcher open >/dev/null 2>&1 &
        for k in 1 2 3 4 5 6 7 8; do as bash -c "printf '[Desktop Entry]\nType=Application\nName=Pretend $i $k\nExec=true\nIcon=steam\n' > $A/pretend-$k.desktop"; sleep 0.0$((i % 9 + 1)); done
        [ $((i % 2)) = 0 ] && as bash -c "rm -f $A/pretend-*.desktop"
        sleep 0.7; as qs -p $SH ipc call launcher close >/dev/null 2>&1; sleep 0.3
        m=$(ls -d /var/home/$U/.cache/quickshell/crashes/*/ 2>/dev/null | wc -l)
        [ $m -gt $c ] && { c=$m; say "APPS crashed at $i"; [ $c -ge 2 ] && break; sleep 20; }
    done
    say "SHOT apps"; sleep 4; crashes; say "APPS crashed $c times in $i"; say DONE; systemctl poweroff; exit
fi
as qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call welcome close 2>&1 | each IPC; pkill -u $U -f steam; sleep 3
case $turn in
1)
    echo "$v" > $S/first
    for _ in $(seq 1 40); do [ "$(get version 2>/dev/null)" = $NEW ] && break; sleep 10; done    # the timer finds it by itself
    cat /run/facet/update.json | each STATE
    check "the 5-minute look found it" '[ "$(get version)" = $NEW ] && [ "$(get newer)" = true ]'
    check "the size is what's new, about 450 MB ($(get size))" '[ "$(get size)" -gt 440000000 ] && [ "$(get size)" -lt 640000000 ]'
    check "it wasn't taken" '[ -z "$(staged)" ]'
    st | each STATUS
    check "the desktop knows, and it's optional" 'st | grep -q "\"available\": \"$NEW\"" && st | grep -q "\"auto\": false"'
    pkill -u $U -f steam; sleep 15; say "SHOT popup"; sleep 8
    ipc open; sleep 8; say "SHOT offered"; sleep 8
    ipc press download
    for _ in $(seq 1 120); do [ "$(jq -r .done /run/facet/update-progress.json 2>/dev/null || echo 0)" -gt 60000000 ] 2>/dev/null && break; sleep 0.5; done
    check "it says how far it is" '[ -s /run/facet/update-progress.json ]'
    cat /run/facet/update-progress.json | each PROGRESS; say "SHOT downloading"; sleep 4
    ipc press stop; sleep 10
    check "stopped" '! pgrep -x bootc && [ "$(get downloading)" = false ] && [ -z "$(staged)" ]'
    say "SHOT stopped"; sleep 6; grep -q . /run/facet/update-stop && say "CHECK FAIL the note is still there"
    ipc press download
    for i in $(seq 1 300); do [ -n "$(staged)" ] && [ "$(get downloading)" = false ] && break; [ $((i % 15)) = 1 ] && cat /run/facet/update-progress.json 2>/dev/null | each PROGRESS; sleep 2; done
    check "downloaded, the very one that was offered" '[ "$(staged)" = "$(get digest)" ]'
    crashes; sleep 12; st | each STATUS; check "waits for the restart" 'st | grep -q "\"staged\": \"$NEW\""'
    say "SHOT ready"; sleep 8
    as facet-update whatsnew $NEW | head -4 | each NOTES; check "the new version brings its notes" 'as facet-update whatsnew $NEW | grep -q "The first new thing"'
    journalctl -b --no-pager | grep -i "update-engine\|update-watch\|bootc" | tail -12 | each LOG
    ausearch -m avc -ts boot 2>/dev/null | grep -i "update\|bootc" | head -5 | each AVC
    echo 2 > $S/turn; sync; say REBOOT; systemctl reboot; sleep 600 ;;
2)
    check "the new version runs" '[ $v = $NEW ]'
    say "SHOT new"; sleep 5
    /usr/libexec/facet/update-admin auto-on | each ADMIN
    /usr/libexec/facet/update-admin rollback | each ADMIN
    check "the one you leave is remembered" '[ -s /var/lib/facet/rollback-hold ]'
    echo 3 > $S/turn; sync; say REBOOT; systemctl reboot; sleep 600 ;;
3)
    check "back on the one from before" '[ $v = "$(cat $S/first)" ]'
    /usr/libexec/facet/update-watch; cat /run/facet/update.json | each STATE
    check "it's not put straight back, even with downloads by themselves on" '[ "$(get held)" = true ] && [ -z "$(staged)" ]'
    rm -f /var/lib/facet/rollback-hold; /usr/libexec/facet/update-watch | each WATCH
    check "by themselves works too" '[ -n "$(staged)" ]'
    ExecS="$(systemctl show -p ExecStart uupd.service)"; check "the daily update leaves the system alone" '[[ "$ExecS" == *--disable-module-system* ]]'
    timeout 600 systemctl start uupd.service; journalctl -b -u uupd.service --no-pager | tail -12 | cut -c1-300 | each UUPD
    check "and runs" '[ "$(systemctl show -p Result --value uupd.service)" = success ]'
    crashes; say DONE; systemctl poweroff ;;
esac
