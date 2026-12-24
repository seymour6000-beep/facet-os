#!/usr/bin/env bash
# Diagnostics for #65 only (branch diag/issue-65, never merged): the fast clicks on
# 4.0.0's BarPopup and on the fixed one, each under gdb.
set -u
ulimit -c unlimited; echo "/tmp/o/core.%e.%p" > /proc/sys/kernel/core_pattern
export XDG_RUNTIME_DIR=/tmp/x; mkdir -p -m 700 $XDG_RUNTIME_DIR
export LIBGL_ALWAYS_SOFTWARE=1 USER=greg HOME=/tmp/h; mkdir -p $HOME/.local/state/facet /tmp/o $HOME/Desktop
echo off > $HOME/.local/state/facet/wallpaper; touch $HOME/.local/state/facet/holidays-off
dnf5 -y -q install --setopt=install_weak_deps=False gdb >/tmp/o/dnf.log 2>&1 || tail -5 /tmp/o/dnf.log
for v in old new; do
    rm -rf /tmp/v/$v; mkdir -p /tmp/v; cp -r /src/facet /tmp/v/$v
    cat > /tmp/v/$v/CopyStub.qml <<'Q'
import QtQuick
Item { property var captureSource: null; property bool live: false; property bool paintCursor: false; property bool hasContent: false }
Q
    sed -i 's/ScreencopyView {/CopyStub {/' /tmp/v/$v/WindowPeek.qml
    sed -i 's/            ham.hitsLeft -= 1;/            ham.hitsLeft -= 1; if (ham.hitsLeft % 40 === 0) console.log("HITS " + ham.hitsLeft + " up=" + ham.taskbar.peekUp());/' /tmp/v/$v/PeekHammer.qml
    sed -i 's/^    function peekLeave() {/    function peekUp() { return peek.visible + "," + peek.want; }\n&/' /tmp/v/$v/Taskbar.qml
done
cp /src/BarPopup-400.qml /tmp/v/old/BarPopup.qml
grep -vE '^spawn-at-startup|^screenshot-path' /usr/share/vertex/niri/config.kdl > /tmp/n.kdl
echo 'spawn-at-startup "bash" "/tmp/in.sh"' >> /tmp/n.kdl
cat > /tmp/in.sh <<'IN'
export QT_QPA_PLATFORM=wayland VERTEX_COMPOSITOR=niri FACET_SMOKE=1 FACET_SPLASH=0 FACET_WELCOME=0 FACET_SETUP=0 FACET_LIVE=0 QT_QPA_PLATFORMTHEME=kde vblank_mode=0
/usr/libexec/facet/windows.py >/dev/null 2>&1 &
sleep 2; /usr/libexec/facet/niri-windows.py >/dev/null 2>&1 &
sleep 2
dolphin $HOME >/dev/null 2>&1 & sleep 7; dolphin --new-window $HOME/Desktop >/dev/null 2>&1 & sleep 7
W=$XDG_RUNTIME_DIR/facet/windows.json
facet-windows minimize "$(python3 -c 'import json,sys; print(",".join(w["id"] for w in json.load(open(sys.argv[1]))))' $W)"; sleep 2
cat $W; echo
n=0
for t in old:threaded old:threaded old:basic old:software new:threaded new:threaded new:basic new:software; do
    n=$((n+1)); v=${t%%:*}; m=${t##*:}; l=/tmp/o/$n-$v-$m.log
    e="QSG_RENDER_LOOP=$m"; [ $m = software ] && e="QT_QUICK_BACKEND=software"
    env $e qs -p /tmp/v/$v/shell.qml > $l 2>&1 &
    g=$!
    for i in $(seq 40); do sleep 1; grep -q "Configuration Loaded" $l && break; done; sleep 6
    qs -p /tmp/v/$v/shell.qml ipc call peeks hammer 2>&1 | tail -2
    for i in $(seq 75); do sleep 1; kill -0 $g 2>/dev/null || break; grep -qE "has crashed|crash information|fatal error" $l && { sleep 4; break; }; grep -q PEEKS-DONE $l && { sleep 2; break; }; done
    echo "=== $n $v $m: $(grep -o 'PEEKS-DONE.*' $l || echo 'NOT FINISHED') | $(grep -m2 -E 'has crashed|crash information|fatal error|dmabuf' $l | tr '\n' ' ') $(grep -o 'HITS.*' $l | tail -1)"
    pkill -9 -f "/tmp/v/$v/shell.qml"; sleep 2
done
timeout 5 niri msg action quit --skip-confirmation
IN
mkdir -p $HOME/.config; printf '[Plugins]\nfacetwindowsEnabled=false\n' > $HOME/.config/kwinrc
echo 'unset DISPLAY; vblank_mode=0 timeout 2000 niri -c /tmp/n.kdl > /tmp/o/niri.log 2>&1' > /tmp/host.sh; chmod +x /tmp/host.sh /tmp/in.sh
sed -i 's#^export QT_QPA#exec > /tmp/o/in.log 2>\&1\nexport QT_QPA#' /tmp/in.sh
KWIN_COMPOSE=O timeout 2060 dbus-run-session -- kwin_wayland --virtual --no-lockscreen --width 1720 --height 1440 --exit-with-session "bash /tmp/host.sh" > /tmp/o/kwin.log 2>&1
echo "##### results"; grep -vE "locale|for more info|Killed" /tmp/o/in.log; ls -la /tmp/o/core* 2>/dev/null; find $HOME/.cache/quickshell/crashes -type f | head -20
for r in $(find $HOME/.cache/quickshell/crashes -name "report.txt" | head -3); do echo "##### $r"; head -c 9000 $r; done
for c in $(ls /tmp/o/core* | head -2); do echo "##### $c"; gdb -q -batch -ex "bt 45" "$(command -v qs)" $c 2>&1 | grep -E "^#|signal" | cut -c1-260; done tail -5 /tmp/o/niri.log
for l in /tmp/o/[0-9]*.log; do echo "##### $l"; grep -vE "New Thread|Thread 0x.*exited|debuginfod|FileView|NotifyPic|Missing sep|vfork" $l | tail -n 25 | cut -c1-300; done
