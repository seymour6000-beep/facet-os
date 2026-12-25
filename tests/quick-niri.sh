#!/usr/bin/env bash
# Vertex 3.0 (Niri): real test of the desktop on Niri, run INSIDE the built image
# by CI. KWin gives a virtual 3440x1440 screen; Niri runs inside it (its window
# made to fill the screen) with Vertex's own settings; the Vertex shell runs in
# Niri. Every 3.0 piece is opened and a screenshot is taken with Niri's own
# screenshot (the only reliable way in CI). Fails on any QML error from Vertex's
# files or if Niri/the shell don't start.
#
# The screenshots are printed into the log between "VERTEX-SHOT-BEGIN name" and
# "VERTEX-SHOT-END" lines (base64 JPEG), because trial builds can't hand files
# back any other way.
# Usage (CI): podman run --rm -v ./tests:/t:ro IMAGE bash /t/smoke-niri.sh
set -u
export XDG_RUNTIME_DIR=/tmp/xdgn; mkdir -p -m 700 "$XDG_RUNTIME_DIR"
export LIBGL_ALWAYS_SOFTWARE=1 USER=greg HOME=/tmp/hn
mkdir -p "$HOME" /tmp/nshots /tmp/nout "$HOME/Desktop/Games"
# a few things on the desktop, like Greg's
printf '[Desktop Entry]\nName=Steam\nIcon=steam\nExec=steam\nType=Application\n' > "$HOME/Desktop/steam.desktop"
printf '[Desktop Entry]\nName=Google Chrome\nIcon=google-chrome\nExec=google-chrome\nType=Application\n' > "$HOME/Desktop/chrome.desktop"
touch "$HOME/Desktop/Notes.txt" "$HOME/Desktop/Screenshot.png"
python3 -m http.server 8766 --bind 127.0.0.1 --directory /t/fixtures > /tmp/fakeweather-n.log 2>&1 &
export FACET_WEATHER_URL=http://127.0.0.1:8766/open-meteo-amherst.json
export FACET_ALERTS_URL=http://127.0.0.1:8766/ec-alerts-amherst.json
export FACET_GEO_URL=http://127.0.0.1:8766/open-meteo-geocode-amherst.json
printf 'greg:x:1000:1000:Greg:/home/greg:/bin/bash\n' > /tmp/passwd-greg

# Niri: Vertex's settings, but without the sign-in helpers (no real session here)
# and with screenshots going to /tmp/nshots.
grep -vE '^spawn-at-startup|^screenshot-path' /usr/share/vertex/niri/config.kdl > /tmp/niri-test.kdl
cat >> /tmp/niri-test.kdl <<'EOF'
screenshot-path "/tmp/nshots/shot-%H%M%S.png"
spawn-at-startup "bash" "/tmp/inside.sh"
EOF
# grim for a second way to take screenshots (test only, never in Vertex itself)
timeout 120 dnf5 -y -q install --setopt=install_weak_deps=False grim > /tmp/nout/grim-install.log 2>&1 || echo "(grim not installed)"
niri validate -c /tmp/niri-test.kdl || { echo "SMOKE FAIL: test niri config invalid"; exit 1; }

# The live pictures in the window previews need a graphics card: without one, this nested
# Niri ends the shell's connection as soon as one is made ("zwp_linux_dmabuf_v1 … need at
# least 4"). A stand-in for the test only, so everything else about the previews is tested.
F=/usr/share/vertex/quickshell/facet
cat > $F/CopyStub.qml <<'EOF'
import QtQuick
Item { property var captureSource: null; property bool live: false; property bool paintCursor: false; property bool hasContent: false }
EOF
sed -i 's/ScreencopyView {/CopyStub {/' $F/WindowPeek.qml
grep -q "CopyStub {" $F/WindowPeek.qml || { echo "SMOKE FAIL: couldn't put the preview stand-in in place"; exit 1; }

