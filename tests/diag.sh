#!/usr/bin/env bash
# Diagnostics for #65 only (branch diag/issue-65, never merged).
set -u
export XDG_RUNTIME_DIR=/tmp/x; mkdir -p -m 700 $XDG_RUNTIME_DIR
export LIBGL_ALWAYS_SOFTWARE=1 USER=greg HOME=/tmp/h LC_ALL=C.UTF-8; mkdir -p $HOME/.local/state/facet /tmp/o $HOME/Desktop $HOME/.config
echo off > $HOME/.local/state/facet/wallpaper; touch $HOME/.local/state/facet/holidays-off
dnf5 -y -q install --setopt=install_weak_deps=False gdb >/tmp/o/dnf.log 2>&1 || tail -5 /tmp/o/dnf.log
rm -f /usr/bin/kdeconnectd /usr/libexec/kdeconnectd
echo "/tmp/o/core.%e.%p" > /proc/sys/kernel/core_pattern
for v in old new; do
    mkdir -p /tmp/v; cp -r /src/facet /tmp/v/$v
    printf 'import QtQuick\nItem { property var captureSource: null; property bool live: false; property bool paintCursor: false; property bool hasContent: false }\n' > /tmp/v/$v/CopyStub.qml
    sed -i 's/ScreencopyView {/CopyStub {/' /tmp/v/$v/WindowPeek.qml
    sed -i 's/^    function peekLeave() {/    function peekUp() { return peek.visible + "," + peek.want + "," + peek.implicitWidth; }\n&/' /tmp/v/$v/Taskbar.qml
    cat > /tmp/v/$v/shell.qml <<'Q'
import QtQuick
import Quickshell
ShellRoot { Taskbar { screen: Quickshell.screens[0] } }
Q
    cat > /tmp/v/$v/PeekHammer.qml <<'Q'
import QtQuick
Item {
    id: ham
    property var taskbar: null
    property var button: null
    property int n: 0
    property bool seen: false
    Timer {
        running: ham.button !== null
        repeat: true
        interval: 100
        onTriggered: {
            ham.n += 1;
            ham.button.clicked();
            var r = Math.random();
            interval = r < 0.7 ? 105 + Math.random() * 45 : r < 0.9 ? 5 + Math.random() * 100 : 150 + Math.random() * 40;
            if (ham.n % 200 === 0) console.info("HITS " + ham.n + " up=" + ham.taskbar.peekUp());
        }
    }
}
Q
done
cp /src/BarPopup-400.qml /tmp/v/old/BarPopup.qml
grep -vE '^spawn-at-startup|^screenshot-path' /usr/share/vertex/niri/config.kdl > /tmp/n.kdl
echo 'spawn-at-startup "bash" "/tmp/in.sh"' >> /tmp/n.kdl
cat > /tmp/in.sh <<'IN'
exec > /tmp/o/in.log 2>&1
export QT_QPA_PLATFORM=wayland VERTEX_COMPOSITOR=niri FACET_SMOKE=1 FACET_SPLASH=0 FACET_WELCOME=0 QT_QPA_PLATFORMTHEME=kde vblank_mode=0
/usr/libexec/facet/windows.py >/dev/null 2>&1 &
sleep 2; /usr/libexec/facet/niri-windows.py >/dev/null 2>&1 &
sleep 2
dolphin $HOME >/dev/null 2>&1 & sleep 7; dolphin --new-window $HOME/Desktop >/dev/null 2>&1 & sleep 7
facet-windows minimize "$(python3 -c 'import json,sys; print(",".join(w["id"] for w in json.load(open(sys.argv[1]))))' $XDG_RUNTIME_DIR/facet/windows.json)"; sleep 2
ulimit -c unlimited
for v in old new; do
    for m in threaded threaded2 basic; do
        QS_DISABLE_CRASH_HANDLER=1 QSG_RENDER_LOOP=${m%2} qs -p /tmp/v/$v/shell.qml > /tmp/o/$v-$m.log 2>&1 &
        eval "p_$m=$!"; sleep 1
    done
    for i in $(seq 200); do sleep 1; done
    for m in threaded threaded2 basic; do
        eval "p=\$p_$m"; l=/tmp/o/$v-$m.log
        echo "=== $v $m: $(kill -0 $p 2>/dev/null && echo alive || { wait $p; echo "DIED rc=$?"; }) | $(grep -o 'HITS.*' $l | tail -1)"
        kill -9 $p 2>/dev/null
    done
done
timeout 5 niri msg action quit --skip-confirmation
IN
printf '[Plugins]\nfacetwindowsEnabled=false\n' > $HOME/.config/kwinrc
echo 'unset DISPLAY; vblank_mode=0 timeout 1200 niri -c /tmp/n.kdl > /tmp/o/niri.log 2>&1' > /tmp/host.sh
KWIN_COMPOSE=O timeout 1260 dbus-run-session -- kwin_wayland --virtual --no-lockscreen --width 1280 --height 500 --exit-with-session "bash /tmp/host.sh" > /tmp/o/kwin.log 2>&1
echo "##### results"; cat /tmp/o/in.log; ls -la /tmp/o/core* 2>/dev/null | head
for l in /tmp/o/old-*.log /tmp/o/new-*.log; do echo "##### $l"; grep -vE "FileView|NotifyPic" $l | tail -n 8 | cut -c1-250; done
for c in $(ls /tmp/o/core.*q* 2>/dev/null | head -3); do echo "##### $c"; gdb -q -batch -ex "set debuginfod enabled off" -ex "bt 50" -ex "info threads" "$(command -v qs)" $c 2>&1 | grep -E "^#|signal|^[* ]+[0-9]" | cut -c1-230; done
true
