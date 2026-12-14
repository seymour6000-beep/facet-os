#!/usr/bin/env bash
# Tests for the name + 4-digit PIN setup, auto sign-in and the lock-screen patch.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; SF="$ROOT/system_files"
T="$(mktemp -d)"; FAKE="$T/bin"; mkdir -p "$FAKE"; LOG="$T/log"; : > "$LOG"
pass=0; fail=0
check() { if eval "$2"; then pass=$((pass+1)); echo "  ok   $1"; else fail=$((fail+1)); echo "  FAIL $1"; fi; }
mk() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$FAKE/$1"; chmod +x "$FAKE/$1"; }
[ -e /usr/libexec/facet ] || { ln -s "$SF/usr/libexec/facet" /usr/libexec/facet; LINKED=1; }
mk getent 'echo "sam:x:1000:1000::/home/sam:/bin/bash"'
mk usermod "echo \"usermod \$*\" >> $LOG"
mk chpasswd "echo \"chpasswd \$(cat)\" >> $LOG"
mk loginctl "echo \"loginctl \$*\" >> $LOG"
mk notify-send "true"
mk runuser 'shift 3; exec "$@"'
mk kwriteconfig6 "echo \"kwriteconfig6 \$*\" >> $LOG"
export PATH="$FAKE:$SF/usr/bin:$PATH" FACET_ROOT="$T/root" HOME="$T/home" XDG_STATE_HOME="$T/home/.local/state"
mkdir -p "$HOME"
AS=/usr/libexec/facet/account-setup
CONF="$T/root/etc/plasmalogin.conf.d/zz-facet-autologin.conf"

echo "account setup"
out=$(echo 4821 | PKEXEC_UID=1000 $AS "Sam Smith" on)
check "saves name and PIN" 'echo "$out" | grep -q "\"ok\": true" && grep -q "usermod -c Sam Smith sam" "$LOG" && grep -q "chpasswd sam:4821" "$LOG"'
check "turns on automatic sign-in" 'grep -qx "User=sam" "$CONF" && grep -qx "Session=plasma" "$CONF" && grep -qx "\[Autologin\]" "$CONF"'
echo 4821 | PKEXEC_UID=1000 $AS "Sam" off >/dev/null
check "turns it off again" '[ ! -f "$CONF" ]'
check "1.2.2: lock at start follows auto sign-in" 'grep -q "kwriteconfig6 --file kscreenlockerrc --group Daemon --key LockOnStart true" "$LOG" && grep -q "LockOnStart false" "$LOG"'
check "1.2.2: turning it off is remembered" '[ -f "$T/root/var/lib/facet/autologin-off" ]'
for bad in 123 12345 12a4 "" "1 34"; do
    : > "$LOG"; out=$(printf '%s\n' "$bad" | PKEXEC_UID=1000 $AS "Sam" on)
    check "rejects PIN '$bad'" 'echo "$out" | grep -q "exactly 4 digits" && ! grep -q chpasswd "$LOG"'
done
: > "$LOG"; out=$(echo 1234 | PKEXEC_UID=1000 $AS "   " on); check "rejects empty name" 'echo "$out" | grep -q "enter a name" && ! grep -q chpasswd "$LOG"'
: > "$LOG"; out=$(echo 1234 | PKEXEC_UID=1000 $AS "Evil:Name,x" on); check "strips passwd field separators from name" 'grep -q "usermod -c EvilNamex sam" "$LOG"'
out=$(echo 1234 | $AS "Sam" on); check "refuses to run outside pkexec" 'echo "$out" | grep -q "\"ok\": false"'
mk getent 'echo "root:x:0:0::/root:/bin/bash"'
out=$(echo 1234 | PKEXEC_UID=0 $AS "Sam" on); check "never changes root" 'echo "$out" | grep -q "Unknown account"'
mk getent 'echo "sam:x:1000:1000::/home/sam:/bin/bash"'

