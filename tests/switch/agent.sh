#!/usr/bin/env bash
# A (virtual) PC goes from Alloy to Sunholm and back, only with the buttons in Updates. Run by base/tests/vm/run.py.
export HOME=/root; S=/var/lib/alloy-vmtest; mkdir -p $S
OUT=/dev/virtio-ports/alloy.test; U=tester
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
staged() { bootc status --format=json 2>/dev/null | jq -r '.status.staged.image.imageDigest // ""'; }
name="$(. /usr/lib/os-release; echo "$PRETTY_NAME")"
turn="$(cat $S/turn 2>/dev/null || echo 1)"
say "BOOT turn=$turn system=$name version=$(cat /usr/share/facet/version)"
for _ in $(seq 1 50); do [ "$(systemctl list-jobs --no-legend | grep -vc alloy-vmtest)" -le 0 ] && break; sleep 3; done
say READY-LOGIN
for _ in $(seq 1 100); do [ -e /run/user/$(id -u $U)/facet/shell-ready ] && [ ! -e /run/user/$(id -u $U)/facet/early ] && break; sleep 2; done
say DESKTOP-READY; sleep 25; as qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call welcome close 2>&1 | each IPC; pkill -u $U -f steam; sleep 3
go() {       # go OTHER TURN: take the other system from Updates
    for _ in $(seq 1 40); do st | grep -q "\"name\": \"$1\"" && break; sleep 10; done
    st | each STATUS
    check "$1 is offered" 'st | grep -q "\"name\": \"'$1'\""'
    check "and nothing was taken" '[ -z "$(staged)" ]'
    ipc open; sleep 8; say "SHOT offers-$1"; sleep 8
    ipc press other; sleep 15; cat /run/facet/update-progress.json 2>/dev/null | each PROGRESS; say "SHOT going-to-$1"; sleep 5
    for i in $(seq 1 600); do [ $i -gt 30 ] && [ -z "$(staged)" ] && [ "$(jq -r .downloading /run/facet/update.json)" != true ] && { journalctl -b --no-pager -n 400 | grep -iE "update-engine|bootc|facet" | tail -15 | each WHY; break; }; [ $((i % 40)) = 0 ] && cat /run/facet/update-progress.json 2>/dev/null | each PROGRESS; [ -n "$(staged)" ] && [ "$(jq -r .downloading /run/facet/update.json)" = false ] && break; sleep 3; done
    check "$1 is downloaded" '[ -n "$(staged)" ]'
    sleep 12; st | each STATUS; check "it says what waits" 'st | grep -q "\"moving\": \"'$1'\""'
    say "SHOT ready-$1"; sleep 8
    echo "$2" > $S/turn; sync; say REBOOT; systemctl reboot; sleep 600
}
case $turn in
1)
    check "this is Alloy" '[[ "$name" == *Alloy* ]]'
    echo "this stays" > /var/home/$U/my-file.txt; chown $U: /var/home/$U/my-file.txt
    go Sunholm 2 ;;
2)
    check "this is Sunholm" '[[ "$name" == *Sunholm* ]]'
    check "the file is still there" 'grep -q "this stays" /var/home/$U/my-file.txt'
    say "SHOT sunholm"; sleep 8; go Alloy 3 ;;
3)
    check "back on Alloy" '[[ "$name" == *Alloy* ]]'
    check "the file is still there" 'grep -q "this stays" /var/home/$U/my-file.txt'
    say "SHOT alloy-again"; sleep 8; say DONE; systemctl poweroff ;;
esac
