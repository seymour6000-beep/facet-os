#!/usr/bin/env bash
# Tests for sign-in: boot setup (no automatic sign-in by itself) and the lock after
# automatic sign-in. 1.3.2: the 4-digit PIN setup and lock-screen patch are gone.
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
CONF="$T/root/etc/plasmalogin.conf.d/zz-facet-autologin.conf"

echo "boot setup (1.3.2)"
BS=/usr/libexec/facet/boot-setup
B="$T/boot"; mkdir -p "$B/root/boot/grub2" "$B/root/home/sam"
bs() { FACET_ROOT="$B/root" FACET_GRUBDIR="$B/root/boot/grub2" $BS >> "$T/bs.log" 2>&1; }
AC="$B/root/etc/plasmalogin.conf.d/zz-facet-autologin.conf"
mk getent 'case "$1" in group) echo "wheel:x:10:sam";; passwd) echo "sam:x:1000:1000::/home/sam:/bin/bash";; esac'
: > "$LOG"; bs
check "boot menu hidden" 'grep -q "timeout_style=hidden" "$B/root/boot/grub2/custom.cfg"'
check "menu still shows once when asked (recovery)" 'grep -q "menu_show_once_timeout" "$B/root/boot/grub2/custom.cfg"'
check "never turns on automatic sign-in by itself" '[ ! -f "$AC" ] && ! grep -q "LockOnStart true" "$LOG"'
rm -rf "$B/root/var"; mkdir -p "$(dirname "$AC")"; printf "[Autologin]\nUser=sam\nSession=plasma\n" > "$AC"; : > "$LOG"; bs
check "1.2.2's automatic sign-in is switched off (freeze fix)" '[ ! -f "$AC" ] && [ -f "$B/root/var/lib/facet/autologin-off" ] && grep -q "LockOnStart false" "$LOG"'
printf "[Autologin]\nUser=sam\n" > "$AC"; bs
check "runs once" '[ -f "$AC" ]'
rm -rf "$B/root/var" "$B/root/etc"; mkdir -p "$B/root/var/lib/facet" "$(dirname "$AC")"; touch "$B/root/var/lib/facet/autologin-chosen"
printf "[Autologin]\nUser=sam\n" > "$AC"; bs
check "turned on by you afterwards: kept" '[ -f "$AC" ]'
rm -rf "$B/root/var" "$B/root/etc"; echo "my menu" > "$B/root/boot/grub2/custom.cfg"; bs
check "your own custom.cfg is kept" '[ "$(cat "$B/root/boot/grub2/custom.cfg")" = "my menu" ]'
rm -rf "$B/root/var" "$B/root/etc"
mk getent 'echo "sam:x:1000:1000::/home/sam:/bin/bash"'

echo "lock at sign-in"
mkdir -p "$(dirname "$CONF")"; printf '[Autologin]\nUser=sam\nSession=plasma\n' > "$CONF"
mk id 'case "$1" in -un) echo sam;; *) /usr/bin/id "$@";; esac'
: > "$LOG"; facet-lock-at-login; check "auto sign-in (set by hand): locks straight away" 'grep -q "loginctl lock-session" "$LOG"'
mk id 'case "$1" in -un) echo guest;; *) /usr/bin/id "$@";; esac'
: > "$LOG"; facet-lock-at-login; check "other accounts are not affected" '! grep -q loginctl "$LOG"'
rm -f "$CONF"; mk id 'case "$1" in -un) echo sam;; *) /usr/bin/id "$@";; esac'
: > "$LOG"; facet-lock-at-login; check "auto sign-in off: no extra lock" '! grep -q loginctl "$LOG"'

echo "PIN removed (1.3.2)"
check "no PIN setup screen or lock-screen patch left" '[ ! -e "$SF/usr/share/vertex/quickshell/facet/Setup.qml" ] && [ ! -e "$SF/usr/libexec/facet/account-setup" ] && [ ! -e "$ROOT/build_files/patch-lockscreen.py" ] && ! grep -q patch-lockscreen "$ROOT/build_files/build.sh"'
check "Settings changes the password on its own page (4.5)" 'grep -q "AccountSection {" "$SF/usr/share/vertex/quickshell/facet/SettingsWindow.qml" && grep -q "/usr/libexec/facet/account.py" "$SF/usr/share/vertex/quickshell/facet/AccountSection.qml"'

[ "${LINKED:-0}" = 1 ] && rm -f /usr/libexec/facet
rm -rf "$T"
echo "sign-in: $pass passed, $fail failed"; [ $fail = 0 ]
