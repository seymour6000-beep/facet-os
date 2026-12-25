#!/usr/bin/env bash
# Behaviour tests for Facet's shell scripts, using fake system commands.
# Needs to be run as root on a scratch machine (it links /usr/libexec/facet).
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SF="$ROOT/system_files"
T="$(mktemp -d)"; FAKE="$T/bin"; mkdir -p "$FAKE"
LOG="$T/log"; : > "$LOG"
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "  ok   $1"; }
bad() { fail=$((fail+1)); echo "  FAIL $1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

# /usr/libexec/facet -> repo copy (scripts source it by absolute path)
if [ ! -e /usr/libexec/facet ]; then ln -s "$SF/usr/libexec/facet" /usr/libexec/facet; LINKED=1; fi

mk() { printf '#!/usr/bin/env bash\necho "%s $*" >> "%s"\n%s\n' "$1" "$LOG" "${2:-}" > "$FAKE/$1"; chmod +x "$FAKE/$1"; }
mk busctl 'case "$*" in *"status org.kde.plasmashell"*) exit 0;; *evaluateScript*) echo "s \"\"";; esac'
mk notify-send
mk kwriteconfig6
mk plasma-apply-colorscheme
mk plasma-apply-wallpaperimage
mk xdg-settings
mk kscreen-doctor 'echo "{\"outputs\":[]}"'
mk flatpak 'case "$1" in
  info) app="${@: -1}"; [ "$app" = com.google.Chrome ] && [ -f "'"$T"'/chrome-installed" ] && exit 0; [ -f "'"$T"'/inst-$app" ] && exit 0; exit 1;;
  install) [ -n "${FAIL_INSTALL:-}" ] && exit 1; for a in "$@"; do case "$a" in *.*.*) touch "'"$T"'/inst-$a";; esac; done
           case "$*" in *com.google.Chrome*) touch "'"$T"'/chrome-installed";; esac;;
esac'
mk pkexec '[ -n "${DENY:-}" ] && exit 126; exit 0'
mk systemctl
mk loginctl
mk efibootmgr 'cat "'"$T"'/efi" 2>/dev/null'
mk bootc 'case "$1" in status) cat "'"$T"'/bootc.json";; switch) [ -n "${FAIL_SWITCH:-}" ] && exit 1; exit 0;; esac'
export PATH="$FAKE:$SF/usr/bin:$PATH"
export FACET_WARM=0   # facet-session must not start the real quick start in tests
export HOME="$T/home" XDG_STATE_HOME="$T/home/.local/state"; mkdir -p "$HOME"
ST="$XDG_STATE_HOME/facet"

echo "facet-session"
cat > "$FAKE/qs" <<EOF
#!/usr/bin/env bash
echo "qs start welcome=\$FACET_WELCOME setup=\$FACET_SETUP live=\$FACET_LIVE autohide=\${FACET_AUTOHIDE:-unset}" >> "$LOG"
n=\$(cat "$T/qsruns" 2>/dev/null || echo 0); echo \$((n+1)) > "$T/qsruns"
exit \${QS_RC:-1}
EOF
chmod +x "$FAKE/qs"
QS_RC=1 timeout 30 facet-session; rc=$?
check "gives up after 3 crashes" '[ "$(cat $T/qsruns)" = 3 ] && [ $rc = 1 ]'
check "restores Plasma panel after crashes" 'grep -q "loadTemplate" "$LOG"'
check "warns the user" 'grep -q "^notify-send" "$LOG"'
check "welcome tour only on first start" '[ "$(grep -c "qs start welcome=1" $LOG)" = 1 ] && [ "$(grep -c "qs start welcome=0" $LOG)" = 2 ]'
check "first login set dark look + wallpaper" 'grep -q "plasma-apply-colorscheme BreezeDark" "$LOG" && grep -q "VertexPrism" "$LOG" && grep -q "^kscreen-doctor\|facet-display" "$LOG"'
check "first login set keyboard shortcuts" 'grep -q "Meta+Space" "$LOG" && grep -q "ModifierOnlyShortcuts" "$LOG"'
: > "$LOG"; rm -f "$T/qsruns"
QS_RC=0 timeout 30 facet-session; rc=$?
check "clean exit stops the loop" '[ "$(cat $T/qsruns)" = 1 ] && [ $rc = 0 ]'
check "welcome not shown on second login" 'grep -q "welcome=0" "$LOG" && ! grep -q "welcome=1" "$LOG"'
check "look applied only once" '! grep -q plasma-apply-colorscheme "$LOG"'
echo "taskbar restarted for an update is not a crash (3.9.4, #35)"
# first run: auto-restart leaves its note and stops the shell (code 143); second run: quits cleanly
cp "$FAKE/qs" "$T/qs.session"
cat > "$FAKE/qs" <<EOF
#!/usr/bin/env bash
n=\$(cat "$T/qsruns" 2>/dev/null || echo 0); echo \$((n+1)) > "$T/qsruns"
if [ "\$n" = 0 ] && [ -n "\${RELOAD_FIRST:-}" ]; then date +%s > "$ST/shell-reload"; exit 143; fi
exit \${QS_RC:-0}
EOF
chmod +x "$FAKE/qs"
rm -f "$T/qsruns"; RELOAD_FIRST=1 timeout 30 facet-session 2> "$T/sess.err"; rc=$?
check "started again straight away, session carries on" '[ "$(cat $T/qsruns)" = 2 ] && [ $rc = 0 ]'
check "not logged as a crash (no bug report)" '! grep -q "shell exited with code" "$T/sess.err" && grep -q "restarted to use the new update" "$T/sess.err"'
check "note used up" '[ ! -f "$ST/shell-reload" ]'
# an old note must not hide a real crash
echo $(( $(date +%s) - 600 )) > "$ST/shell-reload"
rm -f "$T/qsruns"; QS_RC=143 timeout 30 facet-session 2> "$T/sess.err"; rc=$?
cp "$T/qs.session" "$FAKE/qs"
check "old note: real crashes still counted and reported" '[ "$(cat $T/qsruns)" = 3 ] && [ $rc = 1 ] && grep -q "shell exited with code 143" "$T/sess.err"'
: > "$LOG"
facet-session --classic >/dev/null 2>&1
check "--classic restores panel and remembers" '[ -f "$ST/classic" ] && grep -q loadTemplate "$LOG"'
: > "$LOG"; rm -f "$T/qsruns"
timeout 10 facet-session; check "classic mode: Facet does not start" '[ ! -f "$T/qsruns" ]'
rm -f "$ST/classic"

