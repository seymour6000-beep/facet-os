#!/usr/bin/env bash
# 1.7.1 taskbar windows, for real: KWin on a virtual screen with the facetwindows
# script, the windows service and two Konsole windows. Checks the window list,
# previews (peek), Close and Close all, and that junk requests are refused.
# Usage (CI, inside the image): bash /t/smoke-windows.sh [SOURCE-CHECKOUT]
set -u
if [ -n "${1:-}" ]; then   # trying out a checkout on an older image
    S="$1/system_files"
    cp -a "$S/usr/share/kwin/scripts/facetwindows" /usr/share/kwin/scripts/
    cp "$S/usr/libexec/facet/windows.py" /usr/libexec/facet/
    cp "$S/usr/bin/facet-windows" /usr/bin/
    cp "$S/usr/share/dbus-1/services/org.facet.Windows.service" /usr/share/dbus-1/services/
fi

export XDG_RUNTIME_DIR=/tmp/xdgw; mkdir -p -m 700 "$XDG_RUNTIME_DIR"
export QT_QPA_PLATFORM=wayland LIBGL_ALWAYS_SOFTWARE=1 KWIN_COMPOSE=Q QT_QUICK_BACKEND=software HOME=/tmp/hw
mkdir -p "$HOME"
R=/tmp/winres; : > $R
cat > /tmp/ws.sh <<'IN'
#!/usr/bin/env bash
R=/tmp/winres; J=$XDG_RUNTIME_DIR/facet/windows.json
ok() { echo "ok   $1" >> $R; }; bad() { echo "FAIL $1" >> $R; }
konsole >/dev/null 2>&1 & konsole >/dev/null 2>&1 &
sleep 5
# as firstlogin does at sign-in
kwriteconfig6 --file kwinrc --group Plugins --key facetwindowsEnabled --type bool true
busctl --user call org.kde.KWin /KWin org.kde.KWin reconfigure >/dev/null 2>&1
busctl --user call org.kde.KWin /Scripting org.kde.kwin.Scripting start >/dev/null 2>&1
sleep 4
echo "loaded: $(busctl --user call org.kde.KWin /Scripting org.kde.kwin.Scripting isScriptLoaded s facetwindows 2>&1)" >> $R
if [ -n "${FACET_DIAG:-}" ]; then
  mkdir -p /tmp/tiny; printf 'import QtQuick\nItem { Component.onCompleted: console.warn("TINY ok") }\n' > /tmp/tiny/main.qml
  for f in /tmp/tiny/main.qml /usr/share/kwin/scripts/facetwindows/contents/ui/main.qml; do
    sid=$(busctl --user call org.kde.KWin /Scripting org.kde.kwin.Scripting loadDeclarativeScript ss "$f" "t$RANDOM" | awk '{print $2}')
    echo "load $f -> $sid" >> $R
    busctl --user call org.kde.KWin /Scripting/Script$sid org.kde.kwin.Script run >> $R 2>&1
  done
  sleep 3
fi
konsole_n=$(pgrep -c konsole); echo "konsoles running: $konsole_n" >> $R
sleep 2
ids() { python3 -c 'import json,sys; print(",".join(w["id"] for w in json.load(open(sys.argv[1])) if "konsole" in (w["app"]+w["cls"]).lower()))' "$J" 2>/dev/null; }
n() { local i; i="$(ids)"; [ -z "$i" ] && echo 0 || echo "$i" | tr ',' '\n' | wc -l; }
cp "$J" /tmp/windows-1.json 2>/dev/null
[ "$(n)" = 2 ] && ok "window list: 2 Konsole windows" || bad "window list: $(cat $J 2>&1)"
# 4.0: the list has a "title" field for Niri's previews; the KDE script leaves it empty, and the folder is yours alone
grep -q '"title": "[^"]\|caption' "$J" 2>/dev/null && bad "titles leaked into the file" || ok "no window titles in the file"
[ "$(stat -c %a "$XDG_RUNTIME_DIR/facet")" = 700 ] && ok "the list's folder is private" || bad "the list's folder is open: $(stat -c %a "$XDG_RUNTIME_DIR/facet")"
# minimize the front one: its preview must still show
busctl --user call org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component invokeShortcut s "Window Minimize" >/dev/null 2>&1; sleep 2
grep -q '"min": true' "$J" && ok "minimized window listed as minimized" || bad "minimize not seen: $(cat $J)"
facet-windows peek "$(ids)" 300 700 >/dev/null; sleep 2
timeout 5 busctl --user call org.kde.KWin /KWin org.kde.KWin currentDesktop >/dev/null 2>&1 && ok "KWin still answering" || bad "KWin stuck after previews"
grep -q "facetwindows: previews shown" /tmp/kw.log && ok "previews shown for both" || bad "previews not shown"
facet-windows unpeek "" >/dev/null; sleep 1
r="$(facet-windows close 'not-a-window' 2>&1)"; case "$r" in *false*) ok "junk id refused";; *) bad "junk id: $r";; esac
r="$(facet-windows closeall '{00000000-0000-0000-0000-000000000000}' 300 300 2>&1)"; sleep 1
[ "$(n)" = 2 ] && ok "unknown window: nothing closed" || bad "unknown window closed something"
facet-windows close "$(ids | cut -d, -f1)" >/dev/null; sleep 3
[ "$(n)" = 1 ] && ok "Close: one window closed" || bad "Close: $(n) left"
facet-windows closeall "$(ids)" >/dev/null; sleep 3
[ "$(n)" = 0 ] && ok "Close all: none left" || bad "Close all: $(n) left"
echo "done" >> $R
IN
chmod +x /tmp/ws.sh
KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1 QT_FORCE_STDERR_LOGGING=1 QT_LOGGING_RULES="js.debug=true;qml.debug=true;kwin_scripting.debug=true;kwin_scripting=true" dbus-run-session -- timeout 90 kwin_wayland --virtual --no-lockscreen --width 1600 --height 900 --exit-with-session /tmp/ws.sh > /tmp/kw.log 2>&1
cat $R
[ -n "${FACET_DIAG:-}" ] && tail -n 80 /tmp/kw.log
grep -iE "facetwindows|main.qml|org.facet|scripting|qml|error|warn" /tmp/kw.log | grep -v "^libEGL\|mesa" | head -60
grep -q "^done" $R && ! grep -q FAIL $R && echo WINDOWS-OK