cat > /tmp/inside.sh <<'IN'
#!/usr/bin/env bash
# runs inside Niri (WAYLAND_DISPLAY and NIRI_SOCKET are Niri's)
export QT_QPA_PLATFORM=wayland VERTEX_COMPOSITOR=niri FACET_SMOKE=1 FACET_WELCOME=0 FACET_SETUP=0 FACET_LIVE=0
export FACET_DEMO=1       # 5.1: the password window can be shown without a real question
export QT_WAYLAND_DECORATION=vertex vblank_mode=0 QT_QPA_PLATFORMTHEME=kde
# software drawing for the test PC (no GPU) and the still background, to keep it light
export QT_QUICK_BACKEND=software
# Vertex's own icons, as firstlogin sets them for you
kwriteconfig6 --file kdeglobals --group Icons --key Theme Facet 2>/dev/null
mkdir -p "$HOME/.local/state/facet"; echo off > "$HOME/.local/state/facet/wallpaper"
Q="qs -p /usr/share/vertex/quickshell/facet/shell.qml"
L=/tmp/nout/steps.log
step() { echo "== $*" >> $L; }
shot() {
    sleep "${2:-2}"
    before=$(ls /tmp/nshots | wc -l)
    timeout 15 niri msg action screenshot-screen --write-to-disk true --show-pointer false >> $L 2>&1 || echo "screenshot command rc=$?" >> $L
    for _ in $(seq 1 40); do [ "$(ls /tmp/nshots | wc -l)" -gt "$before" ] && break; sleep 0.25; done
    f=$(ls -t /tmp/nshots/shot-*.png 2>/dev/null | head -1)
    # second way: wlr-screencopy with grim (if it could be installed for the test)
    if [ -z "$f" ] && command -v grim >/dev/null; then
        timeout 15 grim "/tmp/nshots/shot-grim.png" >> $L 2>&1 && f=/tmp/nshots/shot-grim.png
    fi
    [ -n "$f" ] && mv "$f" "/tmp/nshots/$1.png" && echo "shot $1 ok" >> $L || echo "shot $1 MISSING" >> $L
}
# Greg's crash (#65): two minimised windows of one app, its button clicked very fast.
hammer() {
    dolphin --new-window "$HOME/Desktop" > /tmp/nout/dolphin-2.log 2>&1 &
    sleep 6
    ids=$(python3 -c 'import json, os; print(",".join(w["id"] for w in json.load(open(os.environ["XDG_RUNTIME_DIR"] + "/facet/windows.json")) if w["app"] == "org.kde.dolphin"))' 2>/dev/null)
    facet-windows minimize "$ids" >> $L 2>&1; sleep 3
    echo "$1 windows: $ids" >> $L
    $Q ipc call peeks hammer >> $L 2>&1; sleep 43
    kill -0 $qpid 2>/dev/null && echo "$1-ALIVE" >> $L || echo "$1-CRASHED" >> $L
    n=$(echo "$ids" | sed 's/.*,//; s/.*-0*\([0-9]*\)}/\1/')
    timeout 10 niri msg action close-window --id "$n" >> $L 2>&1; sleep 2
    facet-windows activate "${ids%%,*}" 0 0 >> $L 2>&1; sleep 3
}
step "outputs"; timeout 10 niri msg outputs >> $L 2>&1
step "version"; timeout 10 niri msg version >> $L 2>&1
$Q > /tmp/nout/qs.log 2>&1 &
qpid=$!
/usr/libexec/facet/windows.py > /tmp/nout/winsvc.log 2>&1 &
sleep 2
/usr/libexec/facet/niri-windows.py > /tmp/nout/niriwin.log 2>&1 &
sleep 12
step "ipc alive"; timeout 10 niri msg --json focused-output >> $L 2>&1; echo "rc=$?" >> $L
shot desktop 1
mkdir -p "$HOME/Pictures" "$HOME/Documents"; pic="$(ls /usr/share/wallpapers/*/contents/images/*.jpg | head -1)"; cp "$pic" "$HOME/Pictures/Cabin.jpg"
look() { for i in $(seq 1 ${1:-7}); do echo "t$i wins=$(timeout 5 niri msg --json windows | python3 -c 'import json,sys; print([(w["app_id"], w["is_focused"], w["title"]) for w in json.load(sys.stdin)])') answer=$(cat "$XDG_RUNTIME_DIR"/facet/pick-*/answer.json 2>/dev/null) procs=$(pgrep -fc PickerShell) ask=$(cat /tmp/nout/ask-*.log 2>/dev/null | tail -1)" >> $L; sleep 1; done; tail -n 12 "$XDG_RUNTIME_DIR"/facet/pick-*/log >> $L 2>/dev/null; }
step "Rise"
pic="$(ls /usr/share/wallpapers/*/contents/images/*.jpg | head -1)"
long="Heavy snow and strong winds from tonight until Friday afternoon. Travel may be dangerous on the highways, so plan extra time or stay home if you can."
notify-send -a YouTube -i "$pic" -A watch=Watch -A later=Later "Building a cabin in 30 days, start to finish" "Northwoods Builds" >> $L 2>&1 &
sleep 1; notify-send -a Gmail "Home Depot: your order is ready" "Pick it up today" >> $L 2>&1
notify-send -a YouTube -i "$pic" -A watch=Watch -A later=Later "Building a cabin in 30 days, start to finish" "Northwoods Builds" >> $L 2>&1 &
shot rise 3; $Q ipc call deck open >> $L 2>&1; shot rise-deck 2; $Q ipc call deck close >> $L 2>&1; shot rise-back 2; sleep 17; shot rise-gone 0
notify-send -u critical -a Weather "Storm warning for Halifax" "$long" >> $L 2>&1; shot rise-one 2; $Q ipc call notify close >> $L 2>&1
step "Open and Save windows (5.1): an app asks the desktop's own service"
# The first key of a new made-up keyboard can arrive as Escape (its number is Escape's on the
# normal layout), so each one starts with Shift, which does nothing here. And when its keys are
# the same as last time's, Niri doesn't tell a new window about them: picker() presses another one first.
enter() { wtype -k Shift_L -s 400 -k Return; }; esc() { wtype -k Shift_L -s 400 -k Escape; }
cat > /tmp/ask.py <<'PY'
import dbus, dbus.mainloop.glib, json, os, sys
from gi.repository import GLib
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus(); loop = GLib.MainLoop()
path = "/org/freedesktop/portal/desktop/request/%s/t1" % bus.get_unique_name()[1:].replace(".", "_")
def response(code, results):
    print("ANSWER", int(code), [str(u) for u in results.get("uris", [])], flush=True); loop.quit()
