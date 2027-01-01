#!/usr/bin/env bash
# Alloy 3.0 (Niri): real test of the desktop on Niri, run INSIDE the built image
# by CI. KWin gives a virtual 3440x1440 screen; Niri runs inside it (its window
# made to fill the screen) with Alloy's own settings; the Alloy shell runs in
# Niri. Every 3.0 piece is opened and a screenshot is taken with Niri's own
# screenshot (the only reliable way in CI). Fails on any QML error from Alloy's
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

# Niri: Alloy's settings, but without the sign-in helpers (no real session here)
# and with screenshots going to /tmp/nshots.
grep -vE '^spawn-at-startup|^screenshot-path' /usr/share/vertex/niri/config.kdl > /tmp/niri-test.kdl
cat >> /tmp/niri-test.kdl <<'EOF'
screenshot-path "/tmp/nshots/shot-%H%M%S.png"
spawn-at-startup "bash" "/tmp/inside.sh"
EOF
# grim for a second way to take screenshots (test only, never in Alloy itself)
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
# Alloy's own icons, as firstlogin sets them for you
kwriteconfig6 --file kdeglobals --group Icons --key Theme Facet 2>/dev/null
mkdir -p "$HOME/.local/state/facet"; echo farsun > "$HOME/.local/state/facet/wallpaper"
Q="qs -p /usr/share/vertex/quickshell/facet/shell.qml"
L=/tmp/nout/steps.log
# 3.2: as niri-startup does on a real PC, before anything else. Without it the phone link's service
# is started with no screen, crashes, and is started again every few seconds: hundreds of times.
XDG_CURRENT_DESKTOP=niri:Alloy dbus-update-activation-environment WAYLAND_DISPLAY DISPLAY NIRI_SOCKET XDG_CURRENT_DESKTOP HOME XDG_RUNTIME_DIR PATH LIBGL_ALWAYS_SOFTWARE QT_QUICK_BACKEND >> $L 2>&1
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
# 1.2: the desktop loads behind the sign-in screen, which has locked the session first
R="$XDG_RUNTIME_DIR/facet"; mkdir -p "$R"; rm -f "$R/shell-ready" "$R/early-locked"; : > "$R/early"
E="qs -p /usr/share/vertex/greeter/early.qml ipc call early"
FACET_CURTAIN_LOG=/tmp/nout/early.log /usr/libexec/facet/curtain & cpid=$!
for _ in $(seq 1 100); do [ -e "$R/early-locked" ] && break; sleep 0.1; done
[ "$($E locked 2>/dev/null | tail -1)" = true ] && echo EARLY-LOCKED >> $L || echo "EARLY-NOT-LOCKED" >> $L
$Q > /tmp/nout/qs.log 2>&1 &
qpid=$!
/usr/libexec/facet/windows.py > /tmp/nout/winsvc.log 2>&1 &
sleep 2
# 6.0: Alloy Core starts the taskbar bridge and the other helpers, as on a real PC
echo 0 > "$HOME/.local/state/facet/idle-screen"
echo 0 > "$HOME/.local/state/facet/idle-drive"        # or Night Drive covers the later screenshots
alloy-core run > /tmp/nout/niriwin.log 2>&1 &
sleep 12
[ -e "$R/shell-ready" ] && echo EARLY-LOADED >> $L          # the desktop is drawn behind the lock
shot early-sign-in 1
# what's typed goes to the password box, not to the desktop, even with Start's search box open behind it
$Q ipc call launcher open >> $L 2>&1; sleep 2; wtype -d 60 "leak" >> $L 2>&1; sleep 1
[ -z "$($Q ipc call launcher shown 2>/dev/null | tail -1 | grep leak)" ] && echo "EARLY-KEYS-OK" >> $L || echo "EARLY-KEYS-LEAK" >> $L
$Q ipc call launcher close >> $L 2>&1
pkill -f greeter/early.qml; sleep 6                          # it stops (a crash): still locked, and back again
[ "$($E locked 2>/dev/null | tail -1)" = true ] && [ -e "$R/early" ] && echo EARLY-BACK >> $L || echo "EARLY-NOT-BACK" >> $L
$E pass >> $L 2>&1; for _ in $(seq 1 20); do kill -0 $cpid 2>/dev/null || { echo EARLY-GONE >> $L; break; }; sleep 0.5; done
[ -e "$R/early" ] && echo EARLY-FLAG-LEFT >> $L
step "ipc alive"; timeout 10 niri msg --json focused-output >> $L 2>&1; echo "rc=$?" >> $L
shot desktop 1
step "desktop menu"; $Q ipc call taskbarmenu desktop >> $L 2>&1; shot desktop-menu 2; $Q ipc call taskbarmenu close >> $L 2>&1
step "start menu"; $Q ipc call launcher open >> $L 2>&1; shot start-menu; $Q ipc call launcher close >> $L 2>&1
step "control deck"; $Q ipc call deck open >> $L 2>&1; shot control-deck; $Q ipc call deck close >> $L 2>&1
step "settings display"; $Q ipc call settings page display >> $L 2>&1; shot settings-display 3; $Q ipc call settings close >> $L 2>&1
step "Settings lifted, then Start takes over (5.5.0)"; $Q ipc call settings page about >> $L 2>&1; shot settings-about 3
$Q ipc call launcher open >> $L 2>&1; shot settings-then-start 2; $Q ipc call launcher close >> $L 2>&1; $Q ipc call settings close >> $L 2>&1
step "accent colour (3.1.0)"; echo ember > "$HOME/.local/state/facet/accent"; sleep 2
$Q ipc call settings page look >> $L 2>&1; shot settings-accent-ember 3; $Q ipc call settings close >> $L 2>&1
$Q ipc call launcher open >> $L 2>&1; shot start-menu-ember 2; $Q ipc call launcher close >> $L 2>&1
echo farsun > "$HOME/.local/state/facet/accent"; sleep 2
step "taskbar page"
$Q ipc call settings page taskbar >> $L 2>&1; shot settings-taskbar 3; $Q ipc call settings close >> $L 2>&1
step "notifications"; $Q ipc call notify open >> $L 2>&1; shot notifications 2; $Q ipc call notify close >> $L 2>&1
# 1.0.1: they go by themselves
notify-send -a Gmail "One" "a" >> $L 2>&1; notify-send -u critical -t 0 -a Steam "Two" "b" >> $L 2>&1; sleep 1
c1="$($Q ipc call notify count 2>/dev/null | tail -1)"; sleep 12; c2="$($Q ipc call notify count 2>/dev/null | tail -1)"
[ "${c1:-0}" -ge 2 ] && [ "$c2" = 0 ] && echo "NOTIFY-LEAVES-OK" >> $L || echo "NOTIFY-LEAVES-WRONG $c1 then $c2" >> $L
step "Rise with a thumbnail (5.4.0)"
pic="$(ls /usr/share/wallpapers/*/contents/images/*.jpg 2>/dev/null | head -1)"
notify-send -a YouTube -i "$pic" -A watch=Watch -A later=Later "Building a cabin in 30 days, start to finish" "Northwoods Builds · just uploaded" >> $L 2>&1 &
sleep 1; notify-send -a Gmail "Home Depot: your order is ready" "Pick it up today" >> $L 2>&1
notify-send -a YouTube -i "$pic" -A watch=Watch -A later=Later "Building a cabin in 30 days, start to finish" "Northwoods Builds · just uploaded" >> $L 2>&1 &
shot notifications-rise 2; $Q ipc call notify close >> $L 2>&1
step "answer a message from its card (2.7)"
if command -v dbus-monitor > /dev/null; then dbus-monitor --session "interface='org.freedesktop.Notifications',member='NotificationReplied'"; else busctl --user monitor org.freedesktop.Notifications; fi > /tmp/nout/replied.log 2>&1 & replied=$!
notify-send -a Aphelion -i "$pic" -A open=Open -A show="Show in Files" "Clip saved" "Last 30 seconds of Forza Horizon 5, in Videos, Clips" >> $L 2>&1 &
sleep 0.5; notify-send -a "KDE Connect" -h string:x-kde-display-appname:Messages -h string:x-kde-origin-name:Pixel -A inline-reply=Reply "Sam Keller" "Running ten minutes late. Can you save me a seat near the front?" >> $L 2>&1 &
sleep 1; echo "NOTE-KEYBOARD $(niri msg --json layers 2>/dev/null | python3 -c 'import json,sys; print(" ".join(l["keyboard_interactivity"] for l in json.load(sys.stdin) if l["namespace"] == "vertex-notifications"))' 2>&1)" >> $L
shot notifications-reply 1
$Q ipc call notify close >> $L 2>&1        # (the picture just taken sends one too, and the first message's 5 seconds may be over)
notify-send -a "KDE Connect" -A inline-reply=Reply "Sam Keller" "Are you there?" >> $L 2>&1 &
sleep 1; echo "NOTE-REPLY $($Q ipc call notify reply 'On my way' 2>/dev/null | tail -n 1)" >> $L; sleep 1; kill $replied 2>/dev/null
grep -q "On my way" /tmp/nout/replied.log && echo "NOTE-REPLIED-OK" >> $L || { echo "NOTE-REPLIED-WRONG" >> $L; tail -5 /tmp/nout/replied.log >> $L; }
$Q ipc call notify close >> $L 2>&1
step "volume"; $Q ipc call osd open >> $L 2>&1; shot volume 1; $Q ipc call osd close >> $L 2>&1
step "storm warning (4.4.1)"
$Q ipc call weather refresh >> $L 2>&1; sleep 4; facet-weather alerts | head -c 400 >> $L; echo >> $L
facet-weather alerts | grep -q "Snowfall warning" && echo "STORM-OK" >> $L
$Q ipc call weather open >> $L 2>&1; shot storm-warning 3; $Q ipc call weather close >> $L 2>&1; $Q ipc call notify close >> $L 2>&1
step "power & sleep page (3.4.0)"; $Q ipc call settings page power >> $L 2>&1; shot settings-power 3; $Q ipc call settings close >> $L 2>&1
step "file search in Start (3.6.0)"
mkdir -p "$HOME/Documents"; : > "$HOME/Documents/Budget 2026.xlsx"; : > "$HOME/Documents/Budget notes.txt"
shown() { $Q ipc call launcher shown 2>/dev/null | tail -1; }        # (Quickshell can print a warning first)
$Q ipc call launcher search budget >> $L 2>&1; shot start-search 3
[ "$(shown)" = budget ] && echo "START-SEARCH-OK" >> $L || echo "START-SEARCH-WRONG got=$(shown)" >> $L
$Q ipc call launcher close >> $L 2>&1; sleep 2
# a real keyboard, twice: Start as it opens, and again
for n in 1 2; do
    for try in 1 2 3; do        # (a busy test machine can hold a key down too long: "fileeees")
        $Q ipc call launcher toggle >> $L 2>&1; sleep 2; wtype -d 60 "files" >> $L 2>&1; sleep 2
        [ "$(shown)" = files ] || [ $try = 3 ] && break
        echo "start keys: once more (got $(shown))" >> $L; $Q ipc call launcher close >> $L 2>&1; sleep 2
    done
    [ "$(shown)" = files ] && echo "START-KEYS-OK $n" >> $L || echo "START-KEYS-WRONG $n got=$(shown)" >> $L
    [ $n = 1 ] && shot start-typed 0
    $Q ipc call launcher close >> $L 2>&1; sleep 1
