#!/usr/bin/env bash
# Tests for facet-scan and facet-security with fake system tools.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; SF="$ROOT/system_files"
T="$(mktemp -d)"; FAKE="$T/bin"; mkdir -p "$FAKE"; LOG="$T/log"; : > "$LOG"
pass=0; fail=0
check() { if eval "$2"; then pass=$((pass+1)); echo "  ok   $1"; else fail=$((fail+1)); echo "  FAIL $1"; fi; }
mk() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$FAKE/$1"; chmod +x "$FAKE/$1"; }
export PATH="$FAKE:$SF/usr/bin:$PATH" HOME="$T/home" XDG_STATE_HOME="$T/home/.local/state" XDG_DATA_HOME="$T/home/.local/share" PYTHONDONTWRITEBYTECODE=1
mkdir -p "$HOME/Downloads"; echo hi > "$HOME/Downloads/a.txt"; echo bad > "$HOME/Downloads/evil.exe"
mk notify-send "echo \"notify \$*\" >> $LOG"
mk xdg-user-dir "echo $HOME/Downloads"

echo "facet-scan"
# fake clamscan: reports evil.exe, moves it to the --move dir, exit 1 like ClamAV
mk clamscan 'echo "clamscan $*" >> '"$LOG"'
[ -n "${CLAM_ERR:-}" ] && { echo "LibClamAV Error: cli_loaddbdir(): No supported database files found"; exit 2; }
for a in "$@"; do case "$a" in --move=*) q="${a#--move=}";; esac; done
f=$(find "${@: -1}" -name "evil.exe" 2>/dev/null | head -1)
if [ -n "$f" ]; then echo "$f: Win.Test.EICAR_HDB-1 FOUND"; mv "$f" "$q/"; echo "Scanned files: 2"; exit 1; fi
echo "Scanned files: 1"; exit 0'
out=$(facet-scan --json)
check "finds and reports the threat" 'echo "$out" | jq -e ".ok and .found == 1 and .scanned == 2" >/dev/null'
check "names the threat in plain words" 'echo "$out" | jq -r .message | grep -q "evil.exe (Win.Test.EICAR_HDB-1)"'
check "quarantines instead of deleting" '[ -f "$HOME/.local/share/facet/quarantine/evil.exe" ] && [ ! -f "$HOME/Downloads/evil.exe" ]'
check "quarantine is private (700)" '[ "$(stat -c %a "$HOME/.local/share/facet/quarantine")" = 700 ]'
check "warns with a notification" 'grep -q "notify.*Threat found" "$LOG"'
check "skips Steam games and the quarantine itself" 'grep -q "exclude-dir=/\\\\.local/share/Steam/" "$LOG" && grep -q "exclude-dir=^$HOME/.local/share/facet/quarantine" "$LOG"'
: > "$LOG"; out=$(facet-scan --json --quiet)
check "clean scan, quiet mode: no notification" 'echo "$out" | jq -e ".found == 0" >/dev/null && ! grep -q notify "$LOG"'
out=$(CLAM_ERR=1 facet-scan --json)
check "missing definitions: explains in plain words" 'echo "$out" | jq -r .message | grep -q "definitions"'
out=$(facet-scan --json "$T/does-not-exist")
check "missing path: nothing to scan" 'echo "$out" | jq -e ".message == \"Nothing to scan.\"" >/dev/null'
: > "$LOG"; facet-scan "$HOME/Downloads/a.txt" "My File.txt" >/dev/null
check "right-click scan passes the chosen file" 'grep -q "Downloads/a.txt" "$LOG"'
rm "$FAKE/clamscan"
out=$(facet-scan --json); check "no ClamAV: says so" 'echo "$out" | jq -r .message | grep -q "isn.t installed"'

echo "facet-security"
mk firewall-cmd 'case "$*" in "--state") [ -n "${FW_OFF:-}" ] && { echo "not running"; exit 252; }; echo running;; "--get-default-zone") echo "${ZONE:-facet}";; esac'
mk clamscan 'echo "ClamAV 1.4.1/27481/$(LC_ALL=C date -d "-${AGE:-0} days" "+%a %b %e %H:%M:%S %Y")"'
mk mokutil 'echo "SecureBoot ${SB:-enabled}"'
mk lsblk 'printf "disk \npart /boot\n${CRYPT:-part} /\n"'
mk getenforce 'echo ${SEL:-Enforcing}'
mk pkexec '[ -n "${DENY:-}" ] && exit 126; echo "pkexec $*" >> '"$LOG"
s=$(facet-security status)
check "all good: Protected" 'echo "$s" | jq -e ".summary == \"Protected\" and .firewall.on and .antivirus.ageDays == 0 and .secureBoot == \"on\" and .selinux == \"enforcing\"" >/dev/null'
check "remembers the last scan" 'echo "$s" | jq -e ".lastScan.message | test(\"install\")" >/dev/null'
s=$(FW_OFF=1 AGE=12 SB=disabled SEL=Permissive facet-security status)
check "spots firewall off, old definitions, SELinux off" 'echo "$s" | jq -e "(.issues | length) == 3 and .summary == \"Firewall is off\" and .secureBoot == \"off\"" >/dev/null'
s=$(CRYPT=crypt facet-security status); check "detects disk encryption" 'echo "$s" | jq -e .encrypted >/dev/null'
s=$(ZONE=facet-hosting facet-security status); check "hosting mode flagged" 'echo "$s" | jq -e ".firewall.hosting and .summary == \"Game hosting is open\"" >/dev/null'
: > "$LOG"; facet-security hosting on >/dev/null
check "hosting on asks for password and switches zone" 'grep -q "pkexec firewall-cmd --set-default-zone=facet-hosting" "$LOG"'
facet-security hosting off >/dev/null; check "hosting off restores Facet zone" 'grep -q "set-default-zone=facet$" "$LOG"'
DENY=1 facet-security hosting on >/dev/null; check "cancelled password: not changed" '[ $? = 1 ]'

rm -rf "$T"
echo "security: $pass passed, $fail failed"; [ $fail = 0 ]