bus.add_signal_receiver(response, "Response", "org.freedesktop.portal.Request", None, path)
o = dbus.Interface(bus.get_object("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop"), "org.freedesktop.portal.FileChooser")
F = dbus.Array([("Pictures", [(dbus.UInt32(1), "image/*")]), ("All files", [(dbus.UInt32(0), "*")])], signature="(sa(us))")
opts = {"handle_token": "t1", "filters": F, "current_folder": dbus.ByteArray(os.environ["HOME"].encode() + b"/Pictures\0")}
if sys.argv[1] == "SaveFile": opts["current_name"] = "Cabin.jpg"
getattr(o, sys.argv[1])("", sys.argv[2], dbus.Dictionary(opts, signature="sv"))
GLib.timeout_add(90000, loop.quit); loop.run()
PY
pkill -f 'libexec/xdg-desktop-portal'; sleep 1
XDG_CURRENT_DESKTOP=niri:Vertex dbus-update-activation-environment WAYLAND_DISPLAY DISPLAY NIRI_SOCKET XDG_CURRENT_DESKTOP HOME XDG_RUNTIME_DIR PATH LIBGL_ALWAYS_SOFTWARE QT_QUICK_BACKEND >> $L 2>&1
python3 /tmp/ask.py OpenFile "Attach pictures" > /tmp/nout/ask-open.log 2>&1 &
sleep 9; shot picker-open 0
timeout 10 niri msg --json windows > /tmp/nout/windows-picker.json 2>&1
grep -q '"app_id":"vertex-picker"' /tmp/nout/windows-picker.json && echo "PICKER-WINDOW" >> $L
wtype -k Shift_L -s 400 -k End; sleep 1; enter; sleep 3; cat /tmp/nout/ask-open.log >> $L
grep -q "ANSWER 0 .*Pictures/Cabin.jpg" /tmp/nout/ask-open.log && echo "PICKER-OPEN-OK" >> $L
picker() { for _ in $(seq 1 30); do timeout 5 niri msg --json windows 2>/dev/null | grep -q '"app_id":"vertex-picker"' && { sleep 1.5; wtype -k Shift_L -k F15; sleep 0.5; return 0; }; sleep 1; done; echo "no picker window" >> $L; return 1; }
for try in 1 2 3 4 5; do
    python3 /tmp/ask.py SaveFile "Save picture" > /tmp/nout/ask-save.log 2>&1 &
    picker; enter; sleep 3                                # it's there already: "Replace it?"
    timeout 5 niri msg --json windows | grep -q '"app_id":"vertex-picker"' && [ ! -s /tmp/nout/ask-save.log ] && { echo "PICKER-ASKS-FIRST" >> $L; break; }
    echo "save, try $try: $(cat /tmp/nout/ask-save.log)" >> $L; grep -q "ANSWER 0" /tmp/nout/ask-save.log && break      # (saved without asking: a real fault)