echo "boot setup (1.2.2)"
BS=/usr/libexec/facet/boot-setup
B="$T/boot"; mkdir -p "$B/root/boot/grub2" "$B/root/home/sam"
bs() { FACET_ROOT="$B/root" FACET_GRUBDIR="$B/root/boot/grub2" $BS >> "$T/bs.log" 2>&1; }
mk getent 'case "$1" in group) echo "wheel:x:10:sam";; passwd) echo "sam:x:1000:1000::/home/sam:/bin/bash";; esac'
: > "$LOG"; bs
check "boot menu hidden" 'grep -q "timeout_style=hidden" "$B/root/boot/grub2/custom.cfg"'
check "menu still shows once when asked (recovery)" 'grep -q "menu_show_once_timeout" "$B/root/boot/grub2/custom.cfg"'
check "one admin: lock at start first, then auto sign-in" 'grep -q "LockOnStart true" "$LOG" && grep -qx "User=sam" "$B/root/etc/plasmalogin.conf.d/zz-facet-autologin.conf"'
rm -f "$B/root/etc/plasmalogin.conf.d/zz-facet-autologin.conf"; bs
check "runs once" '[ ! -f "$B/root/etc/plasmalogin.conf.d/zz-facet-autologin.conf" ]'
rm -rf "$B/root/var" "$B/root/etc"; echo "my menu" > "$B/root/boot/grub2/custom.cfg"; bs
check "your own custom.cfg is kept" '[ "$(cat "$B/root/boot/grub2/custom.cfg")" = "my menu" ]'
rm -rf "$B/root/var" "$B/root/etc"
mk getent 'case "$1" in group) echo "wheel:x:10:sam,ann";; passwd) case "$2" in sam) echo "sam:x:1000:1000::/home/sam:/bin/bash";; ann) echo "ann:x:1001:1001::/home/ann:/bin/bash";; esac;; esac'
bs; check "two admins: no auto sign-in" '[ ! -f "$B/root/etc/plasmalogin.conf.d/zz-facet-autologin.conf" ]'
rm -rf "$B/root/var" "$B/root/etc"; mkdir -p "$B/root/var/lib/facet"; touch "$B/root/var/lib/facet/autologin-off"
mk getent 'case "$1" in group) echo "wheel:x:10:sam";; passwd) echo "sam:x:1000:1000::/home/sam:/bin/bash";; esac'
bs; check "turned off by you: stays off" '[ ! -f "$B/root/etc/plasmalogin.conf.d/zz-facet-autologin.conf" ]'
rm -rf "$B/root/var" "$B/root/etc"; mk kwriteconfig6 'exit 1'
bs; check "lock can't be set: no auto sign-in (never unlocked)" '[ ! -f "$B/root/etc/plasmalogin.conf.d/zz-facet-autologin.conf" ]'
mk kwriteconfig6 "echo \"kwriteconfig6 \$*\" >> $LOG"
mk getent 'echo "sam:x:1000:1000::/home/sam:/bin/bash"'

echo "lock at sign-in"
mk id 'case "$1" in -un) echo sam;; *) /usr/bin/id "$@";; esac'
echo 1234 | PKEXEC_UID=1000 $AS "Sam" on >/dev/null
: > "$LOG"; facet-lock-at-login; check "auto sign-in: locks straight away" 'grep -q "loginctl lock-session" "$LOG"'
mk id 'case "$1" in -un) echo guest;; *) /usr/bin/id "$@";; esac'
: > "$LOG"; facet-lock-at-login; check "other accounts are not affected" '! grep -q loginctl "$LOG"'
rm -f "$CONF"; mk id 'case "$1" in -un) echo sam;; *) /usr/bin/id "$@";; esac'
: > "$LOG"; facet-lock-at-login; check "auto sign-in off: no extra lock" '! grep -q loginctl "$LOG"'

echo "after setup"
mkdir -p "$HOME/.local/share/kwalletd"; echo old > "$HOME/.local/share/kwalletd/kdewallet.kwl"
echo 1234 | PKEXEC_UID=1000 $AS "Sam" on >/dev/null; facet-setup-done
check "setup remembered (not asked again)" '[ -f "$XDG_STATE_HOME/facet/setup-v1" ]'
check "old wallet kept as a backup" '[ -f "$HOME/.local/share/kwalletd/kdewallet.kwl.before-pin" ] && [ ! -f "$HOME/.local/share/kwalletd/kdewallet.kwl" ]'
check "Chrome keeps its own passwords with auto sign-in" 'grep -qx -- "--password-store=basic" "$HOME/.var/app/com.google.Chrome/config/chrome-flags.conf"'
facet-setup-done; check "running twice adds nothing twice" '[ "$(grep -c password-store "$HOME/.var/app/com.google.Chrome/config/chrome-flags.conf")" = 1 ]'

echo "lock screen patch (real KDE 6.8 file)"
cp "$ROOT/tests/fixtures/MainBlock.qml" "$T/mb.qml"
python3 "$ROOT/build_files/patch-lockscreen.py" "$T/mb.qml" >/dev/null
check "unlocks on the 4th digit, only from the focused box" 'grep -q "if (activeFocus && sessionManager.lockScreenUiVisible && /^\[0-9\]{4}\$/.test(text))" "$T/mb.qml" && grep -q "Qt.callLater(sessionManager.startLogin)" "$T/mb.qml"'
check "field says PIN with a number keypad" 'grep -q "placeholderText: \"PIN\"" "$T/mb.qml" && grep -q "inputMethodHints: Qt.ImhDigitsOnly" "$T/mb.qml"'
cp "$T/mb.qml" "$T/mb2.qml"; python3 "$ROOT/build_files/patch-lockscreen.py" "$T/mb2.qml" >/dev/null
check "safe to apply twice" 'cmp -s "$T/mb.qml" "$T/mb2.qml"'
echo "Item {}" > "$T/other.qml"; python3 "$ROOT/build_files/patch-lockscreen.py" "$T/other.qml" 2>/dev/null; rc=$?
check "changed upstream file: skipped, not broken" '[ $rc = 3 ] && [ "$(cat $T/other.qml)" = "Item {}" ]'
# The patched file must still be balanced QML.
check "patched file stays balanced" 'python3 -c "import sys;s=open(sys.argv[1]).read();print(s.count(\"{\")-s.count(\"}\"), s.count(\"(\")-s.count(\")\"))" "$T/mb.qml" | grep -qx "0 0"'

[ "${LINKED:-0}" = 1 ] && rm -f /usr/libexec/facet
rm -rf "$T"
echo "pin: $pass passed, $fail failed"; [ $fail = 0 ]
