#!/usr/bin/env bash
# Diagnostics for #65 only (branch diag/issue-65, never merged).
set -u
export XDG_RUNTIME_DIR=/tmp/x; mkdir -p -m 700 $XDG_RUNTIME_DIR
export LIBGL_ALWAYS_SOFTWARE=1 USER=greg HOME=/tmp/h LC_ALL=C.UTF-8; mkdir -p $HOME/.local/state/facet /tmp/o $HOME/Desktop $HOME/.config
echo off > $HOME/.local/state/facet/wallpaper; touch $HOME/.local/state/facet/holidays-off
dnf5 -y -q install --setopt=install_weak_deps=False gdb wlrctl >/tmp/o/dnf.log 2>&1 || tail -5 /tmp/o/dnf.log
command -v wlrctl || { cat /tmp/o/dnf.log; dnf5 -q repoquery wlrctl ydotool; }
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
    Connections { target: ham.button; function onClicked() { ham.n += 1; } }
    Timer { running: ham.button !== null; repeat: true; interval: 10000; onTriggered: { var p = ham.button.mapToItem(null, ham.button.width / 2, ham.button.height / 2); console.info("CLICKS " + ham.n + " up=" + ham.taskbar.peekUp() + " button at " + p.x + "," + p.y); } }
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
cat > /tmp/mouse.py <<'P'
# a mouse: clicks the taskbar button on and off, wanders onto the previews, clicks there and beside them
import random, subprocess, sys, time
end = time.time() + float(sys.argv[1]); random.seed(int(sys.argv[2])); pos = [0, 0]
def w(*a): subprocess.run(["wlrctl", "pointer"] + [str(x) for x in a], stdout=subprocess.DEVNULL, stderr=sys.stdout)
def to(x, y):
    w("move", x - pos[0], y - pos[1]); pos[:] = [x, y]
def click(): w("click", "left")
def home():
    w("move", -9000, -9000); pos[:] = [0, 0]
import json
o = json.loads(subprocess.run(["niri", "msg", "--json", "focused-output"], capture_output=True, text=True).stdout)["logical"]
W, H = o["width"], o["height"]; print("screen", W, H, flush=True)
B = (368, H - 31); last = 0; k = 0
def card(): return random.randint(130, 600), H - random.randint(85, 230)
while time.time() < end:
    if time.time() - last > 8:
        last = time.time(); home(); to(*B)
        subprocess.run("facet-windows minimize \"$(python3 -c 'import json,os; print(\",\".join(w[\"id\"] for w in json.load(open(os.environ[\"XDG_RUNTIME_DIR\"]+\"/facet/windows.json\"))))')\"", shell=True, stdout=subprocess.DEVNULL)
    r = random.random(); k += 1
    if r < 0.62:
        to(*B); [click() or time.sleep(random.uniform(0, 0.14)) for _ in range(random.randint(1, 7))]
    elif r < 0.82: to(*card()); time.sleep(random.uniform(0, 0.4))
    elif r < 0.90: to(*card()); click()
    elif r < 0.95: to(random.randint(700, W - 20), random.randint(50, H - 120)); click(); time.sleep(random.uniform(0, 1.2))
    else: time.sleep(random.uniform(0.2, 1.3))
print("mouse rounds", k)
P
for t in old:threaded:1 old:basic:2 new:threaded:1 new:basic:2; do
    v=${t%%:*}; m=${t#*:}; seed=${m##*:}; m=${m%%:*}; l=/tmp/o/$v-$m.log
    QS_DISABLE_CRASH_HANDLER=1 QSG_RENDER_LOOP=$m WAYLAND_DEBUG=0 qs -p /tmp/v/$v/shell.qml > $l 2>&1 & p=$!
    sleep 8
    python3 /tmp/mouse.py 170 $seed & mp=$!
    for i in $(seq 175); do sleep 1; [ $i = 25 ] && ! grep -q "CLICKS [1-9]" $l && { echo "no clicks arrive"; break; }; kill -0 $p 2>/dev/null || break; kill -0 $mp 2>/dev/null || break; done
    echo "=== $v $m after ${i}s: $(kill -0 $p 2>/dev/null && echo alive || { wait $p; echo "DIED rc=$?"; }) | $(grep -o 'CLICKS.*' $l | tail -1)"
    kill $mp 2>/dev/null; kill -9 $p 2>/dev/null; sleep 1
done
timeout 5 niri msg action quit --skip-confirmation
IN
printf '[General]\ncount=1\nrules=1\n\n[1]\nDescription=niri\ntitle=niri\ntitlematch=2\ntypes=1\nfullscreen=true\nfullscreenrule=2\nnoborder=true\nnoborderrule=2\n' > $HOME/.config/kwinrulesrc
printf '[Plugins]\nfacetwindowsEnabled=false\n' > $HOME/.config/kwinrc
echo 'unset DISPLAY; vblank_mode=0 timeout 1200 niri -c /tmp/n.kdl > /tmp/o/niri.log 2>&1' > /tmp/host.sh
KWIN_COMPOSE=O timeout 1260 dbus-run-session -- kwin_wayland --virtual --no-lockscreen --width 1280 --height 500 --exit-with-session "bash /tmp/host.sh" > /tmp/o/kwin.log 2>&1
echo "##### results"; cat /tmp/o/in.log; ls -la /tmp/o/core* 2>/dev/null | head
for l in /tmp/o/old-*.log /tmp/o/new-*.log; do echo "##### $l"; grep -vE "FileView|NotifyPic" $l | tail -n 8 | cut -c1-250; done
for c in $(ls /tmp/o/core.*q* 2>/dev/null | head -3); do echo "##### $c"; gdb -q -batch -ex "set debuginfod enabled off" -ex "bt 50" -ex "info threads" "$(command -v qs)" $c 2>&1 | grep -E "^#|signal|^[* ]+[0-9]" | cut -c1-230; done
true