echo "auto sign-in: Vertex after the PIN (1.2.2)"
cp "$FAKE/busctl" "$T/busctl.bak"
mkdir -p "$T/autoroot/etc/plasmalogin.conf.d"
printf '[Autologin]\nUser=%s\n' "$(id -un)" > "$T/autoroot/etc/plasmalogin.conf.d/zz-facet-autologin.conf"
cat > "$FAKE/busctl" <<BUSCTL
#!/usr/bin/env bash
case "\$*" in
  *GetActive*) n=\$(cat "$T/lockcalls" 2>/dev/null || echo 0); echo \$((n+1)) > "$T/lockcalls"
               if [ "\$n" -lt 4 ]; then echo "b true"; else echo "b false"; echo "unlocked-at-\$n" >> "$LOG"; fi ;;
  *"status org.kde.plasmashell"*) exit 0 ;;
  *evaluateScript*) echo 's ""' ;;
esac
BUSCTL
chmod +x "$FAKE/busctl"
rm -rf "$ST"; mkdir -p "$ST"; : > "$LOG"; rm -f "$T/qsruns" "$T/lockcalls"
FACET_ROOT="$T/autoroot" QS_RC=0 timeout 30 facet-session
check "waits for the PIN, then starts Facet" 'grep -E "unlocked-at|qs start" "$LOG" | head -1 | grep -q unlocked-at && grep -q "qs start" "$LOG"'
rm -f "$T/lockcalls"; : > "$LOG"; rm -f "$T/qsruns"
FACET_ROOT="$T/no-autologin" QS_RC=0 timeout 30 facet-session
check "no auto sign-in: no waiting" '[ ! -f "$T/lockcalls" ] && grep -q "qs start" "$LOG"'
cp "$T/busctl.bak" "$FAKE/busctl"

echo "files look (1.3.4)"
: > "$LOG"; facet-files-look apply
check "Facet colours, icons and tidy Files window" 'grep -q "plasma-apply-colorscheme FacetGlass" "$LOG" && grep -q "Theme Facet" "$LOG" && grep -q "MenuBar Disabled" "$LOG"'
: > "$LOG"; facet-files-look undo
check "undo goes back to Breeze" 'grep -q "plasma-apply-colorscheme BreezeDark" "$LOG" && grep -q "Theme breeze-dark" "$LOG"'
facet-files-look nonsense 2>/dev/null; check "unknown option refused" '[ $? = 2 ]'

echo "crystal icons everywhere (1.6.5)"
mk kreadconfig6 'echo "${ICON_THEME:-Facet}"'
mkdir -p "$HOME/.cache" "$ST"; touch "$ST/files-look-v1"   # a PC that already had 1.3.4
echo old > "$HOME/.cache/icon-cache.kcache"; rm -f "$ST/icons-v2"
: > "$LOG"; /usr/libexec/facet/firstlogin >/dev/null 2>&1
check "old icon cache cleared once" '[ ! -f "$HOME/.cache/icon-cache.kcache" ] && [ -f "$ST/icons-v2" ]'
echo old > "$HOME/.cache/icon-cache.kcache"; /usr/libexec/facet/firstlogin >/dev/null 2>&1
check "not cleared again at the next sign-in" '[ -f "$HOME/.cache/icon-cache.kcache" ]'
check "the icon theme is not forced back on" '! grep -q "^kwriteconfig6.*Icons --key Theme" "$LOG"'

echo "lock screen background (2.0.1)"
mk kreadconfig6 'case "$*" in *"--key Image"*) echo "${LOCK_IMG:-}";; *) echo "${ICON_THEME:-Facet}";; esac'
rm -f "$ST/lockbg-v2"; : > "$LOG"; LOCK_IMG="file:///usr/share/wallpapers/FacetSignIn/" /usr/libexec/facet/firstlogin >/dev/null 2>&1
check "1.x lock picture swapped for Northern Shore" 'grep -q "kscreenlockerrc.*--key Image file:///usr/share/wallpapers/VertexShore/" "$LOG" && [ -f "$ST/lockbg-v2" ]'
rm -f "$ST/lockbg-v2"; : > "$LOG"; LOCK_IMG="file:///home/me/cat.jpg" /usr/libexec/facet/firstlogin >/dev/null 2>&1
check "your own lock picture is kept" '! grep -q "VertexShore" "$LOG"'
: > "$LOG"; LOCK_IMG="file:///usr/share/wallpapers/FacetSignIn/" /usr/libexec/facet/firstlogin >/dev/null 2>&1
check "only once" '! grep -q "VertexShore" "$LOG"'
rm -f "$ST/lockbg-v3"; : > "$LOG"; LOCK_IMG="file:///usr/share/wallpapers/VertexRidgeline/" /usr/libexec/facet/firstlogin >/dev/null 2>&1
check "3.7.0: removed Ridgeline lock picture swapped for Northern Shore" 'grep -q "kscreenlockerrc.*--key Image file:///usr/share/wallpapers/VertexShore/" "$LOG" && [ -f "$ST/lockbg-v3" ]'
rm -f "$ST/lockbg-v3"; : > "$LOG"; LOCK_IMG="file:///home/me/cat.jpg" /usr/libexec/facet/firstlogin >/dev/null 2>&1
check "3.7.0: your own lock picture still kept" '! grep -q "VertexShore" "$LOG"'

echo "window frames (2.0.2)"
mkdir -p "$T/prismroot/usr/lib64/qt6/plugins/org.kde.kdecoration3"; : > "$T/prismroot/usr/lib64/qt6/plugins/org.kde.kdecoration3/org.vertex.prism.so"
rm -f "$ST/round-corners"; : > "$LOG"; FACET_ROOT="$T/prismroot" facet-look frames
check "cut corners: Vertex Prism frame" 'grep -q "kwinrc --group org.kde.kdecoration2 --key library org.vertex.prism" "$LOG" && grep -q "reconfigure" "$LOG"'
: > "$LOG"; FACET_ROOT="$T/prismroot" facet-look corners round
check "rounded: back to Breeze" 'grep -q "kdecoration2 --key library org.kde.breeze" "$LOG" && grep -q "kdecoration2 --key theme Breeze" "$LOG" && [ "$(facet-look corners status)" = round ]'
: > "$LOG"; FACET_ROOT="$T/prismroot" facet-look corners cut
check "cut again: Vertex Prism frame" 'grep -q "kdecoration2 --key library org.vertex.prism" "$LOG"'
: > "$LOG"; FACET_ROOT="$T/noprism" facet-look frames
check "plugin missing: stays on Breeze" '! grep -q "org.vertex.prism" "$LOG"'
rm -f "$ST/round-corners"

echo "corner styles (3.8.0)"
for st in gem sharp; do
  : > "$LOG"; FACET_ROOT="$T/prismroot" facet-look corners $st
  check "$st: remembered, Vertex Prism frame, no round marker" '[ "$(facet-look corners status)" = '$st' ] && [ ! -f "$ST/round-corners" ] && grep -q "kdecoration2 --key library org.vertex.prism" "$LOG"'