done
step "start menu with games and recent files (3.12.0)"
ST="$HOME/.local/share/Steam"; mkdir -p "$ST/steamapps" "$ST/userdata/1/config" "$ST/appcache/librarycache"
pic="$(ls /usr/share/wallpapers/*/contents/images/*.jpg 2>/dev/null | head -1)"
printf '"libraryfolders"\n{\n\t"0"\n\t{\n\t\t"path"\t"%s"\n\t}\n}\n' "$ST" > "$ST/steamapps/libraryfolders.vdf"
apps=""; n=0
for g in "1551360:Forza Horizon 5" "892970:Valheim" "252950:Rocket League" "1091500:Cyberpunk 2077"; do
  id="${g%%:*}"; name="${g#*:}"; n=$((n+1))
  printf '"AppState"\n{\n\t"appid"\t"%s"\n\t"name"\t"%s"\n}\n' "$id" "$name" > "$ST/steamapps/appmanifest_$id.acf"
  [ -n "$pic" ] && cp "$pic" "$ST/appcache/librarycache/${id}_library_600x900.jpg"
  apps="$apps\t\t\t\t\t\"$id\"\n\t\t\t\t\t{\n\t\t\t\t\t\t\"LastPlayed\"\t\"$(( $(date +%s) - n*86400 ))\"\n\t\t\t\t\t}\n"
done
printf "\"UserLocalConfigStore\"\n{\n\t\"Software\"\n\t{\n\t\t\"Valve\"\n\t\t{\n\t\t\t\"Steam\"\n\t\t\t{\n\t\t\t\t\"apps\"\n\t\t\t\t{\n$apps\t\t\t\t}\n\t\t\t}\n\t\t}\n\t}\n}\n" > "$ST/userdata/1/config/localconfig.vdf"
facet-steam-recent --limit 4 >> $L 2>&1
$Q ipc call launcher open >> $L 2>&1; shot start-menu-games 3; $Q ipc call launcher close >> $L 2>&1
step "big screen (4.1)"
facet-steam-recent --all --limit 60 >> $L 2>&1
$Q ipc call bigscreen open >> $L 2>&1; shot big-screen 4
pgrep -f libexec/facet/gamepad.py >/dev/null && echo "GAMEPAD-ON" >> $L
$Q ipc call bigscreen close >> $L 2>&1; sleep 2
pgrep -f libexec/facet/gamepad.py >/dev/null && echo "GAMEPAD-LEFT-ON" >> $L || echo "GAMEPAD-OFF" >> $L
step "quick report (4.1)"
WAYLAND_DISPLAY="$WAYLAND_DISPLAY" facet-report quick >> $L 2>&1; shot report-quick 2
ls -l "$XDG_RUNTIME_DIR/facet/report" >> $L 2>&1; ls "$XDG_RUNTIME_DIR"/facet/report/screen-*.jpg >/dev/null 2>&1 && echo "REPORT-PICTURE" >> $L
$Q ipc call report close >> $L 2>&1
printf '{"items": [{"number": 72, "title": "Sound: No sound from my headset", "when": %s, "state": "sent", "version": ""}, {"number": 65, "title": "The Alloy desktop crashed", "when": %s, "state": "fixed", "version": "4.0.1"}], "checked": 0, "seeded": true}' "$(date +%s)" "$(( $(date +%s) - 90000 ))" > "$HOME/.local/state/facet/reports.json"
FACET_GITHUB_API= $Q ipc call report list >> $L 2>&1; shot reports-list 4; $Q ipc call report close >> $L 2>&1
mv "$ST" /tmp/steam-kept
step "storage page (3.6.0)"; $Q ipc call settings page storage >> $L 2>&1; shot settings-storage 4; $Q ipc call settings close >> $L 2>&1
step "new settings pages (3.5.0)"
echo on > "$HOME/.local/state/facet/clock24"; sleep 1
for pg in bluetooth keyboard apps time access; do
    $Q ipc call settings page $pg >> $L 2>&1; shot settings-$pg 3
done
$Q ipc call settings close >> $L 2>&1
shot clock-24h 0
rm -f "$HOME/.local/state/facet/clock24"
step "clipboard (3.4.0)"
printf 'Meet at 7 at the rink' | /usr/libexec/facet/clipboard.py store text
printf 'https://github.com/seymour6000-beep/facet-os' | /usr/libexec/facet/clipboard.py store text
$Q ipc call clipboard open >> $L 2>&1; shot clipboard 2; $Q ipc call clipboard close >> $L 2>&1
step "desktop spots (3.4.0)"
printf '{"steam.desktop": [3, 2]}' > "$HOME/.local/state/facet/desktop-spots.json"
/usr/libexec/facet/desktop-items.py newfolder >> $L 2>&1
sleep 5; shot desktop-moved 0
step "touch and tablet (6.3.0)"
says() { $Q ipc call "$@" 2>/dev/null | tail -1; }      # (qs prints a note about the language first)
export VT="$XDG_RUNTIME_DIR/vertex-tablet.json"
echo '{"touch": true, "keyboard": false, "tablet": true, "keys": true, "swipe": true}' > "$VT"; sleep 3
$Q ipc call settings page tablet >> $L 2>&1; shot settings-tablet 3; $Q ipc call settings close >> $L 2>&1
$Q ipc call launcher open >> $L 2>&1; sleep 4
[ "$(says keyboard open)" = true ] && echo "OSK-OPENS-OK" >> $L || echo "OSK-OPENS-WRONG field=$(says keyboard field)" >> $L
$Q ipc call keyboard type "Héllo" >> $L 2>&1; sleep 2; shot tablet-start-typing 1
[ "$(says launcher typed)" = "Héllo" ] && echo "OSK-TYPES-OK" >> $L || echo "OSK-TYPES-WRONG got=$(says launcher typed)" >> $L
$Q ipc call launcher close >> $L 2>&1; sleep 2
[ "$(says keyboard open)" = false ] && echo "OSK-CLOSES-OK" >> $L || echo "OSK-CLOSES-WRONG" >> $L
$Q ipc call deck open >> $L 2>&1; shot tablet-deck 2; $Q ipc call deck close >> $L 2>&1
rm -f "$VT"; sleep 2; shot desktop-after-tablet 1
step "power"; $Q ipc call power open >> $L 2>&1; shot power-menu; $Q ipc call power close >> $L 2>&1

step "files with the Alloy frame"
dolphin "$HOME" > /tmp/nout/dolphin.log 2>&1 &
sleep 8
timeout 10 niri msg --json windows > /tmp/nout/windows.json 2>&1
cat "$XDG_RUNTIME_DIR/facet/windows.json" > /tmp/nout/taskbar-windows.json 2>&1
shot files 2
# minimise through the taskbar path, then bring it back
id=$(python3 -c 'import json; w=json.load(open("/tmp/nout/taskbar-windows.json")); print(w[0]["id"] if w else "")' 2>/dev/null)
if [ -n "$id" ]; then
    facet-windows activate "$id" 0 0 >> $L 2>&1; sleep 4
    timeout 10 niri msg --json windows > /tmp/nout/windows-min.json 2>&1
    facet-windows activate "$id" 0 0 >> $L 2>&1; sleep 4
    timeout 10 niri msg --json windows > /tmp/nout/windows-back.json 2>&1
    timeout 10 niri msg --json workspaces > /tmp/nout/workspaces.json 2>&1
