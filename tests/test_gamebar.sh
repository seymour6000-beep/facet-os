#!/usr/bin/env bash
# Game mode bar (2.0.0): facet-dnd with a fake kwriteconfig6, and the bar's wiring.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SF="$ROOT/system_files"
QS="$SF/usr/share/vertex/quickshell/facet"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/cfg"
LOG="$T/log"
pass=0; fail=0
check() { if eval "$2"; then pass=$((pass+1)); echo "  ok   $1"; else fail=$((fail+1)); echo "  FAIL $1"; fi; }
printf '#!/usr/bin/env bash\necho "kwriteconfig6 $*" >> "%s"\n' "$LOG" > "$T/bin/kwriteconfig6"; chmod +x "$T/bin/kwriteconfig6"
export PATH="$T/bin:$PATH" XDG_CONFIG_HOME="$T/cfg"
DND="$SF/usr/bin/facet-dnd"
RC="$T/cfg/plasmanotifyrc"

echo "facet-dnd"
check "off with no settings file" '[ "$("$DND" status)" = off ]'
"$DND" on
check "on: KDE's Do not disturb until switched off (with change notice)" 'grep -q "kwriteconfig6 --notify --file plasmanotifyrc --group DoNotDisturb --key Until 2099,12,31,23,59,59" "$LOG"'
"$DND" off
check "off: removes the setting" 'grep -q "kwriteconfig6 --notify --file plasmanotifyrc --group DoNotDisturb --key Until --delete" "$LOG"'
printf '[Notifications]\nPopupPosition=TopRight\n\n[DoNotDisturb]\nUntil=2099,12,31,23,59,59\n' > "$RC"
check "status on while in the future" '[ "$("$DND" status)" = on ]'
printf '[DoNotDisturb]\nUntil=2001,1,2,3,4,5.5\n' > "$RC"
check "status off once it has passed" '[ "$("$DND" status)" = off ]'
printf '[Other]\nUntil=2099,1,1,0,0,0\n[DoNotDisturb]\nUntil=garbage;rm -rf /\n' > "$RC"
check "status off for other groups or junk" '[ "$("$DND" status)" = off ]'
"$DND" bogus 2>/dev/null; rc=$?
check "unknown command is refused" '[ $rc = 2 ]'

echo "game mode bar wiring"
check "IPC target gamebar with open/close/toggle" 'grep -A4 "target: \"gamebar\"" "$QS/Ui.qml" | grep -q "function open()" && grep -A4 "target: \"gamebar\"" "$QS/Ui.qml" | grep -q "function close()" && grep -A4 "target: \"gamebar\"" "$QS/Ui.qml" | grep -q "function toggle()"'
check "bar created in shell.qml" 'grep -qE "^\s+GameBar \{\}" "$QS/shell.qml"'
check "bar is on the overlay layer (over fullscreen games)" 'grep -q "WlrLayer.Overlay" "$QS/GameBar.qml"'
check "Esc closes the bar" 'grep -q "Qt.Key_Escape" "$QS/GameBar.qml"'
check "reuses clips, overlay and window close" 'grep -q "\"facet-clips\", \"save\"" "$QS/GameBar.qml" && grep -q "\"facet-overlay\"" "$QS/GameBar.qml" && grep -q "Windows.run(\"close\"" "$QS/GameBar.qml"'
check "quit asks first" 'grep -q "confirmQuit = true" "$QS/GameBar.qml"'
D="$SF/usr/share/applications/facet-gamebar.desktop"
check "Super+G shortcut file opens the bar" 'grep -q "^X-KDE-Shortcuts=Meta+G$" "$D" && grep -q "ipc call gamebar toggle" "$D" && grep -q "^NoDisplay=true" "$D"'
others="$(grep -rlE "Meta\+G([^a-zA-Z0-9]|$)" "$SF" | grep -vE "facet-gamebar.desktop|/firstlogin$" || true)"
check "nothing else in Vertex uses Super+G" '[ -z "$others" ]'

echo "gamebar: $pass passed, $fail failed"
[ $fail = 0 ]