done
for st in soft leaf; do
  : > "$LOG"; FACET_ROOT="$T/prismroot" facet-look corners $st
  check "$st: remembered, rounded marker for apps, Breeze frame" '[ "$(facet-look corners status)" = '$st' ] && [ -f "$ST/round-corners" ] && grep -q "kdecoration2 --key library org.kde.breeze" "$LOG"'
done
for st in notch mirror; do
  FACET_ROOT="$T/prismroot" facet-look corners $st
  check "3.9.0 $st: remembered, cut family" '[ "$(facet-look corners status)" = '$st' ] && [ ! -f "$ST/round-corners" ]'
done
FACET_ROOT="$T/prismroot" facet-look corners bubble
check "3.9.0 bubble: remembered, rounded family" '[ "$(facet-look corners status)" = bubble ] && [ -f "$ST/round-corners" ]'
FACET_ROOT="$T/prismroot" facet-look corners leaf
facet-look accent-animate on
check "3.9.0 animated accent on" '[ "$(facet-look accent-animate status)" = on ] && [ -f "$ST/accent-animated" ]'
facet-look accent-animate off
check "3.9.0 animated accent off" '[ "$(facet-look accent-animate status)" = off ]'
facet-look corners bubbly >/dev/null 2>&1; rc=$?
check "unknown style refused, choice kept" '[ $rc = 2 ] && [ "$(facet-look corners status)" = leaf ]'
for ac in sky neon silver; do facet-look accent $ac; done
check "3.9.0 new accents accepted" '[ "$(facet-look accent status)" = silver ]'
facet-look accent vertex
rm -f "$ST/corner-style"; touch "$ST/round-corners"
check "from before 3.8.0: rounded marker alone reads as Rounded" '[ "$(facet-look corners status)" = round ]'
rm -f "$ST/round-corners"
check "nothing saved: Halo (5.0)" '[ "$(facet-look corners status)" = halo ]'
facet-look corners cut; rm -f "$ST/corner-style" "$ST/round-corners"

echo "taskbar windows and screen corners (1.7.1)"
rm -f "$ST/edges-v1"; : > "$LOG"; /usr/libexec/facet/firstlogin >/dev/null 2>&1
check "KWin's previews script switched on" 'grep -q "kwriteconfig6 --file kwinrc --group Plugins --key facetwindowsEnabled --type bool true" "$LOG"'
check "top-right corner (and every other corner/edge) does nothing" 'grep -q "group ElectricBorders --key TopRight None" "$LOG" && grep -q "group ElectricBorders --key TopLeft None" "$LOG" && grep -q "group Windows --key ElectricBorders 0" "$LOG" && grep -q "group Effect-overview --key BorderActivate 9" "$LOG" && [ -f "$ST/edges-v1" ]'
: > "$LOG"; /usr/libexec/facet/firstlogin >/dev/null 2>&1
check "corners set only once (your own choice wins later)" '! grep -q "ElectricBorders" "$LOG"'
cp "$FAKE/busctl" "$T/busctl.bak" 2>/dev/null
mk busctl 'echo "b true"'
: > "$LOG"; facet-windows close "{0a1b2c3d-1111-2222-3333-444455556666}" >/dev/null
check "facet-windows: asks the windows service" 'grep -q "busctl --user --timeout=3 call org.facet.Windows /org/facet/Windows org.facet.Windows Command ssii close {0a1b2c3d-1111-2222-3333-444455556666} 0 0" "$LOG"'
: > "$LOG"
check "facet-windows: unknown action refused" '! facet-windows reboot x 2>/dev/null && [ ! -s "$LOG" ]'
check "facet-windows: odd position refused" '! facet-windows peek x "1;id" 0 2>/dev/null && [ ! -s "$LOG" ]'
[ -f "$T/busctl.bak" ] && cp "$T/busctl.bak" "$FAKE/busctl"

echo "middle-click autoscroll (1.7.2)"
: > "$LOG"; touch "$T/chrome-installed"; facet-chrome https://example.com
check "Chrome opened with middle-click autoscroll" 'grep -q "flatpak run com.google.Chrome --enable-blink-features=MiddleClickAutoscroll https://example.com" "$LOG"'
rm -f "$T/chrome-installed"
CF="$HOME/.var/app/com.google.Chrome/config/chrome-flags.conf"; mkdir -p "$(dirname "$CF")"; echo "--my-own-flag" > "$CF"
/usr/libexec/facet/firstlogin >/dev/null 2>&1; /usr/libexec/facet/firstlogin >/dev/null 2>&1
check "added to Chrome's flags file once, your own flags kept" '[ "$(grep -c MiddleClickAutoscroll "$CF")" = 1 ] && grep -q -- "--my-own-flag" "$CF"'

echo "auto restart (1.7.1)"
AR=/usr/libexec/facet/auto-restart
cp "$FAKE/qs" "$T/qs.bak" 2>/dev/null
ar() { # restart-wanted JSON, gaming exit code
    printf '#!/usr/bin/env bash\ncase "$1" in restart-wanted) echo %q;; gaming) exit %s;; download) echo "fu download" >> %q;; esac\n' "$1" "$2" "$LOG" > "$FAKE/facet-update"
    printf '#!/usr/bin/env bash\necho "qs $*" >> %q\n' "$LOG" > "$FAKE/qs"; chmod +x "$FAKE/facet-update" "$FAKE/qs"
    : > "$LOG"; bash "$AR"
}
ar '{"want": true, "stage": "staged", "version": "1.7.1", "snoozed": false}' 1
check "staged + asked: countdown card" 'grep -q "qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call updates restartask 1.7.1" "$LOG"'
ar '{"want": true, "stage": "staged", "version": "1.7.1", "snoozed": false}' 0
check "during a game: waits" '! grep -q restartask "$LOG"'
RD="${XDG_RUNTIME_DIR:-}"; export XDG_RUNTIME_DIR="$T/xrd"; mkdir -p "$T/xrd/facet"; : > "$T/xrd/facet/locked"
ar '{"want": true, "stage": "staged", "version": "1.7.1", "snoozed": false}' 1
check "screen locked: waits (4.0)" '! grep -q restartask "$LOG"'
rm -f "$T/xrd/facet/locked"
ar '{"want": true, "stage": "staged", "version": "1.7.1", "snoozed": true}' 1
check "Not now: waits" '! grep -q restartask "$LOG"'
ar '{"want": true, "stage": "available", "version": "1.7.1", "snoozed": false}' 1
check "available + asked: downloads it" 'grep -q "fu download" "$LOG" && ! grep -q restartask "$LOG"'
ar '{"want": false, "stage": "staged", "version": "1.7.1", "snoozed": false}' 1
check "not asked: nothing" '[ ! -s "$LOG" ]'