fi
step "taskbar with an open app (4.0)"; shot taskbar-open-app 1
step "window previews clicked on and off very fast (4.0.1, #65)"
hammer PEEKS
step "virtual desktops (4.0)"
facet-windows desk - 2 >> $L 2>&1; sleep 2
timeout 10 niri msg --json workspaces > /tmp/nout/workspaces-desk2.json 2>&1
facet-windows desk - 1 >> $L 2>&1; sleep 2
timeout 10 niri msg --json workspaces > /tmp/nout/workspaces-desk1.json 2>&1
step "show desktop (4.0)"
facet-windows showdesktop - >> $L 2>&1; sleep 2
timeout 10 niri msg --json windows > /tmp/nout/windows-showdesk.json 2>&1
facet-windows showdesktop - >> $L 2>&1; sleep 2
timeout 10 niri msg --json windows > /tmp/nout/windows-showdesk-back.json 2>&1
step "snap (3.3.0)"
timeout 10 niri msg action focus-window --id "$(python3 -c 'import json; w=json.load(open("/tmp/nout/windows.json")); print(w[0]["id"])' 2>/dev/null)" >> $L 2>&1
vertex-snap left >> $L 2>&1; sleep 2
timeout 10 niri msg --json windows > /tmp/nout/windows-snap.json 2>&1
echo "SNAP-ALONE $($Q ipc call snap beside 2>/dev/null | tail -n 1)" >> $L
shot snap-left 1
# 2.4: what goes beside it, the layouts, and a window dragged to the edge as Niri tells it (its own drags need a real mouse)
konsole > /dev/null 2>&1 & sleep 5
sn="$(python3 -c 'import json; w=json.load(open("/tmp/nout/windows.json")); print(w[0]["id"])' 2>/dev/null)"
timeout 10 niri msg action focus-window --id "$sn" >> $L 2>&1; vertex-snap restore >> $L 2>&1; sleep 1; vertex-snap left >> $L 2>&1
# (3.2: until it's there: on a busy test machine two seconds were too few)
for _ in $(seq 1 12); do sleep 1; sb="$($Q ipc call snap beside 2>/dev/null | tail -n 1)"; case "$sb" in [1-9]*) break;; esac; done; echo "SNAP-BESIDE $sb" >> $L; shot snap-beside 1; wtype -k Escape; sleep 1
vertex-snap menu >> $L 2>&1; shot snap-layouts 2; wtype -k Escape; sleep 1
say() { python3 -c 'import os, socket, sys; s = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM); s.sendto("\t".join(sys.argv[1:]).encode(), os.environ["XDG_RUNTIME_DIR"] + "/facet/drag.sock")' "$@" >> $L 2>&1; }
out="$(timeout 10 niri msg --json focused-output | python3 -c 'import json, sys; print(json.load(sys.stdin)["name"])')"
say move "$sn" 1720 300 "$out"; say move "$sn" 1720 30 "$out"; say move "$sn" 1722 60 "$out"; shot snap-dragging 1
say drop "$sn" 3438 700 "$out"
for _ in $(seq 1 12); do sleep 1; sd="$(timeout 10 niri msg --json windows | python3 -c 'import json, sys; w = [w for w in json.load(sys.stdin) if w["id"] == int(sys.argv[1])][0]["layout"]; ok = w["window_size"] == [1720, 1378] and [round(v) for v in w["tile_pos_in_workspace_view"]] == [1720, 0]; print("SNAP-DRAG-OK" if ok else "SNAP-DRAG-WRONG %s" % w)' "$sn" 2>&1)"; [ "$sd" = SNAP-DRAG-OK ] && break; done; echo "$sd" >> $L
wtype -k Escape; pkill konsole; sleep 1
for c in left right; do facet-look bar clock $c; sleep 1; shot taskbar-clock-$c 1; done; facet-look bar clock center
$Q ipc call settings page snapping >> $L 2>&1; shot settings-snapping 3; $Q ipc call settings close >> $L 2>&1; timeout 10 niri msg action focus-window --id "$sn" >> $L 2>&1
vertex-snap restore >> $L 2>&1; sleep 2
timeout 10 niri msg --json windows > /tmp/nout/windows-restore.json 2>&1
pkill dolphin; sleep 1

step "Alloy Files (4.0)"
mkdir -p "$HOME/Pictures" "$HOME/Music" "$HOME/Videos" "$HOME/Downloads"
[ -n "$pic" ] && cp "$pic" "$HOME/Pictures/Cabin.jpg"
facet-files "$HOME" > /tmp/nout/files.log 2>&1 &
sleep 5; shot vertex-files 1
timeout 10 niri msg --json windows > /tmp/nout/windows-vfiles.json 2>&1
# closing its window must end it, too
vf=$(python3 -c 'import json; print([w["id"] for w in json.load(open("/tmp/nout/windows-vfiles.json")) if w["app_id"] == "vertex-files"][0])' 2>/dev/null)
[ -n "$vf" ] && timeout 10 niri msg action close-window --id "$vf" >> $L 2>&1
sleep 4; pgrep -f quickshell/facet-files >/dev/null && echo "FILES-STILL-RUNNING" >> $L || echo "FILES-ENDED" >> $L
pkill -f quickshell/facet-files; sleep 1
step "new pages (4.2)"
# Settings > Mouse: the real Niri has to take the file it makes
ST2="$HOME/.local/state/facet"; echo -20 > $ST2/mouse-speed; echo 150 > $ST2/mouse-scroll; echo left > $ST2/mouse-buttons
/usr/libexec/facet/niri-config >> $L 2>&1
grep -q "accel-speed -0.20" "$HOME/.config/vertex/niri.kdl" && grep -q "scroll-factor 1.50" "$HOME/.config/vertex/niri.kdl" && grep -q "left-handed" "$HOME/.config/vertex/niri.kdl" \
    && niri validate -c "$HOME/.config/vertex/niri.kdl" >> $L 2>&1 && echo "MOUSE-OK" >> $L
rm -f $ST2/mouse-speed $ST2/mouse-scroll $ST2/mouse-buttons
mkdir -p "$HOME/.local/share/applications"
printf '[Desktop Entry]\nType=Application\nName=Steam\nIcon=steam\nExec=steam %%U\n' > "$HOME/.local/share/applications/steam.desktop"
facet-system startup steam.desktop on >> $L 2>&1
grep -q "^Exec=steam -silent" "$HOME/.config/autostart/steam.desktop" && echo "STARTUP-OK" >> $L
# Settings > Backup, with every real tool: save, change, restore
facet-look accent ember >> $L 2>&1; facet-look bar clock left >> $L 2>&1
/usr/libexec/facet/backup.py save > /tmp/nout/backup-save.json 2>> $L
facet-look accent farsun >> $L 2>&1; facet-look bar clock right >> $L 2>&1; rm -f "$HOME/.config/autostart/steam.desktop"
/usr/libexec/facet/backup.py restore "$(python3 -c 'import json; print(json.load(open("/tmp/nout/backup-save.json"))["path"])')" > /tmp/nout/backup-restore.json 2>> $L
cat /tmp/nout/backup-save.json /tmp/nout/backup-restore.json >> $L
[ "$(facet-look accent status)" = ember ] && facet-look bar status | grep -qx clock=left && [ -f "$HOME/.config/autostart/steam.desktop" ] && echo "BACKUP-OK" >> $L
facet-look accent farsun >> $L 2>&1; facet-look bar clock center >> $L 2>&1; sleep 1
for pg in mouse startup backup; do $Q ipc call settings page $pg >> $L 2>&1; shot settings-$pg 3; done
$Q ipc call settings close >> $L 2>&1
step "emoji picker (4.2)"
$Q ipc call emoji open >> $L 2>&1; shot emoji 3; $Q ipc call emoji search truck >> $L 2>&1; shot emoji-search 2; $Q ipc call emoji close >> $L 2>&1; sleep 1
step "copy and paste between two Files windows, with real keys (4.2)"
A="$HOME/Documents/from"; B="$HOME/Documents/to"; mkdir -p "$A" "$B"; echo one > "$A/one.txt"; echo two > "$A/two.txt"
facet-files "$A" > /tmp/nout/files-a.log 2>&1 &
sleep 6
# (3.2: until Files says both were copied, as with cutting below)
for _ in 1 2 3 4 5; do
    wtype -M ctrl a -m ctrl; sleep 0.7; wtype -M ctrl c -m ctrl; sleep 1.5
    n=$(python3 -c 'import json, sys; c = json.load(open(sys.argv[1])); print(0 if c["cut"] else len(c["paths"]))' "$XDG_RUNTIME_DIR/facet/files-clip.json" 2>/dev/null)
    [ "$n" = 2 ] && break; echo "copy: once more (it had ${n:-nothing})" >> $L; sleep 3
done
facet-files "$B" > /tmp/nout/files-b.log 2>&1 &
sleep 6; shot files-to-paste 0
wtype -M ctrl v -m ctrl; for _ in $(seq 1 16); do sleep 0.5; [ -s "$B/one.txt" ] && [ -s "$B/two.txt" ] && break; done; sleep 1
[ "$(cat "$B/one.txt" "$B/two.txt" 2>/dev/null | tr '\n' ' ')" = "one two " ] && [ -f "$A/one.txt" ] && echo "FILES-COPY-OK" >> $L
# cut in the second window, paste in the first (its copies get a new name there)
# (6.4: until Files says it was cut: on a slow test machine a key press can come too early)
for _ in 1 2 3 4; do
    wtype -M ctrl a -m ctrl; sleep 0.7; wtype -M ctrl x -m ctrl; sleep 1.5
    # (2.6.1: both of them: a window that is still drawing the first file has only that one to select)
    n=$(python3 -c 'import json, sys; c = json.load(open(sys.argv[1])); print(len(c["paths"]) if c["cut"] else 0)' "$XDG_RUNTIME_DIR/facet/files-clip.json" 2>/dev/null)
    [ "$n" = 2 ] && break; echo "cut: once more (it had ${n:-nothing})" >> $L; sleep 3
done
fa=$(timeout 10 niri msg --json windows | python3 -c 'import json, sys; print([w["id"] for w in json.load(sys.stdin) if w["app_id"] == "vertex-files" and w["title"].startswith("from")][0])' 2>> $L)
timeout 10 niri msg action focus-window --id "$fa" >> $L 2>&1; sleep 1.5
wtype -M ctrl v -m ctrl; for _ in $(seq 1 16); do sleep 0.5; [ -z "$(ls -A "$B")" ] && break; done; sleep 1
[ -z "$(ls -A "$B")" ] && [ "$(ls "$A" | wc -l)" = 4 ] && echo "FILES-CUT-OK" >> $L
ls -R "$HOME/Documents/from" "$HOME/Documents/to" >> $L; cat "$XDG_RUNTIME_DIR/facet/files-clip.json" >> $L
# an emoji, typed into a real text field: rename one.txt
pasted() { timeout 10 wl-paste --no-newline 2>/dev/null; }          # (a slow test machine can take a while to hand it over)
printf 'what I copied' | wl-copy > /dev/null 2>&1; for _ in $(seq 1 10); do sleep 0.5; [ "$(pasted)" = "what I copied" ] && break; done
for try in 1 2 3; do          # (6.4: a slow test machine needs a moment before the rename box takes the keys)
    wtype -k Escape; sleep 0.5; wtype -k Home; sleep 0.5; wtype -k F2; sleep $((try + 1))
    /usr/libexec/facet/emoji.py type "🚚" >> $L 2>&1; echo "emoji rc=$?" >> $L; sleep 1; wtype -k Return; sleep 2
    ls "$A" | grep -q "🚚" && break; echo "emoji: once more" >> $L
