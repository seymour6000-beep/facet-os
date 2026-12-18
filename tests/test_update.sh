#!/usr/bin/env bash
# Tests for facet-update (Facet Updates app + "update ready" pop-up) and its root helpers.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SF="$ROOT/system_files"
T="$(mktemp -d)"; FAKE="$T/bin"; mkdir -p "$FAKE"
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "  ok   $1"; }
bad() { fail=$((fail+1)); echo "  FAIL $1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
FU="$SF/usr/bin/facet-update"
export FACET_ROOT="$T/root" XDG_STATE_HOME="$T/state" HOME="$T/home" PATH="$FAKE:$PATH"
mkdir -p "$FACET_ROOT/usr/share/facet" "$HOME"
echo "1.0.9" > "$FACET_ROOT/usr/share/facet/version"
printf '#!/bin/sh\nexit 1\n' > "$FAKE/pgrep"; chmod +x "$FAKE/pgrep"          # no game running
printf '#!/bin/sh\nexit 0\n' > "$FAKE/systemctl"; chmod +x "$FAKE/systemctl"  # uupd.timer enabled

echo "version order"
check "1.0.10 is newer than 1.0.9" '$FU newer 1.0.10 1.0.9'
check "1.1.0 is newer than 1.0.10" '$FU newer 1.1.0 1.0.10'
check "same version is not newer" '! $FU newer 1.1.0 1.1.0'
check "older is not newer" '! $FU newer 1.0.3 1.1.0'
check "empty is not newer" '! $FU newer "" 1.0.0'

echo "status"
dep() { # staged? version-label checksum
    printf '{"deployments":[{"staged":%s,"booted":false,"osname":"default","checksum":"%s","serial":0,"version":"%s"},{"staged":false,"booted":true,"osname":"default","checksum":"b00","serial":0,"version":"1.0.9"}]}\n' "$1" "$3" "$2" > "$T/rpmostree.json"
}
export FACET_FAKE_RPMOSTREE="$T/rpmostree.json"
dep false "" aaa
out="$($FU status)"
check "nothing downloaded: no pop-up" 'python3 -c "import json,sys; d=json.loads(sys.argv[1]); assert d[\"staged\"]==\"\" and d[\"popup\"] is False and d[\"booted\"]==\"1.0.9\" and d[\"auto\"] is True" "$out"'
dep true "1.0.10" aaa
out="$($FU status)"
check "1.0.10 downloaded: pop-up wanted" 'python3 -c "import json,sys; d=json.loads(sys.argv[1]); assert d[\"staged\"]==\"1.0.10\" and d[\"popup\"] is True" "$out"'
mkdir -p "$FACET_ROOT/sysroot/ostree/deploy/default/deploy/ccc.0/usr/share/facet"
echo "1.1.0" > "$FACET_ROOT/sysroot/ostree/deploy/default/deploy/ccc.0/usr/share/facet/version"
dep true "stable-45.20261214" ccc
out="$($FU status)"
check "version read from the staged system when the label is Bazzite's" 'python3 -c "import json,sys; d=json.loads(sys.argv[1]); assert d[\"staged\"]==\"1.1.0\"" "$out"'
dep true "1.0.9" ddd
out="$($FU status)"
check "same version staged (a re-download): no pop-up" 'python3 -c "import json,sys; d=json.loads(sys.argv[1]); assert d[\"staged\"]==\"\" and d[\"popup\"] is False" "$out"'

echo "pop-up timing"
dep true "1.1.0" ccc
export FACET_NOW=1000000
$FU later 1.1.0
check "Later: quiet for 4 hours" '$FU status | grep -q "\"popup\": false"'
FACET_NOW=$((1000000 + 4*3600 + 1)) ; export FACET_NOW
check "back after 4 hours" '$FU status | grep -q "\"popup\": true"'
$FU later 1.1.0
FACET_NOW=$((FACET_NOW + 5*3600)); export FACET_NOW
check "second Later: waits until the next day" '$FU status | grep -q "\"popup\": false"'
FACET_NOW=$((FACET_NOW + 20*3600)); export FACET_NOW
check "next day: shown again" '$FU status | grep -q "\"popup\": true"'
check "a newer version isn't snoozed by an old Later" 'dep true "1.1.1" eee; $FU status | grep -q "\"popup\": true"'
printf '#!/bin/sh\nexit 0\n' > "$FAKE/pgrep"
check "never while a game is running" '$FU status | grep -q "\"popup\": false"'
printf '#!/bin/sh\nexit 1\n' > "$FAKE/pgrep"

echo "release notes"
cat > "$FACET_ROOT/usr/share/facet/CHANGELOG.md" <<'MD'
# Changelog
## 1.1.0 — December 14, 2026
- Bottom taskbar
## 1.0.10 — December 14, 2026
- Small fix
MD
check "notes for one version only" '$FU notes 1.1.0 | grep -q "Bottom taskbar" && ! $FU notes 1.1.0 | grep -q "Small fix"'
check "1.0.1 does not match 1.0.10" '! $FU notes 1.0.1 | grep -q "Small fix"'

echo "restart when an update asks (1.7.1)"
echo 1.6.0 > "$FACET_ROOT/usr/share/facet/version"
SD="$FACET_ROOT/sysroot/ostree/deploy/default/deploy/rrr.0/usr/share/facet"; mkdir -p "$SD"
echo 1.7.1 > "$SD/version"; echo true > "$SD/restart-after"
dep true "1.7.1" rrr
rw() { $FU restart-wanted | python3 -c "import json,sys; d=json.load(sys.stdin); print(d['want'], d['stage'], d['version'], d['snoozed'])"; }
check "downloaded update that asks: restart wanted" '[ "$(rw)" = "True staged 1.7.1 False" ]'
$FU restart-later 1.7.1
check "Not now: quiet for an hour" '[ "$(rw)" = "True staged 1.7.1 True" ]'
rm -f "${XDG_STATE_HOME:-$HOME/.local/state}/facet/restart-snooze"
check "bad version for Not now refused" '! $FU restart-later "1.7.1; rm -rf /" 2>/dev/null'
echo false > "$SD/restart-after"
check "update that doesn't ask: no restart" '[ "$(rw | cut -d" " -f1)" = False ]'
echo "only text" > "$SD/restart-after"
check "anything but true means no" '[ "$(rw | cut -d" " -f1)" = False ]'
dep false "" aaa
echo "x.io/facet-os:stable" > "$FACET_ROOT/usr/share/facet/image-ref"
printf '#!/bin/sh\necho {\\"Labels\\":{\\"org.opencontainers.image.version\\":\\"1.7.1\\",\\"org.facet.restart-after\\":\\"true\\"}}\n' > "$FAKE/skopeo"; chmod +x "$FAKE/skopeo"
check "available update that asks: download it" '[ "$(rw | cut -d" " -f1-3)" = "True available 1.7.1" ]'
printf '#!/bin/sh\necho {\\"Labels\\":{\\"org.opencontainers.image.version\\":\\"1.7.1\\",\\"org.facet.restart-after\\":\\"false\\"}}\n' > "$FAKE/skopeo"
check "available update that doesn't ask: nothing" '[ "$(rw | cut -d" " -f1)" = False ]'

echo "what's in this update (1.7.0)"
cat > "$FACET_ROOT/usr/share/facet/CHANGELOG.md" <<'MD'
# Changelog
## 1.7.0 — December 15, 2026
- Rearrange pins
## 1.6.5 — December 15, 2026
- Crystal icons
## 1.6.0 — December 15, 2026
- Vertex rename
## 1.5.0 — December 15, 2026
- Mail
MD
echo 1.6.0 > "$FACET_ROOT/usr/share/facet/version"
printf '#!/bin/sh\nexit 7\n' > "$FAKE/curl"; chmod +x "$FAKE/curl"   # offline: use the CHANGELOG on the PC
wn="$(FACET_FAKE_RPMOSTREE=/dev/null $FU whatsnew 1.7.0 2>/dev/null)"
check "everything since your version, up to the new one" 'echo "$wn" | grep -q "Rearrange pins" && echo "$wn" | grep -q "Crystal icons" && ! echo "$wn" | grep -q "Vertex rename" && ! echo "$wn" | grep -q "Mail"'
wn="$(FACET_FAKE_RPMOSTREE=/dev/null $FU whatsnew 1.6.5 2>/dev/null)"
check "stops at the version asked for" 'echo "$wn" | grep -q "Crystal icons" && ! echo "$wn" | grep -q "Rearrange pins"'

echo "root helpers accept only fixed actions"
for h in update update-admin; do
    H="$SF/usr/libexec/facet/$h"
    check "$h: unknown action refused" '! $H "rm -rf /" >/dev/null 2>&1'
    check "$h: extra arguments refused" '! $H check --apply >/dev/null 2>&1 && ! $H rollback now >/dev/null 2>&1'
    check "$h: no arguments refused" '! $H >/dev/null 2>&1'
done
check "facet-update passes only allow-listed actions to pkexec" '! grep -nE "pkexec [^\"]*\\\$[@*]" "$FU"'
printf '#!/bin/sh\necho "pkexec $*" > %s/pk\n' "$T" > "$FAKE/pkexec"; chmod +x "$FAKE/pkexec"
$FU download; check "download goes through the no-password helper" 'grep -qx "pkexec /usr/libexec/facet/update download" "$T/pk"'
$FU rollback; check "rollback goes through the password helper" 'grep -qx "pkexec /usr/libexec/facet/update-admin rollback" "$T/pk"'
check "unknown facet-update action refused" '! $FU frobnicate >/dev/null 2>&1'

echo "download progress (1.3.3)"
printf '#!/bin/sh\ncase "$1" in is-active) exit 3;; *) exit 0;; esac\n' > "$FAKE/systemctl"; chmod +x "$FAKE/systemctl"
cat > "$FAKE/bootc" <<'BOOTC'
#!/bin/sh
case "$*" in
  "upgrade --help") echo "  --progress-fd <FD>  Write progress" ;;
  "upgrade --progress-fd 3") echo '{"type":"ProgressBytes","bytes":50,"bytesTotal":100}' >&3; echo "Queued for next boot" ;;
  *) echo "unexpected: $*" >&2; exit 9 ;;