echo "update went in without a restart (1.8.0)"
export FACET_RUN_DIR="$T/run"; mkdir -p "$FACET_RUN_DIR"; export FACET_RELOAD_WAIT=0
printf '#!/usr/bin/env bash\ncase "$1" in restart-wanted) echo "{\\"want\\": false}";; gaming) exit ${GAMING:-1};; esac\n' > "$FAKE/facet-update"; chmod +x "$FAKE/facet-update"
sleep 300 & SHELLPID=$!
mk pgrep 'case "$*" in *-of*) echo '"$SHELLPID"';; *) exit 1;; esac'
mk systemd-run
mk systemctl
echo '{"version": "1.8.1", "time": 0}' > "$FACET_RUN_DIR/live.json"; touch -d "+1 minute" "$FACET_RUN_DIR/live.json"
rm -f "$ST/live-reloaded"
: > "$LOG"; GAMING=0 bash "$AR"
check "during a game: the taskbar is left alone" '! grep -q notify-send "$LOG" && kill -0 $SHELLPID'
: > "$T/xrd/facet/locked"; : > "$LOG"; bash "$AR"
check "screen locked: the shell (and its lock screen) is left alone (4.0)" '! grep -q notify-send "$LOG" && kill -0 $SHELLPID'
rm -f "$T/xrd/facet/locked"; if [ -n "$RD" ]; then export XDG_RUNTIME_DIR="$RD"; else unset XDG_RUNTIME_DIR; fi
: > "$LOG"; bash "$AR"
check "taskbar started again with the new files" '! kill -0 $SHELLPID 2>/dev/null'
check "comes back even if the session doesn't restart it" 'grep -q "systemd-run --user --collect --setenv=FACET_RESTARTED=1 /usr/bin/facet-session" "$LOG"'
check "leaves the on-purpose note before stopping it (3.9.4, #35)" 'grep -B1 "kill -TERM \"\$pid\"" "$SF/usr/libexec/facet/auto-restart" | grep -q "shell-reload"'
check "note cleared when it had to start the session itself" '[ ! -f "$ST/shell-reload" ]'
check "user services reloaded" 'grep -q "systemctl --user daemon-reload" "$LOG"'
check "says it's installed, no restart needed" 'grep -q "notify-send.*Vertex OS 1.8.1 is installed No restart needed" "$LOG"'
: > "$LOG"; bash "$AR"
check "only once per update" '! grep -q notify-send "$LOG"'
rm -f "$FAKE/pgrep" "$FAKE/systemd-run" "$FAKE/systemctl" "$FAKE/facet-update" "$FACET_RUN_DIR/live.json"; unset FACET_RUN_DIR FACET_RELOAD_WAIT
rm -f "$FAKE/facet-update"; [ -f "$T/qs.bak" ] && cp "$T/qs.bak" "$FAKE/qs"

echo "live USB session"
mkdir -p "$T/liveroot/etc"; echo live > "$T/liveroot/etc/facet-live"
rm -rf "$ST"; mkdir -p "$ST"; : > "$LOG"; rm -f "$T/qsruns"
FACET_ROOT="$T/liveroot" QS_RC=0 timeout 30 facet-session
check "live USB: no PIN setup or tour, Install button on" 'grep -q "qs start welcome=0 setup=0 live=1" "$LOG"'
check "normal sign-in never forces the setup screen (1.0.3)" '! grep -q "setup=1" "$LOG"'
check "auto-hide taskbar off by default (1.1.2)" '! grep -q "autohide=1" "$LOG"'
echo "facet-taskbar (1.1.2)"
check "status off by default" '[ "$(facet-taskbar autohide status)" = off ]'
facet-taskbar autohide on;  check "turned on and remembered" '[ "$(facet-taskbar autohide status)" = on ] && [ -f "$ST/taskbar-autohide" ]'
facet-taskbar autohide off; check "turned off again" '[ "$(facet-taskbar autohide status)" = off ]'
facet-taskbar autohide maybe >/dev/null 2>&1; check "bad value refused" '[ $? = 2 ]'
check "live USB: first-login tweaks skipped" '! grep -q plasma-apply-colorscheme "$LOG"'

echo "firstlogin browser default"
: > "$LOG"; touch "$T/chrome-installed"
/usr/libexec/facet/firstlogin
check "Chrome set as default browser once installed" 'grep -q "xdg-settings set default-web-browser com.google.Chrome.desktop" "$LOG" && [ -f "$ST/browser-v1" ]'
rm -f "$T/chrome-installed"

echo "firstlogin animated background (1.1.0)"
mkdir -p "$T/root/usr/share/plasma/wallpapers/org.facet.aurora"
rm -f "$ST/look-v2"; : > "$LOG"
FACET_ROOT="$T/root" /usr/libexec/facet/firstlogin
check "switches every screen to the animated aurora once" 'grep -q "evaluateScript.*org.facet.aurora" "$LOG" && [ -f "$ST/look-v2" ]'
: > "$LOG"; FACET_ROOT="$T/root" /usr/libexec/facet/firstlogin
check "not again on the next sign-in (keeps your choice)" '! grep -q "org.facet.aurora" "$LOG"'
: > "$LOG"; facet-wallpaper off
check "Background tile off: still Vertex Prism picture (3.7.0)" 'grep -q "evaluateScript.*org.kde.image.*VertexPrism" "$LOG" && [ -f "$ST/wallpaper-still" ]'
: > "$LOG"; facet-wallpaper on
check "Background tile on: animated again" 'grep -q "evaluateScript.*org.facet.aurora" "$LOG" && [ ! -f "$ST/wallpaper-still" ]'

echo "wallpaper set (3.7.0)"
: > "$LOG"; facet-wallpaper shore
check "KDE: a named picture is applied" 'grep -q "evaluateScript.*org.kde.image.*VertexShore" "$LOG" && [ "$(facet-wallpaper current)" = shore ] && [ "$(facet-wallpaper status)" = off ]'
facet-wallpaper nonsense >/dev/null 2>&1; rc=$?
check "unknown picture refused, choice unchanged" '[ $rc = 2 ] && [ "$(facet-wallpaper current)" = shore ]'
check "lists all of them" '[ "$(facet-wallpaper list | wc -l)" = 24 ]'
VERTEX_COMPOSITOR=niri facet-wallpaper eclipse
check "Niri: one of the newest pictures can be picked" '[ "$(cat "$ST/wallpaper")" = eclipse ]'
: > "$LOG"; VERTEX_COMPOSITOR=niri facet-wallpaper lattice
check "Niri: choice remembered for the shell, Plasma untouched" '[ "$(cat "$ST/wallpaper")" = lattice ] && [ -f "$ST/wallpaper-still" ] && ! grep -q evaluateScript "$LOG"'
VERTEX_COMPOSITOR=niri facet-wallpaper on
check "Niri: animated again" '[ "$(cat "$ST/wallpaper")" = on ] && [ ! -f "$ST/wallpaper-still" ] && [ "$(facet-wallpaper status)" = on ]'
echo ridgeline > "$ST/wallpaper"
check "a pre-3.7.0 Ridgeline choice becomes Vertex Prism" '[ "$(facet-wallpaper current)" = prism ]'
echo off > "$ST/wallpaper"
check "a pre-3.7.0 still choice becomes Vertex Prism" '[ "$(facet-wallpaper current)" = prism ]'
VERTEX_COMPOSITOR=niri facet-wallpaper ridgeline
check "old ridgeline command still works (gives Prism)" '[ "$(cat "$ST/wallpaper")" = prism ]'
VERTEX_COMPOSITOR=niri facet-settings set wallpaper glow
check "Settings can pick a picture" '[ "$(cat "$ST/wallpaper")" = glow ]'
check "Settings reports the picture" 'facet-settings get | python3 -c "import json,sys; d=json.load(sys.stdin); assert d[\"background\"]==\"glow\" and d[\"wallpaper\"]==\"off\""'
VERTEX_COMPOSITOR=niri facet-wallpaper on