done
ls "$A" >> $L; ls "$A" | grep -q "🚚" && echo "EMOJI-OK" >> $L
for _ in 1 2 3; do kept="$(pasted)"; [ "$kept" = "what I copied" ] && break; sleep 1; done
[ "$kept" = "what I copied" ] && echo "CLIPBOARD-KEPT" >> $L || echo "CLIPBOARD-LOST: '$kept'" >> $L
# 4.5: Ctrl+Z puts the old name back, then Delete and Ctrl+Z bring a file back from the Trash
wtype -M ctrl z -m ctrl; for _ in $(seq 1 12); do sleep 0.5; ls "$A" | grep -q "🚚" || break; done
ls "$A" | grep -q "🚚" || { [ "$(ls "$A" | wc -l)" = 4 ] && echo "UNDO-RENAME-OK" >> $L; }
wtype -k Escape; sleep 0.5; wtype -k Home; sleep 0.5; wtype -k Delete; for _ in $(seq 1 12); do sleep 0.5; [ "$(ls "$A" | wc -l)" = 3 ] && break; done; sleep 1; ls "$A" >> $L
if [ "$(ls "$A" | wc -l)" = 3 ]; then
    shot files-undo 0; wtype -M ctrl z -m ctrl; for _ in $(seq 1 12); do sleep 0.5; [ "$(ls "$A" | wc -l)" = 4 ] && break; done
    [ "$(ls "$A" | wc -l)" = 4 ] && echo "UNDO-TRASH-OK" >> $L
fi
pkill -f quickshell/facet-files; sleep 1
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
XDG_CURRENT_DESKTOP=niri:Alloy dbus-update-activation-environment WAYLAND_DISPLAY DISPLAY NIRI_SOCKET XDG_CURRENT_DESKTOP HOME XDG_RUNTIME_DIR PATH LIBGL_ALWAYS_SOFTWARE QT_QUICK_BACKEND >> $L 2>&1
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
# a KDE app's file window is Alloy's too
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
step "Store (5.3), with the real Flathub"
timeout 40 /usr/libexec/facet/store.py home > /tmp/nout/store-home.json 2>> $L
python3 -c 'import json; d=json.load(open("/tmp/nout/store-home.json")); print("store home:", {k: len(d[k] or []) for k in d} if "error" not in d else d); print("STORE-HOME-OK") if len(d.get("popular", [])) > 8 else None' >> $L 2>&1
timeout 30 /usr/libexec/facet/store.py app org.videolan.VLC | tee /tmp/nout/store-vlc.json | head -c 700 >> $L; echo >> $L
python3 -c 'import json; d=json.load(open("/tmp/nout/store-vlc.json")); print("STORE-APP-OK") if d["name"] and d["shots"] and d["download"] and d["text"] else None' >> $L 2>&1
timeout 30 /usr/libexec/facet/store.py search "music player" | python3 -c 'import json, sys; d=json.load(sys.stdin); print("search:", [a["name"] for a in d["apps"][:5]]); print("STORE-SEARCH-OK") if len(d["apps"]) > 3 else None' >> $L 2>&1
timeout 30 /usr/libexec/facet/store.py category game | python3 -c 'import json, sys; d=json.load(sys.stdin); print("games:", len(d["apps"]), d["more"]); print("STORE-GAMES-OK") if len(d["apps"]) > 20 and d["more"] else None' >> $L 2>&1
vertex-store > /tmp/nout/store.log 2>&1 & sleep 12; shot store-home 0; pkill -f quickshell/facet-store; sleep 1
vertex-store org.videolan.VLC > /tmp/nout/store-app.log 2>&1 & sleep 12; shot store-app 0
timeout 10 niri msg --json windows | grep -q '"app_id":"vertex-store"' && echo "STORE-WINDOW" >> $L
pkill -f quickshell/facet-store; sleep 1
step "settings pages (5.2)"
for pg in controllers printers phone; do $Q ipc call settings page $pg >> $L 2>&1; shot settings-$pg 3; done
$Q ipc call settings close >> $L 2>&1
timeout 5 facet-system printers find >> $L 2>&1; (sleep 2) | timeout 6 /usr/libexec/facet/controllers.py >> $L 2>&1; echo "controllers rc=$?" >> $L
/usr/libexec/facet/terminal-look >> $L 2>&1; ls "$HOME"/.local/share/org.gnome.Ptyxis/palettes >> $L 2>&1
ptyxis --new-window > /tmp/nout/ptyxis.log 2>&1 & sleep 7; shot terminal 0; pkill ptyxis
echo "small apps here: $(ls /usr/share/applications | grep -iE 'calc|kate|kwrite|ark|gwenview|okular|editor|clock|notes' | tr '\n' ' ')" >> $L
step "Alloy Core (6.0)"     # (its lock screen helper needs a real sign-in, which there is none of here)
core() { timeout 30 alloy-core ask "$1"; }
# (6.4: the lock screen helper is tried again every 5 minutes, and "Windows" says "Starting again…"
# just then: ask again a few seconds later. A part that's really broken stays that way.)
for _ in 1 2 3 4 5; do
    core '{"do": "status"}' > /tmp/nout/core.json
    python3 -c 'import json; d=json.load(open("/tmp/nout/core.json")); bad=[p for p in d["parts"] if p["state"] != "ok" and "Not working: lock screen." not in p["detail"]]; print("CORE-OK" if d["ok"] and not bad else bad)' > /tmp/nout/core-says.txt 2>&1
    grep -qx "CORE-OK" /tmp/nout/core-says.txt && break; sleep 6