done
shot picker-replace 0
esc; sleep 1; esc; sleep 3; cat /tmp/nout/ask-save.log >> $L
grep -q "ANSWER 1" /tmp/nout/ask-save.log && echo "PICKER-CANCEL-OK" >> $L
for try in 1 2 3 4 5; do
    python3 /tmp/ask.py SaveFile "Save picture" > /tmp/nout/ask-save2.log 2>&1 &
    picker; enter; sleep 3; enter; sleep 3; cat /tmp/nout/ask-save2.log >> $L
    grep -q "ANSWER 0" /tmp/nout/ask-save2.log && break
    esc; sleep 1; esc; sleep 2
done
grep -q "ANSWER 0 .*Pictures/Cabin.jpg" /tmp/nout/ask-save2.log && echo "PICKER-REPLACE-OK" >> $L
cat "$HOME/.local/state/facet/picker-problem" >> $L 2>/dev/null
# a KDE app's file window is Vertex's too
for try in 1 2 3 4 5; do
    PLASMA_INTEGRATION_USE_PORTAL=1 kdialog --getsavefilename "$HOME/Documents/plans.txt" > /tmp/nout/kde-pick.log 2>&1 &
    picker; [ $try = 1 ] && shot picker-save 0; enter; sleep 5; cat /tmp/nout/kde-pick.log >> $L
    grep -q "Documents/plans.txt" /tmp/nout/kde-pick.log && break