echo "facet-mouse (1.1.1: no pointer acceleration)"
cat > "$FAKE/busctl" <<'EOB'
#!/usr/bin/env bash
echo "busctl $*" >> "$FACET_TEST_LOG"
case "$*" in
  *"status org.kde.plasmashell"*) exit 0 ;;
  *evaluateScript*) echo 's ""' ;;
  *"/org/kde/KWin/InputDevice org.kde.KWin.InputDeviceManager devicesSysNames"*) echo 'as 3 "event3" "event7" "event9"' ;;
  *"get-property"*event3*" pointer") echo "b true" ;;
  *"get-property"*event3*" touchpad") echo "b false" ;;
  *"get-property"*event3*supportsPointerAccelerationProfileFlat) echo "b true" ;;
  *"get-property"*event7*" pointer") echo "b false" ;;
  *"get-property"*event9*" pointer") echo "b true" ;;
  *"get-property"*event9*" touchpad") echo "b true" ;;
  *"get-property"*) echo "b false" ;;
esac
EOB
chmod +x "$FAKE/busctl"; export FACET_TEST_LOG="$LOG"
rm -f "$ST/mouse-accel"; : > "$LOG"; facet-mouse apply
check "default: mouse set to flat (no acceleration)" 'grep -q "set-property org.kde.KWin /org/kde/KWin/InputDevice/event3 org.kde.KWin.InputDevice pointerAccelerationProfileFlat b true" "$LOG" && grep -q "event3 org.kde.KWin.InputDevice pointerAccelerationProfileAdaptive b false" "$LOG"'
check "keyboards and touchpads left alone" '! grep -q "set-property.*event7" "$LOG" && ! grep -q "set-property.*event9" "$LOG"'
: > "$LOG"; facet-mouse adaptive
check "switch back to acceleration (remembered)" 'grep -q "event3 org.kde.KWin.InputDevice pointerAccelerationProfileAdaptive b true" "$LOG" && [ "$(facet-mouse status)" = adaptive ]'
: > "$LOG"; facet-mouse apply
check "choice kept at next sign-in" 'grep -q "pointerAccelerationProfileFlat b false" "$LOG"'
rm -f "$ST/mouse-accel"
mk busctl 'case "$*" in *"status org.kde.plasmashell"*) exit 0;; *evaluateScript*) echo "s \"\"";; esac'

echo "firstlogin Ctrl+Alt+Del (1.1.1)"
rm -f "$ST/keys-power-v1"; : > "$LOG"; /usr/libexec/facet/firstlogin
check "Ctrl+Alt+Del moved from KDE's log-out screen to the Facet power menu" 'grep -q "kwriteconfig6 --file kglobalshortcutsrc --group ksmserver --key Log Out none,Ctrl+Alt+Del,Show Logout Screen" "$LOG" && grep -q "group facet-power.desktop --key _launch Ctrl+Alt+Del" "$LOG"'
: > "$LOG"; /usr/libexec/facet/firstlogin
check "only once" '! grep -q "facet-power.desktop" "$LOG"'

echo "firstlogin Super+G game mode bar (2.0.0)"
rm -f "$ST/keys-gamebar-v1"; : > "$LOG"; /usr/libexec/facet/firstlogin
check "Super+G opens the game mode bar" 'grep -q "kwriteconfig6 --file kglobalshortcutsrc --group services --group facet-gamebar.desktop --key _launch Meta+G" "$LOG" && [ -f "$ST/keys-gamebar-v1" ]'
: > "$LOG"; /usr/libexec/facet/firstlogin
check "only once" '! grep -q "facet-gamebar.desktop" "$LOG"'

echo "firstlogin Windows key opens the start menu (1.2.0)"
rm -f "$ST/keys-v2"; : > "$LOG"; /usr/libexec/facet/firstlogin
check "launcher shortcut not registered yet: tries again next sign-in" '[ ! -f "$ST/keys-v2" ]'
mk busctl 'case "$*" in *"status org.kde.plasmashell"*) exit 0;; *evaluateScript*) echo "s \"\"";; *allComponents*) echo "ao 3 \"/component/kwin\" \"/component/services_facet_launcher_desktop\" \"/component/ksmserver\"";; esac'
: > "$LOG"; /usr/libexec/facet/firstlogin
check "Windows key alone opens the Facet start menu" 'grep -q "kwriteconfig6 --file kwinrc --group ModifierOnlyShortcuts --key Meta org.kde.kglobalaccel,/component/services_facet_launcher_desktop,org.kde.kglobalaccel.Component,invokeShortcut,_launch" "$LOG" && [ -f "$ST/keys-v2" ]'
mk busctl 'case "$*" in *"status org.kde.plasmashell"*) exit 0;; *evaluateScript*) echo "s \"\"";; esac'

echo "facet-settings (1.2.0)"
mk kreadconfig6 'echo "${KREAD_VALUE:-}"'
mk balooctl6
out="$(facet-settings get)"
check "reads every switch as JSON" 'python3 -c "import json,sys; d=json.loads(sys.argv[1]); assert set(d)=={\"wallpaper\",\"background\",\"mouse\",\"search\",\"motion\",\"warm\",\"clips\",\"cliplen\",\"overlay\",\"needswindows\",\"screenoff\",\"sleep\",\"wol\",\"nightmode\",\"nightwarm\"}" "$out"'
check "search on by default" 'echo "$out" | grep -q "\"search\": \"on\""'
: > "$LOG"; facet-settings set search off
check "fast file search off" 'grep -q "Indexing-Enabled --type bool false" "$LOG" && grep -q "balooctl6 disable" "$LOG"'
: > "$LOG"; facet-settings set motion reduced
check "reduce motion: KDE animations off too" '[ -f "$ST/reduce-motion" ] && grep -q "AnimationDurationFactor 0" "$LOG"'
facet-settings set motion full; check "motion back" '[ ! -f "$ST/reduce-motion" ]'
facet-settings set "rm -rf" x >/dev/null 2>&1; check "unknown settings refused" '[ $? = 2 ]'
facet-settings set pins "steam,browser,app:org.kde.kate.desktop"; check "1.7.0: pin order saved" '[ "$(cat "$ST/pins")" = "steam,browser,app:org.kde.kate.desktop" ]'
facet-settings set pins 'steam;rm -rf ~' >/dev/null 2>&1; check "1.7.0: bad pin order refused" '[ $? = 2 ] && [ "$(cat "$ST/pins")" = "steam,browser,app:org.kde.kate.desktop" ]'