done
head -c 1500 /tmp/nout/core.json >> $L; echo >> $L; cat /tmp/nout/core-says.txt >> $L
one=$(pgrep -f libexec/facet/niri-windows.py | head -1); kill -9 "$one"; sleep 4
two=$(pgrep -f libexec/facet/niri-windows.py | head -1); echo "bridge $one -> $two" >> $L; [ -n "$two" ] && [ "$one" != "$two" ] && echo "CORE-GUARD-OK" >> $L
core '{"do": "rule", "rule": {"id": "t1", "when": {"type": "game", "value": "any"}, "do": {"dnd": true}}}' >> $L
bash -c 'sleep 12; :' SteamLaunch AppId=892970 & sleep 5; VERTEX_COMPOSITOR=niri facet-dnd status >> $L
[ "$(facet-dnd status)" = on ] && { for _ in $(seq 1 20); do sleep 1; [ "$(facet-dnd status)" = off ] && { echo "CORE-GAME-OK" >> $L; break; }; done; }
/usr/libexec/facet/backup.py snapshot >> $L 2>&1; facet-look accent ember >> $L 2>&1
for _ in $(seq 1 40); do sleep 1; /usr/libexec/facet/backup.py undo-list > /tmp/nout/undo.json 2>> $L; grep -q "Accent" /tmp/nout/undo.json && break; done
cat /tmp/nout/undo.json >> $L
/usr/libexec/facet/backup.py undo "$(python3 -c 'import json; print(json.load(open("/tmp/nout/undo.json"))[0]["id"])')" >> $L 2>&1
[ "$(facet-look accent status)" = farsun ] && echo "CORE-UNDO-OK" >> $L
step "the truck logbook, with a stand-in game (3.1)"
$Q ipc call logbook open >> $L 2>&1; sleep 2; $Q ipc call logbook close >> $L 2>&1
tg="$HOME/.local/share/Steam/steamapps/common/American Truck Simulator"; ta="$HOME/.local/share/Steam/steamapps/appmanifest_270880.acf"; mkdir -p "$tg/bin/linux_x64" "$HOME/.local/share/Steam/steamapps"
printf '"AppState"\n{\n\t"appid"\t"270880"\n\t"name"\t"American Truck Simulator"\n\t"installdir"\t"American Truck Simulator"\n}\n' > "$ta"
/usr/libexec/facet/truck.py on >> $L 2>&1; $Q ipc call logbook open >> $L 2>&1; shot logbook-empty 3; $Q ipc call logbook close >> $L 2>&1
# "the game" starts, delivers five loads with the add-on that was put in its folder, and quits
bash -c 'sleep 14; :' SteamLaunch AppId=270880 & sleep 8
python3 /t/fake_truck.py "$tg/bin/linux_x64/plugins/alloy-logbook.so" >> $L 2>&1; wait $!
shot logbook 9
wtype -k Down >> $L 2>&1; sleep 0.4; wtype -k Down >> $L 2>&1; shot logbook-trip 1
/usr/libexec/facet/truck.py book | python3 -c 'import json, sys; b = json.load(sys.stdin); print("LOGBOOK-OK" if b["on"] and b["count"] == 5 and b["trips"][0]["to"] == "Santa Fe" and b["week"]["ats"]["pay"] == 112290 else "LOGBOOK-WRONG %s" % b)' >> $L 2>&1
niri msg layers 2>/dev/null | grep -q facet-logbook && echo "LOGBOOK-OPENED-OK" >> $L || echo "LOGBOOK-DIDNT-OPEN" >> $L
wtype -k Escape >> $L 2>&1; sleep 1.5; niri msg layers 2>/dev/null | grep -q facet-logbook && echo "LOGBOOK-STUCK" >> $L
/usr/libexec/facet/truck.py off >> $L 2>&1; [ -e "$tg/bin/linux_x64/plugins/alloy-logbook.so" ] && echo "LOGBOOK-LEFT-BEHIND" >> $L
rm -rf "$tg" "$ta"
step "the Time machine (3.2)"
sg="$HOME/.local/share/Steam/steamapps/common/Software Inc"; sa="$HOME/.local/share/Steam/steamapps/appmanifest_362620.acf"; mkdir -p "$sg/Saves" "$sg/Mods/Phones"
printf '"AppState"\n{\n\t"appid"\t"362620"\n\t"name"\t"Software Inc."\n\t"installdir"\t"Software Inc"\n}\n' > "$sa"
for v in 1 2 3; do echo "company $v" > "$sg/Saves/Company.sav"; echo "phones $v" > "$sg/Mods/Phones/meta.tyd"; sleep 1.1; core '{"do": "saves-copy", "game": "362620"}' >> $L; done
echo "bankrupt, sadly" > "$sg/Saves/Company.sav"; echo "broken by an update" > "$sg/Mods/Phones/meta.tyd"
$Q ipc call timemachine open >> $L 2>&1; shot time-machine 4
# the lane may not be the first: go down until it's the one that's open, then two back, and go back to it
for _ in 1 2 3 4; do wtype -k Down >> $L 2>&1; sleep 0.3; done; wtype -k Left >> $L 2>&1; sleep 0.4; shot time-machine-open 1
wtype -k Return >> $L 2>&1; for _ in $(seq 1 20); do sleep 0.5; [ "$(cat "$sg/Saves/Company.sav")" = "company 2" ] && break; done; sleep 1; shot time-machine-back 1
[ "$(cat "$sg/Saves/Company.sav") $(cat "$sg/Mods/Phones/meta.tyd")" = "company 2 phones 2" ] && echo "TIME-BACK-OK" >> $L || echo "TIME-BACK-WRONG $(cat "$sg/Saves/Company.sav") $(cat "$sg/Mods/Phones/meta.tyd")" >> $L
core '{"do": "saves", "game": "362620"}' | grep -q "Before going back" && echo "TIME-FORWARD-OK" >> $L || echo "TIME-FORWARD-WRONG" >> $L
$Q ipc call timemachine close >> $L 2>&1; rm -rf "$sg" "$sa"
step "Ask Alloy, the PC doctor, your company and the dashboard (3.3)"
$Q ipc call launcher open >> $L 2>&1; sleep 2; wtype -d 60 "do not disturb on and night light off" >> $L 2>&1; sleep 1.5; echo "asked: $($Q ipc call ask said 2>/dev/null | tail -n 1)" >> $L; shot ask 0
wtype -k Return >> $L 2>&1; sleep 2; shot ask-done 0
[ "$($Q ipc call ask said 2>/dev/null | tail -n 1)" = "done: Do not disturb on + Night light off" ] && [ -f "${XDG_STATE_HOME:-$HOME/.local/state}/facet/dnd" ] && echo "ASK-OK" >> $L || echo "ASK-WRONG $($Q ipc call ask said 2>&1 | tail -n 1) $(facet-dnd status 2>&1 | tail -n 1)" >> $L; facet-dnd off >> $L 2>&1
$Q ipc call launcher close >> $L 2>&1; sleep 1
$Q ipc call launcher open >> $L 2>&1; sleep 1.5; wtype -d 60 "12% of 80" >> $L 2>&1; sleep 1.2; [ "$($Q ipc call ask said 2>/dev/null | tail -n 1)" = 9.6 ] && echo "ASK-SUM-OK" >> $L || echo "ASK-SUM-WRONG $($Q ipc call ask said 2>&1 | tail -n 1)" >> $L; shot ask-answer 0; $Q ipc call launcher close >> $L 2>&1
$Q ipc call doctor open >> $L 2>&1; for _ in $(seq 1 30); do sleep 1; d="$($Q ipc call doctor said 2>/dev/null | tail -n 1)"; case "$d" in busy|"") ;; *) break;; esac; done; shot doctor 1; $Q ipc call doctor close >> $L 2>&1
case "$d" in *storage=ok*memory=*) echo "DOCTOR-OK $d" >> $L ;; *) echo "DOCTOR-WRONG $d" >> $L ;; esac
sg="$HOME/.local/share/Steam/steamapps/common/Software Inc"; sa="$HOME/.local/share/Steam/steamapps/appmanifest_362620.acf"; sl="$HOME/.config/unity3d/Coredumping/Software Inc_"; mkdir -p "$sg" "$sl"
printf '"AppState"\n{\n\t"appid"\t"362620"\n\t"name"\t"Software Inc."\n\t"installdir"\t"Software Inc"\n}\n' > "$sa"
/usr/libexec/facet/company.py on >> $L 2>&1; $Q ipc call company open >> $L 2>&1; shot company-new 3; $Q ipc call company close >> $L 2>&1
for m in 1 2 3 4 5 6; do echo "ALLOY-COMPANY {\"v\":1,\"name\":\"Tidewater Software\",\"money\":$((900000 * m)),\"year\":1994,\"month\":$m,\"people\":42,\"teams\":6,\"making\":[\"Beacon Mail 2\"],\"products\":[{\"name\":\"Harbour Office 3\",\"users\":212400,\"price\":8900,\"out\":7},{\"name\":\"Tide Paint\",\"users\":96100,\"price\":4950,\"out\":5}]}"; done > "$sl/Player.log"
$Q ipc call company open >> $L 2>&1; shot company 4; $Q ipc call company close >> $L 2>&1
/usr/libexec/facet/company.py book | python3 -c 'import json, sys; b = json.load(sys.stdin); print("COMPANY-OK" if b["on"] and b["company"]["up"] == 900000 and len(b["company"]["months"]) == 6 else "COMPANY-WRONG %s" % b)' >> $L 2>&1
/usr/libexec/facet/company.py off >> $L 2>&1; [ -e "$sg/DLLMods/AlloyCompany" ] && echo "COMPANY-LEFT" >> $L; rm -rf "$sg" "$sa" "$sl"
python3 /t/fake_truck.py /usr/lib64/alloy-truck/alloy-logbook.so cruise > /dev/null 2>&1 & tpid=$!
$Q ipc call logbook dash on >> $L 2>&1; for _ in $(seq 1 20); do sleep 0.5; dl="$(curl -s -m 2 http://127.0.0.1:8787/live | head -n 1)"; [ -n "$dl" ] && break; done
case "$dl" in *'"speed":62'*'"to":"Santa Fe"'*) echo "DASH-OK" >> $L ;; *) echo "DASH-WRONG $dl" >> $L ;; esac
$Q ipc call logbook dash off >> $L 2>&1; kill $tpid; sleep 1; curl -s -m 2 http://127.0.0.1:8787/ > /dev/null && echo "DASH-STILL-THERE" >> $L
step "your truck, from a pretend Ford (3.4)"
$Q ipc call car open >> $L 2>&1; shot truck-new 3; $Q ipc call car close >> $L 2>&1
[ "$($Q ipc call car said 2>/dev/null | tail -n 1)" = "not linked" ] && echo "TRUCK-NEW-OK" >> $L || echo "TRUCK-NEW-WRONG $($Q ipc call car said 2>&1 | tail -n 1)" >> $L
python3 /t/fake_ford.py 8166 /tmp/nout/ford.log > /tmp/nout/ford-err.log 2>&1 & fpid=$!; sleep 1
echo '{"id": "pretend-client-id", "secret": "pretend-client-secret"}' | ALLOY_FORD_URL=http://127.0.0.1:8166 /usr/libexec/facet/ford.py link > /tmp/nout/ford-link 2>&1 & lpid=$!
for _ in $(seq 1 30); do sleep 0.3; grep -q '"open"' /tmp/nout/ford-link && break; done
curl -sL -m 10 "$(python3 -c 'import json; print(json.loads(open("/tmp/nout/ford-link").readline())["open"])')" | grep -q "signed in" && echo "TRUCK-SIGN-IN-OK" >> $L; wait $lpid; cat /tmp/nout/ford-link | grep -v '"open"' >> $L
(sleep 2) | ALLOY_FORD_URL=http://127.0.0.1:8166 /usr/libexec/facet/ford.py live | python3 -c 'import json, sys; c = json.loads(sys.stdin.readline())["car"]; print("TRUCK-OK" if (c["name"], c["range"], c["locked"], len(c["tires"])) == ("Maverick", 410, True, 4) else c)' >> $L 2>&1
[ "$(stat -c %a "$HOME/.config/alloy/ford.json")" = 600 ] || echo "TRUCK-KEY-OPEN" >> $L
/usr/libexec/facet/ford.py unlink; [ -e "$HOME/.config/alloy/ford.json" ] && echo "TRUCK-KEY-LEFT" >> $L; kill $fpid
step "scenes: the shifter (3.0)"
was=$(facet-wallpaper current)
$Q ipc call scenes open >> $L 2>&1; shot scenes 4
wtype -k 5 >> $L 2>&1; sleep 0.8; shot scenes-shifted 0
for _ in $(seq 1 20); do sleep 0.5; [ "$(facet-wallpaper current)" = dunes ] && break; done; sleep 2
[ "$(facet-wallpaper current)" = dunes ] && [ "$($Q ipc call scenes now 2>/dev/null | tail -n 1)" = quiet ] && echo "SCENE-ON-OK" >> $L || echo "SCENE-ON-WRONG $(facet-wallpaper current) $($Q ipc call scenes now 2>&1 | tail -n 1)" >> $L
$Q ipc call scenes close >> $L 2>&1; shot scene-quiet 1
$Q ipc call scenes open >> $L 2>&1; sleep 1.5; wtype -k n >> $L 2>&1
for _ in $(seq 1 20); do sleep 0.5; [ "$(facet-wallpaper current)" = "$was" ] && break; done; sleep 2
[ "$(facet-wallpaper current)" = "$was" ] && [ ! -e "${XDG_STATE_HOME:-$HOME/.local/state}/alloy-core/scene.json" ] && echo "SCENE-NEUTRAL-OK" >> $L || echo "SCENE-NEUTRAL-WRONG $(facet-wallpaper current), was $was" >> $L
$Q ipc call scenes close >> $L 2>&1
python3 -c 'import subprocess, json; p = subprocess.Popen(["/usr/libexec/facet/tasks.py", "heat"], stdout=subprocess.PIPE); d = json.loads(p.stdout.readline()); p.terminate(); print("HEAT-OK" if d["mem"]["total"] > 0 else d)' >> $L 2>&1
for pg in core eachgame rules backup scenes live; do $Q ipc call settings page $pg >> $L 2>&1; shot settings-$pg 3; done; $Q ipc call settings close >> $L 2>&1
$Q ipc call notify close >> $L 2>&1
step "changing a password with the system's own passwd (4.5)"
if [ "$(id -u)" = 0 ] && useradd -M smokeuser >> $L 2>&1; then
    echo 'smokeuser:Old-horse-77' | chpasswd >> $L 2>&1
    pw() { printf '%s\n' "$1" | runuser -u smokeuser -- /usr/libexec/facet/account.py password; }
    { pw '{"old":"not-the-one-1","new":"Brand-new-88-x"}'; pw '{"old":"Old-horse-77","new":"ab"}'; pw '{"old":"Old-horse-77","new":"Brand-new-88-x"}'; } > /tmp/nout/passwd.log 2>&1
    cat /tmp/nout/passwd.log >> $L
    sed -n 1p /tmp/nout/passwd.log | grep -q "current password isn't right" && sed -n 2p /tmp/nout/passwd.log | grep -q "too short" && sed -n 3p /tmp/nout/passwd.log | grep -q '"ok": true' && echo "PASSWORD-OK" >> $L
    userdel smokeuser >> $L 2>&1