done
grep -q "Documents/plans.txt" /tmp/nout/kde-pick.log && echo "PICKER-KDE-OK" >> $L
pkill -f PickerShell.qml; pkill kdialog
step "password window (5.1)"
$Q ipc call password demo >> $L 2>&1; sleep 1; wtype "wrong-one"; shot password 1; enter; shot password-wrong 1
$Q ipc call password close >> $L 2>&1; sleep 1
# (there is no sign-in session here, so it can't take the job for real: this only shows it loads)
r="$($Q ipc call password registered 2>&1 | tail -1)"; echo "password helper registered here: $r" >> $L
case "$r" in true|false) echo "PASSWORD-WINDOW" >> $L ;; esac
step "Task Manager (5.2)"
setsid -f kdialog --title "Stuck app" --msgbox "Still here" > /dev/null 2>&1
vertex-tasks > /tmp/nout/tasks.log 2>&1 &
sleep 8; shot task-manager 0
timeout 10 niri msg --json windows | grep -q '"app_id":"vertex-tasks"' && echo "TASKS-WINDOW" >> $L
timeout 4 /usr/libexec/facet/tasks.py watch 1 > /tmp/nout/tasks.json 2>> $L
t=$(python3 -c 'import json; d=json.loads(open("/tmp/nout/tasks.json").readlines()[-1]); print(*[e for i in d["items"] if "dialog" in i["key"].lower() for e in i["end"]])' 2>> $L)
echo "ending: $t" >> $L; [ -n "$t" ] && /usr/libexec/facet/tasks.py end $t >> $L 2>&1; sleep 1
pgrep -x kdialog > /dev/null || echo "TASKS-END-OK" >> $L
python3 -c 'import json; d=json.loads(open("/tmp/nout/tasks.json").readlines()[-1]); print([(i["name"], i["kind"], i["n"]) for i in d["items"]])' >> $L 2>&1
pkill -f quickshell/facet-tasks; pkill kdialog; sleep 1
step "sign-in screen"
mkdir -p /tmp/gaccent; echo ember > /tmp/gaccent/greg
VERTEX_GREETER_TEST=1 VERTEX_GREETER_PASSWD=/tmp/passwd-greg VERTEX_GREETER_STATE=/tmp/gstate \
    VERTEX_GREETER_ACCENTS=/tmp/gaccent qs -p /usr/share/vertex/greeter/greeter.qml > /tmp/nout/greeter.log 2>&1 &
gpid=$!
shot sign-in 10
kill -0 $gpid 2>/dev/null && echo GREETER-ALIVE >> $L
kill $gpid 2>/dev/null
kill -0 $qpid 2>/dev/null && echo SHELL-ALIVE >> $L
kill $qpid 2>/dev/null
echo DONE >> $L
timeout 10 niri msg action quit --skip-confirmation
IN
mkdir -p /tmp/gstate/config /tmp/gstate/cache

# KWin: make Niri's window fill the virtual screen, no frame. KWin here is only
# the test's screen: its own Vertex taskbar script is switched off, so the
# taskbar list comes from Niri alone (on a real PC there is no KWin).
mkdir -p "$HOME/.config"
printf '[Plugins]\nfacetwindowsEnabled=false\n' > "$HOME/.config/kwinrc"
cat > "$HOME/.config/kwinrulesrc" <<'EOF'
[General]
count=1
rules=1

[1]
Description=niri fills the screen
title=niri
titlematch=2
types=1
fullscreen=true
fullscreenrule=2
noborder=true
noborderrule=2
EOF

cat > /tmp/host.sh <<'EOF'
#!/usr/bin/env bash
unset DISPLAY
# vblank_mode=0: nested Niri mustn't wait on KWin's frame callbacks (it hangs otherwise)
vblank_mode=0 RUST_LOG=niri=debug,smithay=warn timeout 1140 niri -c /tmp/niri-test.kdl > /tmp/nout/niri.log 2>&1
EOF
chmod +x /tmp/host.sh /tmp/inside.sh
for compose in O Q; do
    rm -f /tmp/nout/steps.log
    KWIN_COMPOSE=$compose timeout 1200 dbus-run-session -- kwin_wayland --virtual --no-lockscreen --width 3440 --height 1440 \
        --exit-with-session /tmp/host.sh > /tmp/nout/kwin-$compose.log 2>&1
    grep -q DONE /tmp/nout/steps.log 2>/dev/null && break
    echo "== niri under KWin ($compose) didn't finish; niri log:"; tail -15 /tmp/nout/niri.log
done