echo "facet-chrome"
: > "$LOG"; touch "$T/chrome-installed"
facet-chrome https://example.com
check "runs installed Chrome with URL" 'grep -q "flatpak run com.google.Chrome --enable-blink-features=MiddleClickAutoscroll https://example.com" "$LOG"'
rm -f "$T/chrome-installed"
# 1.2.3 fast path: Chrome's folder is enough, no "flatpak info" round trip.
QR="$T/qroot"; mkdir -p "$QR/var/lib/flatpak/app/com.google.Chrome/current/active/files" \
    "$QR/var/lib/flatpak/runtime/org.freedesktop.Platform/x86_64/24.08/active/files/lib"
printf '[Application]\nname=com.google.Chrome\nruntime=org.freedesktop.Platform/x86_64/24.08\n' > "$QR/var/lib/flatpak/app/com.google.Chrome/current/active/metadata"
echo chrome-bin > "$QR/var/lib/flatpak/app/com.google.Chrome/current/active/files/chrome"
echo libc > "$QR/var/lib/flatpak/runtime/org.freedesktop.Platform/x86_64/24.08/active/files/lib/libc.so"
: > "$LOG"; FACET_ROOT="$QR" facet-chrome https://example.org
check "fast path: opens Chrome without asking flatpak first" 'grep -q "flatpak run com.google.Chrome --enable-blink-features=MiddleClickAutoscroll https://example.org" "$LOG" && ! grep -q "flatpak info" "$LOG"'

echo "quick start (1.2.3)"
head -c 300000 /dev/zero > "$QR/var/lib/flatpak/app/com.google.Chrome/current/active/files/big-chrome-binary"
mkdir -p "$QR/var/lib/flatpak/runtime/org.freedesktop.Platform/x86_64/24.08/active/files/share"
echo unused > "$QR/var/lib/flatpak/runtime/org.freedesktop.Platform/x86_64/24.08/active/files/share/not-needed"
: > "$LOG"; out="$(FACET_ROOT="$QR" FACET_WARM_DELAY=0 bash "$SF/usr/libexec/facet/prewarm" 2>&1)"; rc=$?
check "reads Chrome's files and its runtime's libraries" '[ $rc = 0 ] && echo "$out" | grep -q "read 3 Chrome files"'
check "never starts Chrome itself" '! grep -q "flatpak run" "$LOG"'
facet-settings set warm off
out="$(FACET_ROOT="$QR" FACET_WARM_DELAY=0 bash "$SF/usr/libexec/facet/prewarm" 2>&1)"
check "switch off: does nothing" '[ -z "$out" ] && facet-settings get | grep -q "\"warm\": \"off\""'
facet-settings set warm on; check "switch back on" '[ ! -f "$ST/no-warm" ] && facet-settings get | grep -q "\"warm\": \"on\""'
mkdir -p "$QR/etc"; touch "$QR/etc/facet-live"
out="$(FACET_ROOT="$QR" FACET_WARM_DELAY=0 bash "$SF/usr/libexec/facet/prewarm" 2>&1)"
check "never on the live USB" '[ -z "$out" ]'
rm -f "$QR/etc/facet-live"; mkdir -p "$T/emptyroot"
out="$(FACET_ROOT="$T/emptyroot" FACET_WARM_DELAY=0 bash "$SF/usr/libexec/facet/prewarm" 2>&1)"; rc=$?
check "no Chrome installed: quietly does nothing" '[ $rc = 0 ] && [ -z "$out" ]'
check "facet-session starts it, unless told not to" 'grep -q "FACET_WARM:-1}\" = 0 ] || { setsid /usr/libexec/facet/prewarm" "$SF/usr/bin/facet-session"'

echo "facet-reboot-windows"
printf 'BootCurrent: 0002\nBootOrder: 0002,0000\nBoot0000* Windows Boot Manager\tHD(1,GPT,...)\nBoot0002* Fedora\tHD(1,GPT,...)\n' > "$T/efi"
: > "$LOG"; facet-reboot-windows
check "sets BootNext to the Windows entry and restarts" 'grep -q "pkexec efibootmgr --bootnext 0000" "$LOG" && grep -q "logoutAndReboot" "$LOG"'
: > "$LOG"; DENY=1 facet-reboot-windows; rc=$?
check "password cancelled: no restart" '[ $rc = 1 ] && ! grep -q logoutAndReboot "$LOG"'
printf 'Boot0002* Fedora\tHD(1)\n' > "$T/efi"; : > "$LOG"; facet-reboot-windows 2>/dev/null; rc=$?
check "no Windows entry: explains, no restart" '[ $rc = 1 ] && grep -q "^notify-send" "$LOG" && ! grep -q pkexec "$LOG"'