fi
$Q ipc call settings page account >> $L 2>&1; shot settings-account 3; $Q ipc call settings close >> $L 2>&1
step "Settings > Sound (4.0)"; $Q ipc call settings page sound >> $L 2>&1; shot settings-sound 3; $Q ipc call settings page equalizer >> $L 2>&1; shot settings-equalizer 3; $Q ipc call settings close >> $L 2>&1
step "screenshot tool (4.0)"
VERTEX_COMPOSITOR=niri facet-snip open >> $L 2>&1; echo "snip rc=$?" >> $L; shot snip-bar 2; $Q ipc call snip close >> $L 2>&1; sleep 1

step "notification history (3.3.0)"
notify-send -a Steam "Download complete" "Forza Horizon 5 is ready to play" >> $L 2>&1
notify-send -a Aphelion "Update ready" "Aphelion 3.3.0 is ready. Restart when you like." >> $L 2>&1
sleep 8
$Q ipc call calendar open >> $L 2>&1; shot notification-history 2; $Q ipc call calendar close >> $L 2>&1
step "welcome and game bar (Alloy)"; for w in welcome gamebar; do $Q ipc call $w open >> $L 2>&1; shot $w 3; $Q ipc call $w close >> $L 2>&1; sleep 1; done
step "the phone window, with a stand-in phone (2.10)"
pkill -x kdeconnectd 2>/dev/null; phone=/tmp/nout/phone; mkdir -p $phone/files/storage/emulated/0/DCIM/Camera
n=0; for p in AlloyFirstLight AlloyAurora AlloyOcean AlloyDunes AlloyRedRock; do n=$((n + 1)); cp /usr/share/wallpapers/$p/contents/images/2560x1080.jpg $phone/files/storage/emulated/0/DCIM/Camera/PXL_$n.jpg 2>> $L; touch -d "2026-12-01 10:0$n" $phone/files/storage/emulated/0/DCIM/Camera/PXL_$n.jpg; done
cards=$HOME/.local/share/kpeoplevcard/kdeconnect-smoke; mkdir -p $cards
i=0; for c in "Sam Keller:+19025550142" "Mom:9025550177" "Dave Ross:9025550119"; do i=$((i + 1)); printf 'BEGIN:VCARD\nVERSION:2.1\nFN:%s\nTEL;CELL:%s\nEND:VCARD\n' "${c%%:*}" "${c#*:}" > $cards/$i.vcf; done
sleep 0.5; python3 /t/fake_kdeconnect.py smoke $phone/files > $phone/log 2>&1 & fakephone=$!
for _ in $(seq 1 20); do grep -q ready $phone/log 2>/dev/null && break; sleep 0.5; done
sleep 5          # 3.6: the phone link hears that it is there
$Q ipc call phone open >> $L 2>&1; shot phone 5
wtype -k Down >> $L 2>&1; sleep 0.5; wtype -k Return >> $L 2>&1; sleep 2; wtype "Saved you one" >> $L 2>&1; sleep 0.5; wtype -k Return >> $L 2>&1; sleep 2; shot phone-talk 1
grep -qx "sms 11 Saved you one" $phone/asked && echo "PHONE-TEXT-OK" >> $L || { echo "PHONE-TEXT-WRONG" >> $L; cat $phone/log $phone/asked >> $L 2>&1; }
wtype -k Escape >> $L 2>&1; sleep 1; wtype -k Escape >> $L 2>&1; sleep 1.5
pgrep -f "phone-live.py smoke" > /dev/null && echo "PHONE-LEFTOVER" >> $L || echo "PHONE-SHUT-OK" >> $L
$Q ipc call phone close >> $L 2>&1; kill $fakephone 2>/dev/null
step "how much runs with nobody doing anything (3.6)"
sleep 8; n1=$(awk '/^processes/ {print $2}' /proc/stat); sleep 60; n2=$(awk '/^processes/ {print $2}' /proc/stat); echo "QUIET $((n2 - n1)) programs started in a minute" >> $L
echo "hello" > "$HOME/Desktop/Just arrived.txt"; shot desktop-new-file 4       # the desktop notices by itself
step "night drive"
$Q ipc call drive open >> $L 2>&1; sleep 9; [ "$($Q ipc call drive shown 2>/dev/null | tail -1)" = true ] && echo "DRIVE-OPENS-OK" >> $L
wtype -k Escape >> $L 2>&1; sleep 6; [ "$($Q ipc call drive shown 2>/dev/null | tail -1)" = false ] && echo "DRIVE-ESC-OK" >> $L
$Q ipc call drive idle >> $L 2>&1; sleep 6; wtype -k a >> $L 2>&1; sleep 6; [ "$($Q ipc call drive shown 2>/dev/null | tail -1)" = false ] && echo "DRIVE-ANYKEY-OK" >> $L
$Q ipc call drive close >> $L 2>&1
# 6.2.2: the lock screen's check must let the right password in, and only that one
useradd -M locktest 2>/dev/null; echo "locktest:Prism-Halo-42" | chpasswd 2>/dev/null
python3 /t/pam_lock.py locktest "Prism-Halo-42" >> $L 2>&1 && echo "LOCK-PASSWORD-OK" >> $L || echo "LOCK-PASSWORD-WRONG" >> $L
step "lock"; $Q ipc call lock lock >> $L 2>&1; shot lock-screen 3
# 4.0: the shell stops while the screen is locked: the next one must bring the lock screen back
kill -9 $qpid 2>/dev/null; sleep 2
$Q > /tmp/nout/qs-relock.log 2>&1 &
qpid=$!
for _ in $(seq 1 20); do sleep 1; [ "$($Q ipc call lock locked 2>/dev/null)" = true ] && break; done
echo "RELOCKED=$($Q ipc call lock locked 2>&1 | tail -1)" >> $L
shot lock-again 3
$Q ipc call lock close >> $L 2>&1; sleep 2
echo "UNLOCKED=$($Q ipc call lock locked 2>&1 | tail -1) note=$([ -e "$XDG_RUNTIME_DIR/facet/locked" ] && echo left || echo gone)" >> $L

step "the desktop again, drawn with the GPU path"
kill $qpid 2>/dev/null; sleep 2
# 1.1.1: the sheet after an ordinary sign-in: up first, and gone once the desktop is drawn
rm -f "$R/shell-ready" "$R/early"
FACET_CURTAIN_LOG=/tmp/nout/curtain.log /usr/libexec/facet/curtain & cpid=$!
shot curtain 4
kill -0 $cpid 2>/dev/null && echo CURTAIN-UP >> $L || echo CURTAIN-MISSING >> $L
# 2.1: with sound, so the equalizer's page can be seen at work
mkdir -p /run/systemd/{seats,sessions,users,machines}          # (WirePlumber stops without them)
{ pipewire & sleep 1; wireplumber & pipewire-pulse & sleep 3; } > /tmp/nout/sound.log 2>&1
{ pactl load-module module-null-sink sink_name=test_headset sink_properties=device.description=Headset; sleep 1; pactl set-default-sink test_headset; } >> $L 2>&1; sleep 1
EQPY=/usr/libexec/facet/eq.py
pgrep -f "eq.py run" > /dev/null || $EQPY run > /tmp/nout/eqrun.log 2>&1 &
$EQPY use music >> $L 2>&1
env PYTHONDONTWRITEBYTECODE=1 python3 -c 'import random, struct, wave
w = wave.open("/tmp/noise.wav", "wb"); w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000)
random.seed(1); a = b = 0; o = []
for i in range(48000 * 8):
    x = random.uniform(-1, 1); a = 0.995 * a + 0.1 * x; b = 0.85 * b + 0.4 * x
    v = max(-30000, min(30000, int(9000 * a + 2500 * b + 1200 * x))); o.append(struct.pack("<hh", v, v))