esac
BOOTC
chmod +x "$FAKE/bootc"
out="$(FACET_PROGRESS_DIR="$T/run" bash "$SF/usr/libexec/facet/update" download 2>&1)"
check "download reports progress to a file you can read" 'grep -q "\"bytesTotal\":100" "$T/run/update-progress.jsonl" && [ "$(stat -c %a "$T/run/update-progress.jsonl")" = 644 ] && echo "$out" | grep -q "\"ok\": true"'
printf '#!/bin/sh\ncase "$*" in "upgrade --help") echo plain;; upgrade) echo "Queued";; *) exit 9;; esac\n' > "$FAKE/bootc"
out="$(FACET_PROGRESS_DIR="$T/run2" bash "$SF/usr/libexec/facet/update" download 2>&1)"
check "older bootc without progress still downloads" 'echo "$out" | grep -q "\"ok\": true" && [ -f "$T/run2/update-progress.jsonl" ]'

echo "update watch every 5 minutes (1.6.5)"
UW="$SF/usr/libexec/facet/update-watch"
printf '#!/bin/sh\nif [ "$1" = live ]; then echo live >> "%s/uw-live.log"; else echo "download $*" >> "%s/uw.log"; fi\n' "$T" "$T" > "$T/helper"; chmod +x "$T/helper"
export FACET_UPDATE_HELPER="$T/helper"
uw_sys() { printf '#!/bin/sh\ncase "$*" in *"is-enabled"*) exit %s;; *"is-active"*) exit %s;; esac\n' "$1" "$2" > "$FAKE/systemctl"; chmod +x "$FAKE/systemctl"; }
uw_bootc() { printf '#!/bin/sh\n[ "$*" = "upgrade --check" ] || exit 9\necho "%s"; exit %s\n' "$1" "${2:-0}" > "$FAKE/bootc"; chmod +x "$FAKE/bootc"; }
uw_sys 0 1; uw_bootc "Update available for: docker://ghcr.io/x  Version: 1.6.5"; rm -f "$T/uw.log"; bash "$UW" >/dev/null
check "new update found: downloaded right away" 'grep -q "^download" "$T/uw.log"'
uw_bootc "No changes in: docker://ghcr.io/x"; rm -f "$T/uw.log"; bash "$UW" >/dev/null
check "up to date: nothing downloaded" '[ ! -f "$T/uw.log" ]'
uw_bootc "error: connect: network unreachable" 1; rm -f "$T/uw.log"; bash "$UW" >/dev/null; rc=$?
check "offline: quiet, tries again later" '[ ! -f "$T/uw.log" ] && [ $rc = 0 ]'
uw_sys 1 1; uw_bootc "Update available"; rm -f "$T/uw.log"; bash "$UW" >/dev/null
check "automatic updates off: does nothing" '[ ! -f "$T/uw.log" ]'
uw_sys 0 0; rm -f "$T/uw.log"; bash "$UW" >/dev/null
check "full update already running: waits" '[ ! -f "$T/uw.log" ]'
check "1.8.0: every run first puts a downloaded update in place (even with automatic updates off)" '[ "$(grep -c "^live" "$T/uw-live.log")" -ge 5 ]'
TM="$SF/usr/lib/systemd/system/facet-update-watch.timer"; SV="$SF/usr/lib/systemd/system/facet-update-watch.service"
check "timer every 5 minutes" 'grep -qx "OnUnitActiveSec=5min" "$TM" && grep -q "^WantedBy=timers.target" "$TM"'
check "runs at low priority, not on the live USB" 'grep -qx "Nice=19" "$SV" && grep -qx "IOSchedulingClass=idle" "$SV" && grep -q "facet-live" "$SV"'
check "timer switched on in the image" 'grep -q "systemctl enable facet-update-watch.timer" "$ROOT/build_files/build.sh"'
check "Updates asks the server every 5 minutes when automatic updates are off" 'grep -q "interval: 5 \* 60 \* 1000" "$SF/usr/share/vertex/quickshell/facet/Updates.qml" && ! grep -q "interval: 60 \* 60 \* 1000" "$SF/usr/share/vertex/quickshell/facet/Updates.qml"'

rm -rf "$T"
echo "update: $pass passed, $fail failed"
[ $fail = 0 ]