echo "facet-power / facet-open"
: > "$LOG"; facet-power shutdown; check "shutdown goes through Plasma" 'grep -q logoutAndShutdown "$LOG"'
facet-power bogus 2>/dev/null; check "unknown power action rejected" '[ $? = 2 ]'
out="$(facet-open --running)"; check "running list is valid JSON" 'echo "$out" | jq -e ".browser != null and .steam != null" >/dev/null'
: > "$LOG"; facet-open overview; check "overview calls KWin" 'grep -q "invokeShortcut s Overview" "$LOG"'
# Taskbar right-click menu targets (1.4.0)
mk dolphin; mk steam; mk plasma-systemmonitor; mk systemsettings; mk facet-files   # 4.0: folders open in Vertex Files
mkdir -p "$HOME/Downloads"
: > "$LOG"; facet-open files "$HOME/Downloads"; check "files: opens the folder asked for" 'grep -q "^facet-files $HOME/Downloads$" "$LOG"'
: > "$LOG"; facet-open files "$HOME/no-such-folder"; check "files: missing folder falls back to Home" 'grep -q "^facet-files $HOME$" "$LOG"'
: > "$LOG"; facet-open steam steam://open/games; check "steam: opens the Library page" 'grep -q "^steam steam://open/games$" "$LOG"'
: > "$LOG"; facet-open steam "--evil-flag"; check "steam: ignores anything that isn't a steam:// page" 'grep -q "^steam $" "$LOG"'
: > "$LOG"; facet-open steam "steam://run/123//-evil"; check "steam: only the Library, Store and Downloads pages" 'grep -q "^steam $" "$LOG"'
: > "$LOG"; facet-open steam steam://rungameid/1091500; check "steam: Play from Jump back in (2.0.0)" 'grep -q "^steam steam://rungameid/1091500$" "$LOG"'
: > "$LOG"; facet-open steam "steam://rungameid/12;-evil"; check "steam: game ids are digits only" 'grep -q "^steam $" "$LOG"'
: > "$LOG"; facet-open steam "steam://rungameid/"; check "steam: empty game id ignored" 'grep -q "^steam $" "$LOG"'
: > "$LOG"; facet-open files "Downloads"; check "files: only full folder paths" 'grep -q "^facet-files $HOME$" "$LOG"'
mk vertex-tasks; mk qs; : > "$LOG"; facet-open taskmanager; check "task manager opens (its own, 5.2)" 'grep -q "^vertex-tasks" "$LOG"'; rm -f "$FAKE/qs"; facet-open taskmanager; check "task manager: the KDE one without Quickshell" 'grep -q "^plasma-systemmonitor" "$LOG"'
: > "$LOG"; facet-open show-desktop; check "show desktop calls KWin" 'grep -q "invokeShortcut s Show Desktop" "$LOG"'
: > "$LOG"; facet-open datetime-settings; check "date & time settings open" 'grep -q "^systemsettings kcm_clock" "$LOG"'
rm -f "$FAKE/dolphin" "$FAKE/steam" "$FAKE/plasma-systemmonitor" "$FAKE/systemsettings"

echo "facet-game"
mk gamemoderun 'echo "ENV HDR=${DXVK_HDR:-0} PHDR=${PROTON_ENABLE_HDR:-0} WL=${PROTON_ENABLE_WAYLAND:-0}" >> "'"$LOG"'"'
mk mangohud 'exec "$@"'
printf '#!/usr/bin/env bash\nexit ${HDR_ON:-1}\n' > "$FAKE/facet-display"; chmod +x "$FAKE/facet-display"
: > "$LOG"; facet-game /games/run.exe --x
check "runs game through GameMode with its arguments" 'grep -q "gamemoderun /games/run.exe --x" "$LOG"'
check "HDR off when screen HDR is off" 'grep -q "ENV HDR=0 PHDR=0 WL=0" "$LOG"'
: > "$LOG"; HDR_ON=0 facet-game /games/run.exe
check "HDR on for DirectX 9-12 when screen HDR is on" 'grep -q "ENV HDR=1 PHDR=1 WL=1" "$LOG"'
: > "$LOG"; HDR_ON=0 FACET_HDR=0 FACET_HUD=1 facet-game /games/run.exe
check "per-game override + FPS overlay" 'grep -q "ENV HDR=0" "$LOG" && grep -q "^mangohud gamemoderun /games/run.exe" "$LOG"'
echo "facet-game DLSS (1.1.1)"
mk gamemoderun 'echo "NV ${PROTON_ENABLE_NVAPI:-0} ${DXVK_ENABLE_NVAPI:-0} ${PROTON_DLSS_UPGRADE:-0}" >> "'"$LOG"'"'
mkdir -p "$T/root/proc/driver/nvidia"; echo "NVRM version: 620.85.02" > "$T/root/proc/driver/nvidia/version"
: > "$LOG"; FACET_ROOT="$T/root" facet-game /games/run.exe
check "Nvidia card: DLSS layer on" 'grep -q "NV 1 1 0" "$LOG"'
: > "$LOG"; FACET_ROOT="$T/root" FACET_NVAPI=0 facet-game /games/run.exe
check "FACET_NVAPI=0 turns it off for one game" 'grep -q "NV 0 0 0" "$LOG"'
: > "$LOG"; FACET_ROOT="$T/root" FACET_DLSS_UPGRADE=1 facet-game /games/run.exe
check "FACET_DLSS_UPGRADE=1 asks for the newest DLSS" 'grep -q "NV 1 1 1" "$LOG"'
: > "$LOG"; FACET_ROOT="$T/none" facet-game /games/run.exe
check "no Nvidia card: nothing set" 'grep -q "NV 0 0 0" "$LOG"'
facet-game >/dev/null; check "no game given: shows help" '[ $? = 2 ]'
rm -f "$FAKE/facet-display"

echo "firstboot (system)"
STATE_DIR=/var/lib/facet; rm -rf "$STATE_DIR"
mkdir -p /usr/share/facet; HAD_REF=0; [ -f /usr/share/facet/image-ref ] && HAD_REF=1
echo "ghcr.io/me/facet-os:stable" > /usr/share/facet/image-ref
echo '{"status":{"booted":{"image":{"image":{"image":"ghcr.io/me/facet-os:stable","transport":"containers-storage"}}}}}' > "$T/bootc.json"
: > "$LOG"; FAIL_INSTALL=1 /usr/libexec/facet/firstboot 2>/dev/null; rc=$?
check "offline: fails so the service retries" '[ $rc = 1 ] && [ ! -f $STATE_DIR/firstboot-done ]'
check "switches local install to the online image" 'grep -q "bootc switch ghcr.io/me/facet-os:stable" "$LOG" && [ -f $STATE_DIR/tracking ]'
: > "$LOG"; /usr/libexec/facet/firstboot; rc=$?
check "installs Heroic, Lutris, ProtonUp-Qt (one by one)" 'grep -q "install --system -y --noninteractive flathub com.heroicgameslauncher.hgl$" "$LOG" && grep -q "flathub net.lutris.Lutris$" "$LOG" && grep -q "flathub net.davidotek.pupgui2$" "$LOG"'
check "installs everyday tools too (photos, PDF, calculator, firmware)" 'grep -q "flathub org.kde.gwenview$" "$LOG" && grep -q "flathub org.kde.okular$" "$LOG" && grep -q "flathub org.kde.kcalc$" "$LOG" && grep -q "flathub org.gnome.Firmware$" "$LOG"'
check "online: installs Chrome and finishes" '[ $rc = 0 ] && [ -f $STATE_DIR/firstboot-done ] && grep -q "install --system -y --noninteractive flathub com.google.Chrome" "$LOG"'
check "does not switch twice" '! grep -q "bootc switch" "$LOG"'
check "fetched the real online image once (and not again)" '[ -f $STATE_DIR/upgraded ] && ! grep -q "bootc upgrade" "$LOG"'
rm -rf "$STATE_DIR"; rm -f "$T/chrome-installed"
echo '{"status":{"booted":{"image":{"image":{"image":"ghcr.io/me/facet-os:stable","transport":"registry"}}}}}' > "$T/bootc.json"
: > "$LOG"; /usr/libexec/facet/firstboot
check "already following the online image: no switch" '! grep -q "bootc switch" "$LOG" && [ -f $STATE_DIR/tracking ]'
echo "firstboot: Windows clock fix"
mk timedatectl
had_adj=0; [ -f /etc/adjtime ] && { had_adj=1; cp /etc/adjtime "$T/adjtime.bak"; }
rm -rf "$STATE_DIR"; echo "Boot0000* Windows Boot Manager HD(1,GPT,...)" > "$T/efi"
: > "$LOG"; /usr/libexec/facet/firstboot >/dev/null 2>&1
check "Windows on the PC: hardware clock set to local time" 'grep -q "timedatectl set-local-rtc 1 --adjust-system-clock" "$LOG"'
: > "$LOG"; /usr/libexec/facet/firstboot >/dev/null 2>&1
check "clock change happens only once" '! grep -q timedatectl "$LOG"'
rm -rf "$STATE_DIR"; echo "Boot0001* Fedora HD(1,GPT,...)" > "$T/efi"
: > "$LOG"; /usr/libexec/facet/firstboot >/dev/null 2>&1
check "no Windows: clock left in UTC" '! grep -q timedatectl "$LOG"'
rm -rf "$STATE_DIR"; echo "Boot0000* Windows Boot Manager" > "$T/efi"
printf '#!/usr/bin/env bash\nexit 1\n' > "$FAKE/timedatectl"
/usr/libexec/facet/firstboot >/dev/null 2>&1
check "timedated unavailable: writes LOCAL to /etc/adjtime" 'grep -qx LOCAL /etc/adjtime'
rm -f /etc/adjtime; [ $had_adj = 1 ] && cp "$T/adjtime.bak" /etc/adjtime
rm -f "$FAKE/timedatectl" "$T/efi"