w.writeframes(b"".join(o))' >> $L 2>&1
env -u QT_QUICK_BACKEND $Q > /tmp/nout/qs-gpu.log 2>&1 &
qpid=$!
sleep 14
[ -e "$R/shell-ready" ] && echo CURTAIN-TOLD >> $L
for _ in $(seq 1 10); do kill -0 $cpid 2>/dev/null || { echo CURTAIN-GONE >> $L; break; }; sleep 0.5; done
shot gpu-desktop 1
$Q ipc call launcher open >> $L 2>&1; shot gpu-start-menu 2; $Q ipc call launcher close >> $L 2>&1
$Q ipc call lock lock >> $L 2>&1; shot gpu-lock 4; $Q ipc call lock close >> $L 2>&1; sleep 2
step "4.0 drawn with the GPU path (tinted symbols, no leftovers from the software drawing)"
dolphin "$HOME" > /tmp/nout/dolphin-gpu.log 2>&1 &
sleep 7
hammer PEEKS-GPU
pkill dolphin; sleep 1
$Q ipc call notify close >> $L 2>&1
$Q ipc call deck open >> $L 2>&1; shot gpu-control-deck 2; $Q ipc call deck close >> $L 2>&1
$Q ipc call weather open >> $L 2>&1; shot gpu-weather 2; $Q ipc call weather close >> $L 2>&1
$Q ipc call launcher open >> $L 2>&1; shot gpu-start-menu 2; $Q ipc call launcher close >> $L 2>&1
$Q ipc call settings page look >> $L 2>&1; shot gpu-settings 3; $Q ipc call settings close >> $L 2>&1
$Q ipc call settings page equalizer >> $L 2>&1; sleep 2; pw-play /tmp/noise.wav >> $L 2>&1 & sleep 5; shot gpu-equalizer 1; $Q ipc call settings close >> $L 2>&1
echo "headphones: $(timeout 40 $EQPY phones find corsair hs80 | cut -c1-200)" >> $L
$Q ipc call updates open >> $L 2>&1; shot gpu-updates 3; $Q ipc call updates close >> $L 2>&1
step "themes (4.3)"
for th in light cream black pine; do facet-look theme $th >> $L 2>&1; sleep 2
    $Q ipc call deck open >> $L 2>&1; shot theme-$th 2; $Q ipc call deck close >> $L 2>&1; done
for th in copper steel; do facet-look theme $th >> $L 2>&1; facet-files "$HOME" > /tmp/nout/files-$th.log 2>&1 & sleep 7; shot theme-$th 1; pkill -f quickshell/facet-files; sleep 1
    $Q ipc call launcher open >> $L 2>&1; shot theme-$th-start 2; $Q ipc call launcher tools >> $L 2>&1; shot theme-$th-tools 2; $Q ipc call launcher close >> $L 2>&1; done
facet-wallpaper nighthaul; shot wall-nighthaul 3; facet-wallpaper on; shot wall-animated 5; facet-wallpaper farsun
facet-look theme light; $Q ipc call launcher open >> $L 2>&1; shot theme-light-start 2; $Q ipc call launcher close >> $L 2>&1
$Q ipc call settings page look >> $L 2>&1; shot theme-light-settings 3; $Q ipc call settings close >> $L 2>&1
facet-files "$HOME" > /tmp/nout/files-light.log 2>&1 & sleep 5; shot theme-light-files 1; pkill -f quickshell/facet-files; sleep 1
facet-look theme dark; facet-look bar size large; facet-look bar apps center; sleep 2; shot taskbar-large 1
facet-look bar size small; facet-look bar search icon; sleep 2; shot taskbar-small 1
rm -f "$HOME/.local/state/facet/taskbar-options"; facet-look theme farsun; [ "$(facet-look theme status)" = farsun ] && echo "THEMES-OK" >> $L; sleep 1
mv /tmp/steam-kept "$ST"
facet-look theme light; sleep 1; $Q ipc call bigscreen open >> $L 2>&1; shot big-screen-light 5; $Q ipc call bigscreen close >> $L 2>&1; facet-look theme farsun; sleep 1
$Q ipc call bigscreen open >> $L 2>&1; shot gpu-big-screen 5; $Q ipc call bigscreen close >> $L 2>&1; sleep 1
$Q ipc call report quick "" >> $L 2>&1; shot gpu-report-quick 2; $Q ipc call report close >> $L 2>&1
# Night Drive's road needs a graphics chip (the first half of this test has none): is it really drawn?
$Q ipc call drive open >> $L 2>&1; shot gpu-night-drive 20; timeout 20 $Q ipc call drive close >> $L 2>&1; sleep 3
lum="$(ffmpeg -loglevel error -i /tmp/nshots/gpu-night-drive.png -vf "crop=in_w:in_h/4:0:in_h*0.6,scale=1:1" -frames:v 1 -f rawvideo -pix_fmt gray - 2>>$L | od -An -tu1 | tr -d ' ')"
echo "DRIVE-ROAD=$lum" >> $L; [ "${lum:-0}" -ge 6 ] && echo "DRIVE-ROAD-OK" >> $L
$Q ipc call lock lock >> $L 2>&1; shot gpu-lock 4; $Q ipc call lock close >> $L 2>&1; sleep 2
step "your profile picture (3.5)"
# the way you'd do it: a photo in "Make it fit", then "Use this"
mkdir -p /var/lib/vertex/accent /tmp/gaccent; rm -f /var/lib/vertex/accent/root.face.jpg
ls /usr/lib64/qt6/plugins/imageformats | tr '\n' ' ' >> $L; echo >> $L
$Q ipc call settings picture /t/fixtures/face.jpg >> $L 2>&1; shot face-fit 4
$Q ipc call settings usepicture >> $L 2>&1; for n in $(seq 20); do [ -s /var/lib/vertex/accent/root.face.jpg ] && break; sleep 0.5; done; sleep 2
ls -l /var/lib/vertex/accent "$XDG_RUNTIME_DIR/facet/face-new.jpg" "$HOME/.local/share/alloy" >> $L 2>&1
[ -s /var/lib/vertex/accent/root.face.jpg ] && $Q ipc call settings pictureshown 2>/dev/null | grep -q "alloy/face.jpg" && echo "FACE-OK" >> $L || echo "FACE-WRONG" >> $L
shot face-settings 2; $Q ipc call settings close >> $L 2>&1; sleep 1
$Q ipc call launcher open >> $L 2>&1; shot face-start 3; $Q ipc call launcher close >> $L 2>&1; sleep 1
$Q ipc call lock lock >> $L 2>&1; shot face-lock 4; $Q ipc call lock close >> $L 2>&1; sleep 2

step "sign-in screen"
mkdir -p /tmp/gaccent; echo farsun > /tmp/gaccent/greg; cp /var/lib/vertex/accent/root.face.jpg /tmp/gaccent/greg.face.jpg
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
p0=$(date +%s%N); sh -c '. /etc/profile' >/dev/null 2>&1; echo "PROFILE-MS=$(( ($(date +%s%N) - p0) / 1000000 ))"      # greetd reads it before the desktop
for f in /etc/profile.d/*.sh; do p0=$(date +%s%N); sh -c ". $f" >/dev/null 2>&1; ms=$(( ($(date +%s%N) - p0) / 1000000 )); [ "$ms" -ge 60 ] && echo "PROFILE-SLOW $f ${ms}ms"; done
mkdir -p /tmp/gstate/config /tmp/gstate/cache

# KWin: make Niri's window fill the virtual screen, no frame. KWin here is only
# the test's screen: its own Alloy taskbar script is switched off, so the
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
vblank_mode=0 RUST_LOG=niri=debug,smithay=warn timeout 2400 niri -c /tmp/niri-test.kdl > /tmp/nout/niri.log 2>&1
EOF
chmod +x /tmp/host.sh /tmp/inside.sh
cp -a "$HOME" /tmp/hn-clean
for compose in O Q; do
    # (a second try starts clean: what the first one left behind failed steps that work)
    rm -rf /tmp/nout/steps.log "$HOME" "$XDG_RUNTIME_DIR/facet" "$XDG_RUNTIME_DIR/vertex"; cp -a /tmp/hn-clean "$HOME"
    KWIN_COMPOSE=$compose timeout 2460 dbus-run-session -- kwin_wayland --virtual --no-lockscreen --width 3440 --height 1440 \
        --exit-with-session /tmp/host.sh > /tmp/nout/kwin-$compose.log 2>&1
    grep -q DONE /tmp/nout/steps.log 2>/dev/null && break
    echo "== niri under KWin ($compose) didn't finish; niri log:"; tail -15 /tmp/nout/niri.log
done

echo "== starts at sign-in on Niri (system-wide, then new accounts)"
for f in /etc/xdg/autostart/*.desktop /etc/skel/.config/autostart/*.desktop; do
    [ -f "$f" ] || continue
    grep -qE '^(Hidden=true|OnlyShowIn=)' "$f" && ! grep -qE '^OnlyShowIn=.*(niri|Alloy)' "$f" && continue
    grep -qE '^NotShowIn=.*(niri|Alloy)' "$f" && continue
    echo "AUTOSTART $f | $(grep -m1 '^Exec=' "$f") | $(grep -m1 -E '^(X-KDE-autostart-condition|TryExec|X-GNOME-Autostart-enabled)=' "$f")"
done
echo "== niri smoke steps"; cat /tmp/nout/steps.log 2>/dev/null
grep -iE "custom.*shader|shader.*(error|fail)" /tmp/nout/niri.log && { echo "SMOKE FAIL: Niri did not take the window sweep"; exit 1; }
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
echo "== how each shell ended"; for l in qs qs-gpu; do echo "-- $l"; tail -n 6 /tmp/nout/$l.log; done
for d in "$HOME"/.cache/quickshell/crashes/*/; do [ -d "$d" ] || continue; echo "== crash report $d"; ls "$d"; head -c 12000 "$d"/report.txt 2>/dev/null; done
echo "== GPU shell problems"; grep -iE "error|failed" /tmp/nout/qs-gpu.log | grep -v pipewire | head -15
echo "== sign-in screen problems"; grep -iE "error|warn|failed" /tmp/nout/greeter.log | head -20
echo "== Alloy Files problems"; grep -hiE "error|warn|failed" /tmp/nout/files.log /tmp/nout/files-a.log /tmp/nout/files-b.log | head -20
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
grep -q '"app_id":"vertex-files"' /tmp/nout/windows-vfiles.json || { echo "SMOKE FAIL: Alloy Files doesn't have its own taskbar name: $(head -c 400 /tmp/nout/windows-vfiles.json)"; fail=1; }
for d in OPENS ESC ANYKEY ROAD; do grep -q "^DRIVE-$d-OK" /tmp/nout/steps.log || { echo "SMOKE FAIL: Night Drive ($d)"; fail=1; }; done
grep -q "^LOCK-PASSWORD-OK" /tmp/nout/steps.log || { echo "SMOKE FAIL: the lock screen's check refuses the right password (or lets a wrong one in)"; fail=1; }
grep -q "^RELOCKED=true" /tmp/nout/steps.log || { echo "SMOKE FAIL: the lock screen didn't come back after the shell stopped while locked"; fail=1; }
grep -q "^UNLOCKED=false note=gone" /tmp/nout/steps.log || { echo "SMOKE FAIL: the lock left its note behind"; fail=1; }
grep -q FILES-ENDED /tmp/nout/steps.log || { echo "SMOKE FAIL: Alloy Files kept running after its window closed"; fail=1; }
grep -q "^GAMEPAD-ON" /tmp/nout/steps.log && grep -q "^GAMEPAD-OFF" /tmp/nout/steps.log || { echo "SMOKE FAIL: the controller reader didn't start and stop with Big screen"; fail=1; }
grep -q "^REPORT-PICTURE" /tmp/nout/steps.log || { echo "SMOKE FAIL: no screen picture for the quick report"; fail=1; }
grep -q "^PEEKS-ALIVE" /tmp/nout/steps.log && grep -q "^PEEKS-GPU-ALIVE" /tmp/nout/steps.log || { echo "SMOKE FAIL: the shell crashed when the window previews were clicked on and off fast (#65)"; fail=1; }
# (Quickshell starts itself again after a crash under the same process id: its log tells)
grep -hE "Further crash information|[Cc]rashed" /tmp/nout/qs.log /tmp/nout/qs-gpu.log | grep -q . && { echo "SMOKE FAIL: the shell crashed: $(grep -hE "Further crash information|[Cc]rashed" /tmp/nout/qs.log /tmp/nout/qs-gpu.log | head -3)"; fail=1; }
[ "$(cat /tmp/nout/qs.log /tmp/nout/qs-gpu.log | grep -c "PEEKS-DONE ok")" -ge 2 ] || { echo "SMOKE FAIL: the window previews weren't clicked: $(grep -h PEEKS-DONE /tmp/nout/qs*.log)"; fail=1; }
for t in "MOUSE-OK:Niri didn't take the mouse settings" "STARTUP-OK:adding a start-up app didn't work" "BACKUP-OK:saving and restoring settings didn't work" \
         "FILES-COPY-OK:copying between two Files windows didn't work" "FILES-CUT-OK:cutting between two Files windows didn't work" \
         "UNDO-RENAME-OK:undoing a rename in Files didn't work" "UNDO-TRASH-OK:undoing a delete in Files didn't work" "PASSWORD-OK:changing a password didn't work" \
         "EMOJI-OK:the emoji wasn't typed" "CLIPBOARD-KEPT:the emoji picker lost what was copied"; do
    grep -q "^${t%%:*}" /tmp/nout/steps.log || { echo "SMOKE FAIL: ${t#*:}"; fail=1; }