echo "== starts at sign-in on Niri (system-wide, then new accounts)"
for f in /etc/xdg/autostart/*.desktop /etc/skel/.config/autostart/*.desktop; do
    [ -f "$f" ] || continue
    grep -qE '^(Hidden=true|OnlyShowIn=)' "$f" && ! grep -qE '^OnlyShowIn=.*(niri|Vertex)' "$f" && continue
    grep -qE '^NotShowIn=.*(niri|Vertex)' "$f" && continue
    echo "AUTOSTART $f | $(grep -m1 '^Exec=' "$f") | $(grep -m1 -E '^(X-KDE-autostart-condition|TryExec|X-GNOME-Autostart-enabled)=' "$f")"
done
echo "== niri smoke steps"; cat /tmp/nout/steps.log 2>/dev/null
echo "== niri log (tail)"; grep -vE "login1|locale1|os error 2|^$|Caused by" /tmp/nout/niri.log 2>/dev/null | tail -40
echo "== snap"; python3 - <<'PY' 2>&1
import json
def lay(p):
    try:
        w = json.load(open(p))[0]
        l = w.get("layout") or {}
        return l.get("tile_pos_in_workspace_view"), l.get("window_size")
    except Exception as e:
        return str(e)
print("before ", lay("/tmp/nout/windows.json"))
print("snapped", lay("/tmp/nout/windows-snap.json"))
print("restore", lay("/tmp/nout/windows-restore.json"))
PY
echo "== taskbar windows on niri"; cat /tmp/nout/taskbar-windows.json 2>/dev/null; echo
python3 - <<'PY' 2>&1
import json
def load(p):
    try: return json.load(open(p))
    except Exception: return None
for name in ("windows", "windows-min", "windows-back"):
    w = load("/tmp/nout/%s.json" % name)
    print(name, [(x.get("app_id"), x.get("workspace_id"), x.get("is_floating")) for x in (w or [])])
a, b, c = (load("/tmp/nout/%s.json" % n) or [] for n in ("windows", "windows-min", "windows-back"))
if a and b and c:
    ws = lambda l: l[0].get("workspace_id")
    print("MINIMISE-OK" if ws(b) != ws(a) and ws(c) == ws(a) else "MINIMISE-BAD")
PY
python3 - <<'PY' 2>&1 | tee /tmp/nout/desks.txt
import json
def load(n):
    try: return json.load(open("/tmp/nout/%s.json" % n))
    except Exception: return []
def desk(n):
    # position of the desktop you're on, not counting the hidden one
    w = sorted((x for x in load(n) if x.get("name") != "vertex-hidden"), key=lambda x: x.get("idx", 0))
    return next((i + 1 for i, x in enumerate(w) if x.get("is_focused")), 0)
d2, d1 = desk("workspaces-desk2"), desk("workspaces-desk1")
print("DESKTOPS-OK" if (d2, d1) == (2, 1) else "DESKTOPS-BAD", d2, d1)
hid = [x.get("id") for x in load("workspaces-desk1") if x.get("name") == "vertex-hidden"]
a, b = load("windows-showdesk"), load("windows-showdesk-back")
ok = hid and a and b and all(x.get("workspace_id") == hid[0] for x in a) and all(x.get("workspace_id") != hid[0] for x in b)
print("SHOWDESK-OK" if ok else "SHOWDESK-BAD", hid, [x.get("workspace_id") for x in a], [x.get("workspace_id") for x in b])
PY
echo "== niri-windows bridge log"; tail -20 /tmp/nout/niriwin.log 2>/dev/null; tail -5 /tmp/nout/winsvc.log 2>/dev/null
echo "== workspaces"; cat /tmp/nout/workspaces.json 2>/dev/null; echo
echo "== quickshell (niri) problems"; grep -iE "error|warn|failed" /tmp/nout/qs.log | grep -v "^$" | head -40
echo "== how each shell ended"; for l in qs qs-holiday; do echo "-- $l"; tail -n 6 /tmp/nout/$l.log; done
for d in "$HOME"/.cache/quickshell/crashes/*/; do [ -d "$d" ] || continue; echo "== crash report $d"; ls "$d"; head -c 12000 "$d"/report.txt 2>/dev/null; done
echo "== fireworks"; grep -c "vertex-fireworks: burst" /tmp/nout/qs-holiday.log; grep -h "vertex-fireworks" /tmp/nout/qs-holiday.log /tmp/nout/qs.log | sort | uniq -c | sort -rn | head -8; grep -vE "Could not load icon|FileView|locale" /tmp/nout/qs-holiday.log | tail -15
echo "== holiday shell problems"; grep -iE "error|failed" /tmp/nout/qs-holiday.log | grep -v pipewire | head -15
echo "== sign-in screen problems"; grep -iE "error|warn|failed" /tmp/nout/greeter.log | head -20
echo "== Vertex Files problems"; grep -hiE "error|warn|failed" /tmp/nout/files.log /tmp/nout/files-a.log /tmp/nout/files-b.log | head -20
echo "== dolphin (frame plugin)"; grep -iE "decoration|vertex|error" /tmp/nout/dolphin.log | head -10