rm -rf "$STATE_DIR"; [ $HAD_REF = 0 ] && rm -f /usr/share/facet/image-ref

echo "== facet-media (1.3.0)"
MH="$T/mediahome"; mkdir -p "$MH/Videos"; : > "$MH/Videos/a b#1.mkv"; : > "$MH/Videos/song.mp3"
M() { HOME="$MH" XDG_STATE_HOME="$MH/state" PATH="$FAKE:$PATH" python3 -I "$SF/usr/bin/facet-media" "$@"; }
check "media: recent starts empty" '[ "$(M recent)" = "[]" ]'
M recent-add "$MH/Videos/a b#1.mkv"; M recent-add "$MH/Videos/song.mp3"; M recent-add "$MH/Videos/a b#1.mkv"
check "media: newest first, no duplicates" '[ "$(M recent)" = "[\"$MH/Videos/a b#1.mkv\", \"$MH/Videos/song.mp3\"]" ]'
check "media: missing file not added" '! M recent-add "$MH/nope.mkv"'
rm "$MH/Videos/song.mp3"
check "media: deleted files drop out" '[ "$(M recent)" = "[\"$MH/Videos/a b#1.mkv\"]" ]'
echo "garbage{" > "$MH/state/facet/player-recent.json"
check "media: broken recent file is ignored" '[ "$(M recent)" = "[]" ]'
for i in $(seq 1 30); do : > "$MH/Videos/v$i.mp4"; M recent-add "$MH/Videos/v$i.mp4"; done
check "media: keeps 20 recent" '[ "$(M recent | python3 -c "import json,sys; print(len(json.load(sys.stdin)))")" = 20 ]'
: > "$LOG"; : > "$MH/pic.png"
check "media: wallpaper uses Plasma's helper" 'M wallpaper "$MH/pic.png" && grep -q "plasma-apply-wallpaperimage -- $MH/pic.png" "$LOG"'
check "media: wallpaper notes the still background" '[ -f "$MH/state/facet/wallpaper-still" ]'
check "media: wallpaper refuses a missing file" '! M wallpaper "$MH/none.png" 2>/dev/null'
check "media: unknown command exits 2" 'M rm -rf / 2>/dev/null; [ $? = 2 ]'
check "facet-open: photos and player targets" 'grep -q "exec facet-photos" "$SF/usr/bin/facet-open" && grep -q "exec facet-player" "$SF/usr/bin/facet-open"'

echo "control deck switches (2.0.0)"
D="$SF/usr/libexec/facet/deck"
# Nothing installed (no Bluetooth, no media player): harmless, nothing reported.
out="$($D status)"; rc=$?
check "status works without the tools" '[ $rc = 0 ] && echo "$out" | grep -qx "game=off" && echo "$out" | grep -q "^bright="'
check "nothing playing without playerctl" '[ -z "$(command -v playerctl)" ] && [ -z "$($D media)" ] || command -v playerctl >/dev/null'
mk bluetoothctl 'case "$1" in show) echo "Controller 00:11 (public)"; echo "	Powered: yes";; esac'
mk kreadconfig6 'echo true'
mk powerprofilesctl 'case "$1" in get) echo power-saver;; esac'
mk playerctl 'case "$1" in status) echo Playing;; metadata) printf "Midnight City\tM83\tchromium\n";; esac'
out="$($D status)"
check "status reads Bluetooth and night light" 'echo "$out" | grep -qx "bt=on" && echo "$out" | grep -qx "night=on"'
: > "$LOG"; $D game on
check "game mode on: performance + do not disturb, remembered" 'grep -q "powerprofilesctl set performance" "$LOG" && grep -q "plasmanotifyrc --group DoNotDisturb" "$LOG" && [ -f "$ST/game-mode" ] && $D status | grep -qx "game=on"'
: > "$LOG"; $D game off
check "game mode off: previous power profile back, do not disturb cleared" 'grep -q "powerprofilesctl set power-saver" "$LOG" && grep -q "DoNotDisturb --key Until --delete" "$LOG" && [ ! -f "$ST/game-mode" ]'
: > "$LOG"; $D night off
check "night light goes through KWin's settings" 'grep -q "kwriteconfig6 --notify --file kwinrc --group NightColor --key Active false" "$LOG"'
: > "$LOG"; $D bt off
check "Bluetooth switch" 'grep -q "bluetoothctl power off" "$LOG"'
check "what is playing" '[ "$($D media)" = "$(printf "Playing\tMidnight City\tM83\tchromium")" ]'
check "brightness refuses junk" '$D bright "1;rm" 2>/dev/null; [ $? = 2 ]'
check "unknown deck command exits 2" '$D bogus 2>/dev/null; [ $? = 2 ]'
rm -f "$FAKE/bluetoothctl" "$FAKE/kreadconfig6" "$FAKE/powerprofilesctl" "$FAKE/playerctl"
rm -f "$ST/game-mode" "$ST/game-mode-profile"

[ "${LINKED:-0}" = 1 ] && rm -f /usr/libexec/facet
rm -rf "$T"
echo "scripts: $pass passed, $fail failed"
[ $fail = 0 ]