done
for ok in PICKER-WINDOW PICKER-OPEN-OK PICKER-CANCEL-OK PICKER-ASKS-FIRST PICKER-REPLACE-OK PICKER-KDE-OK PASSWORD-WINDOW TASKS-WINDOW TASKS-END-OK STORE-HOME-OK STORE-APP-OK STORE-SEARCH-OK STORE-GAMES-OK STORE-WINDOW; do grep -q "^$ok" /tmp/nout/steps.log || { echo "SMOKE FAIL: 5.1: $ok is missing"; fail=1; }; done
grep -qE "^LOGBOOK-(WRONG|DIDNT|STUCK|LEFT)" /tmp/nout/steps.log && { echo "SMOKE FAIL: the logbook: $(grep "^LOGBOOK-" /tmp/nout/steps.log | cut -c1-300 | tr '\n' ' ')"; fail=1; }
for bad in COMPANY-LEFT DASH-STILL-THERE; do grep -q "^$bad" /tmp/nout/steps.log && { echo "SMOKE FAIL: 3.3: $bad"; exit 1; }; done
for ok in FACE-OK TRUCK-NEW-OK TRUCK-SIGN-IN-OK TRUCK-OK ASK-OK ASK-SUM-OK DOCTOR-OK COMPANY-OK DASH-OK TIME-BACK-OK TIME-FORWARD-OK LOGBOOK-OK LOGBOOK-OPENED-OK SCENE-ON-OK SCENE-NEUTRAL-OK HEAT-OK; do grep -q "^$ok" /tmp/nout/steps.log || { echo "SMOKE FAIL: 3.0: $ok is missing: $(grep -E "^(SCENE|TIME)-" /tmp/nout/steps.log | tr '\n' ' ')"; fail=1; }; done
for ok in PHONE-TEXT-OK PHONE-SHUT-OK; do grep -q "^$ok" /tmp/nout/steps.log || { echo "SMOKE FAIL: the phone window: $ok is missing: $(grep -A6 "^PHONE-" /tmp/nout/steps.log | tr '\n' ' ')"; fail=1; }; done
for ok in CORE-OK CORE-GUARD-OK CORE-GAME-OK CORE-UNDO-OK; do grep -q "^$ok" /tmp/nout/steps.log || { echo "SMOKE FAIL: 6.0: $ok is missing"; fail=1; }; done
grep -q "^NOTE-KEYBOARD None$" /tmp/nout/steps.log && grep -q "^NOTE-REPLIED-OK" /tmp/nout/steps.log || { echo "SMOKE FAIL: answering a message from its card: $(grep "^NOTE-" /tmp/nout/steps.log | tr '\n' ' ')"; fail=1; }
grep -q "^NOTIFY-LEAVES-OK" /tmp/nout/steps.log || { echo "SMOKE FAIL: pop-ups stay up: $(grep "^NOTIFY-LEAVES" /tmp/nout/steps.log)"; fail=1; }
grep -q "^SNAP-ALONE closed" /tmp/nout/steps.log && grep -qE "^SNAP-BESIDE [1-9]" /tmp/nout/steps.log || { echo "SMOKE FAIL: what goes beside a snapped window: $(grep -E "^SNAP-(ALONE|BESIDE)" /tmp/nout/steps.log | tr '\n' ' ')"; fail=1; }
grep -q "^SNAP-DRAG-OK" /tmp/nout/steps.log || { echo "SMOKE FAIL: dragging to the edge: $(grep "^SNAP" /tmp/nout/steps.log)"; fail=1; }
for ok in "START-SEARCH-OK" "START-KEYS-OK 1" "START-KEYS-OK 2"; do grep -q "^$ok" /tmp/nout/steps.log || { echo "SMOKE FAIL: Start's search box: $(grep -E '^START-(SEARCH|KEYS)' /tmp/nout/steps.log | tr '\n' ' ')"; fail=1; }; done
for ok in OSK-OPENS-OK OSK-TYPES-OK OSK-CLOSES-OK; do grep -q "^$ok" /tmp/nout/steps.log || { echo "SMOKE FAIL: 6.3: $(grep "^${ok%OK}" /tmp/nout/steps.log || echo "$ok is missing")"; fail=1; }; done
for ok in THEMES-OK STORM-OK; do grep -q "^$ok" /tmp/nout/steps.log || { echo "SMOKE FAIL: 4.3: $ok is missing"; fail=1; }; done
grep -q "snip rc=0" /tmp/nout/steps.log || { echo "SMOKE FAIL: the screenshot tool didn't open"; fail=1; }
grep -q DONE /tmp/nout/steps.log 2>/dev/null || { echo "SMOKE FAIL: the Niri test didn't finish"; fail=1; }
grep -q SHELL-ALIVE /tmp/nout/steps.log 2>/dev/null || { echo "SMOKE FAIL: the shell stopped on Niri"; fail=1; }
for ok in EARLY-LOCKED EARLY-LOADED EARLY-KEYS-OK EARLY-BACK EARLY-GONE; do grep -q "^$ok" /tmp/nout/steps.log || { echo "SMOKE FAIL: loading behind the sign-in screen, no $ok: $(grep '^EARLY' /tmp/nout/steps.log | tr '\n' ' ')"; tail -n 30 /tmp/nout/early.log; fail=1; }; done
grep -q "^EARLY-FLAG-LEFT" /tmp/nout/steps.log && { echo "SMOKE FAIL: signed in, but the rest still waits"; fail=1; }
for ok in CURTAIN-UP CURTAIN-TOLD CURTAIN-GONE; do grep -q "^$ok" /tmp/nout/steps.log || { echo "SMOKE FAIL: the sheet from signing in: $(grep '^CURTAIN' /tmp/nout/steps.log | tr '\n' ' ')"; tail -n 20 /tmp/nout/curtain.log; fail=1; }; done
grep -q GREETER-ALIVE /tmp/nout/steps.log 2>/dev/null || { echo "SMOKE FAIL: the sign-in screen stopped"; fail=1; }
if grep -E "(/usr/share/vertex/[^ ]*\.qml)[^ ]*:[0-9]+" /tmp/nout/qs.log /tmp/nout/qs-gpu.log /tmp/nout/greeter.log /tmp/nout/curtain.log /tmp/nout/early.log /tmp/nout/files.log /tmp/nout/files-light.log /tmp/nout/files-a.log /tmp/nout/files-b.log /tmp/nout/tasks.log /tmp/nout/store.log /tmp/nout/store-app.log 2>/dev/null | grep -iE "error|unavailable|not a type|is not defined|cannot" | head -20 | grep -q .; then
    echo "SMOKE FAIL: QML problems on Niri:"
    grep -hE "(/usr/share/vertex/[^ ]*\.qml)[^ ]*:[0-9]+" /tmp/nout/qs.log /tmp/nout/qs-gpu.log /tmp/nout/greeter.log /tmp/nout/curtain.log /tmp/nout/early.log /tmp/nout/files.log /tmp/nout/files-light.log /tmp/nout/files-a.log /tmp/nout/files-b.log 2>/dev/null | grep -iE "error|unavailable|not a type|is not defined|cannot" | head -20
    fail=1
fi
[ "$fail" = 0 ] && echo "SMOKE OK: Alloy on Niri"
exit $fail