# screenshots into the log (JPEG, base64)
for f in /tmp/nshots/*.png; do
    [ -f "$f" ] || continue
    n=$(basename "$f" .png); j=/tmp/nshots/$n.jpg
    if command -v ffmpeg >/dev/null; then ffmpeg -loglevel error -y -i "$f" -q:v 4 "$j"
    elif command -v magick >/dev/null; then magick "$f" -quality 85 "$j"
    elif python3 -c 'import PIL' 2>/dev/null; then python3 -c 'import sys; from PIL import Image; Image.open(sys.argv[1]).convert("RGB").save(sys.argv[2], quality=85)' "$f" "$j"
    else j="$f"; fi
    echo "VERTEX-SHOT-BEGIN $n"; base64 -w 0 "$j"; echo; echo "VERTEX-SHOT-END"
    [ -d /shots ] && cp "$j" /shots/ 2>/dev/null
done

fail=0
# 3.0.1: no black-and-pink "missing icon" squares (Icon.qml falls back to a plain app icon)
python3 - > /tmp/nout/min.txt 2>&1 <<'PY'
import json
def load(p):
    try: return json.load(open(p))
    except Exception: return []
a, b, c = (load("/tmp/nout/%s.json" % n) for n in ("windows", "windows-min", "windows-back"))
ok = a and b and c and b[0].get("workspace_id") != a[0].get("workspace_id") and c[0].get("workspace_id") == a[0].get("workspace_id")
print("ok" if ok else "bad")
PY
grep -qx ok /tmp/nout/min.txt || { echo "SMOKE FAIL: minimise/restore through the taskbar didn't work on Niri"; fail=1; }
grep -q DESKTOPS-OK /tmp/nout/desks.txt || { echo "SMOKE FAIL: virtual desktops didn't switch"; fail=1; }
grep -q SHOWDESK-OK /tmp/nout/desks.txt || { echo "SMOKE FAIL: Show desktop didn't hide and bring back the windows"; fail=1; }
grep -q '"app_id":"vertex-files"' /tmp/nout/windows-vfiles.json || { echo "SMOKE FAIL: Vertex Files doesn't have its own taskbar name: $(head -c 400 /tmp/nout/windows-vfiles.json)"; fail=1; }
grep -q "^RELOCKED=true" /tmp/nout/steps.log || { echo "SMOKE FAIL: the lock screen didn't come back after the shell stopped while locked"; fail=1; }
grep -q "^UNLOCKED=false note=gone" /tmp/nout/steps.log || { echo "SMOKE FAIL: the lock left its note behind"; fail=1; }
grep -q FILES-ENDED /tmp/nout/steps.log || { echo "SMOKE FAIL: Vertex Files kept running after its window closed"; fail=1; }
grep -q "^GAMEPAD-ON" /tmp/nout/steps.log && grep -q "^GAMEPAD-OFF" /tmp/nout/steps.log || { echo "SMOKE FAIL: the controller reader didn't start and stop with Big screen"; fail=1; }
grep -q "^REPORT-PICTURE" /tmp/nout/steps.log || { echo "SMOKE FAIL: no screen picture for the quick report"; fail=1; }
grep -q "^PEEKS-ALIVE" /tmp/nout/steps.log && grep -q "^PEEKS-GPU-ALIVE" /tmp/nout/steps.log || { echo "SMOKE FAIL: the shell crashed when the window previews were clicked on and off fast (#65)"; fail=1; }
# (Quickshell starts itself again after a crash under the same process id: its log tells)
grep -hE "Further crash information|[Cc]rashed" /tmp/nout/qs.log /tmp/nout/qs-holiday.log | grep -q . && { echo "SMOKE FAIL: the shell crashed: $(grep -hE "Further crash information|[Cc]rashed" /tmp/nout/qs.log /tmp/nout/qs-holiday.log | head -3)"; fail=1; }
[ "$(cat /tmp/nout/qs.log /tmp/nout/qs-holiday.log | grep -c "PEEKS-DONE ok")" -ge 2 ] || { echo "SMOKE FAIL: the window previews weren't clicked: $(grep -h PEEKS-DONE /tmp/nout/qs*.log)"; fail=1; }
for t in "MOUSE-OK:Niri didn't take the mouse settings" "STARTUP-OK:adding a start-up app didn't work" "BACKUP-OK:saving and restoring settings didn't work" \
         "FILES-COPY-OK:copying between two Files windows didn't work" "FILES-CUT-OK:cutting between two Files windows didn't work" \
         "UNDO-RENAME-OK:undoing a rename in Files didn't work" "UNDO-TRASH-OK:undoing a delete in Files didn't work" "PASSWORD-OK:changing a password didn't work" \
         "EMOJI-OK:the emoji wasn't typed" "CLIPBOARD-KEPT:the emoji picker lost what was copied"; do
    grep -q "^${t%%:*}" /tmp/nout/steps.log || { echo "SMOKE FAIL: ${t#*:}"; fail=1; }
done
for ok in PICKER-WINDOW PICKER-OPEN-OK PICKER-CANCEL-OK PICKER-ASKS-FIRST PICKER-REPLACE-OK PICKER-KDE-OK PASSWORD-WINDOW TASKS-WINDOW TASKS-END-OK STORE-HOME-OK STORE-APP-OK STORE-SEARCH-OK STORE-GAMES-OK STORE-WINDOW; do grep -q "^$ok" /tmp/nout/steps.log || { echo "SMOKE FAIL: 5.1: $ok is missing"; fail=1; }; done
for ok in SNOW-PLACES-OK THEMES-OK STORM-OK; do grep -q "^$ok" /tmp/nout/steps.log || { echo "SMOKE FAIL: 4.3: $ok is missing"; fail=1; }; done
grep -q "snip rc=0" /tmp/nout/steps.log || { echo "SMOKE FAIL: the screenshot tool didn't open"; fail=1; }
grep -q DONE /tmp/nout/steps.log 2>/dev/null || { echo "SMOKE FAIL: the Niri test didn't finish"; fail=1; }
grep -q SHELL-ALIVE /tmp/nout/steps.log 2>/dev/null || { echo "SMOKE FAIL: the shell stopped on Niri"; fail=1; }
grep -q GREETER-ALIVE /tmp/nout/steps.log 2>/dev/null || { echo "SMOKE FAIL: the sign-in screen stopped"; fail=1; }
if grep -E "(/usr/share/vertex/[^ ]*\.qml)[^ ]*:[0-9]+" /tmp/nout/qs.log /tmp/nout/qs-holiday.log /tmp/nout/greeter.log /tmp/nout/files.log /tmp/nout/files-light.log /tmp/nout/files-a.log /tmp/nout/files-b.log /tmp/nout/tasks.log /tmp/nout/store.log /tmp/nout/store-app.log 2>/dev/null | grep -iE "error|unavailable|not a type|is not defined|cannot" | head -20 | grep -q .; then
    echo "SMOKE FAIL: QML problems on Niri:"
    grep -hE "(/usr/share/vertex/[^ ]*\.qml)[^ ]*:[0-9]+" /tmp/nout/qs.log /tmp/nout/qs-holiday.log /tmp/nout/greeter.log /tmp/nout/files.log /tmp/nout/files-light.log /tmp/nout/files-a.log /tmp/nout/files-b.log 2>/dev/null | grep -iE "error|unavailable|not a type|is not defined|cannot" | head -20
    fail=1
fi
[ "$fail" = 0 ] && echo "SMOKE OK: Vertex on Niri"
exit $fail
