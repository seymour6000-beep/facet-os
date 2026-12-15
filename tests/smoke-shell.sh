#!/usr/bin/env bash
# Real smoke test of the Facet shell, run INSIDE the built image by CI:
# starts KWin on a virtual 3440x1440 screen, runs the Facet shell, opens every
# panel through IPC and fails if Quickshell reports any QML error from Facet's files.
# Usage (CI): podman run --rm -v ./tests:/t:ro IMAGE bash /t/smoke-shell.sh
set -u
export XDG_RUNTIME_DIR=/tmp/xdg; mkdir -p -m 700 "$XDG_RUNTIME_DIR"
export QT_QPA_PLATFORM=wayland LIBGL_ALWAYS_SOFTWARE=1 KWIN_COMPOSE=Q QT_QUICK_BACKEND=software
export FACET_SPLASH=0 FACET_WELCOME=0 FACET_SETUP=0 FACET_LIVE=0 USER=greg HOME=/tmp/home
mkdir -p "$HOME"
# 1.6.0: weather from a fake Open-Meteo (the saved Amherst sample), never the real one.
python3 -m http.server 8765 --bind 127.0.0.1 --directory /t/fixtures > /tmp/fakeweather.log 2>&1 &
export FACET_WEATHER_URL=http://127.0.0.1:8765/open-meteo-amherst.json
export FACET_GEO_URL=http://127.0.0.1:8765/open-meteo-geocode-amherst.json
# 1.6.0: the shell draws its own preview pictures here (printed into the log at the end).
export FACET_SHOTS=/tmp/fshots; mkdir -p "$FACET_SHOTS"
LOG=/tmp/qs.log

cat > /tmp/session.sh <<'EOF'
#!/usr/bin/env bash
qs -c facet > /tmp/qs.log 2>&1 &
pid=$!
sleep 12
for t in $(grep -rhoE 'target: "[a-z]+"' /etc/xdg/quickshell/facet | cut -d\" -f2 | sort -u); do
    echo "== open $t" >> /tmp/ipc.log
    qs -c facet ipc call "$t" open >> /tmp/ipc.log 2>&1
    sleep 3
    qs -c facet ipc call "$t" close >> /tmp/ipc.log 2>&1
    sleep 1
done
# Calls with arguments, and the update pop-up's restart path.
echo "== report review" >> /tmp/ipc.log
qs -c facet ipc call report review /usr/share/facet/CHANGELOG.md >> /tmp/ipc.log 2>&1; sleep 2
qs -c facet ipc call report close >> /tmp/ipc.log 2>&1
qs -c facet ipc call report ask /usr/share/facet/CHANGELOG.md "Smoke test problem" >> /tmp/ipc.log 2>&1; sleep 2
qs -c facet ipc call report close >> /tmp/ipc.log 2>&1
# Every Settings page, checked for a squeezed/blank page (1.2.1).
echo "== settings pages" >> /tmp/ipc.log
for pg in display sound internet appearance weather gaming files security account updates about; do
    qs -c facet ipc call settings page "$pg" >> /tmp/ipc.log 2>&1; sleep 2
done
qs -c facet ipc call settings close >> /tmp/ipc.log 2>&1; sleep 1
# Every taskbar right-click menu (1.4.0).
echo "== taskbar menus" >> /tmp/ipc.log
for k in bar facet status clock weather power pin-browser pin-files pin-steam pin-terminal pin-store pin-settings; do
    qs -c facet ipc call taskbarmenu kind "$k" >> /tmp/ipc.log 2>&1; sleep 1
done
qs -c facet ipc call taskbarmenu close >> /tmp/ipc.log 2>&1; sleep 1
echo "== taskbar autohide" >> /tmp/ipc.log
qs -c facet ipc call taskbar autohide on >> /tmp/ipc.log 2>&1; sleep 2
qs -c facet ipc call launcher open >> /tmp/ipc.log 2>&1; sleep 1
qs -c facet ipc call launcher close >> /tmp/ipc.log 2>&1; sleep 1
qs -c facet ipc call taskbar autohide off >> /tmp/ipc.log 2>&1; sleep 1
qs -c facet ipc call deck open >> /tmp/ipc.log 2>&1; sleep 1
qs -c facet ipc call power toggle >> /tmp/ipc.log 2>&1; sleep 2
qs -c facet ipc call power close >> /tmp/ipc.log 2>&1
sleep 2
kill -0 $pid 2>/dev/null && echo ALIVE > /tmp/alive

# 1.6.0: taskbar weather got its reading (from the fake server) and the flyouts open.
qs -c facet ipc call weather refresh >> /tmp/ipc.log 2>&1; sleep 3
facet-weather now > /tmp/weather.json 2>&1
qs -c facet ipc call weather open >> /tmp/ipc.log 2>&1; sleep 2
qs -c facet ipc call weather close >> /tmp/ipc.log 2>&1
qs -c facet ipc call calendar open >> /tmp/ipc.log 2>&1; sleep 2
qs -c facet ipc call calendar close >> /tmp/ipc.log 2>&1

# Vertex Write (1.6.0): opens a Word file with formatting.
mkdir -p "$HOME/Documents"
printf '<p align="center"><span style="font-size:20pt;font-weight:700">Vertex Write smoke test</span></p><p>Plain and <span style="font-weight:700">bold</span> and <span style="color:#d93025">red</span>.</p><ul><li>Milk</li><li>Eggs</li></ul>' \
    | /usr/libexec/facet/write.py save - "$HOME/Documents/Smoke test.docx" > /tmp/write.log 2>&1
FACET_WRITE_TEST=1 facet-write "$HOME/Documents/Smoke test.docx" >> /tmp/write.log 2>&1 &
wp=$!
sleep 9
kill -0 $wp 2>/dev/null && echo WRITE-ALIVE >> /tmp/write.log

# Facet Mail (1.5.0): opens to the add-account screen with no account.
facet-mail > /tmp/mail.log 2>&1 &
mlp=$!
sleep 6
kill -0 $mlp 2>/dev/null && echo MAIL-ALIVE >> /tmp/mail.log
kill $mlp 2>/dev/null

# Facet Photos and Facet Player (1.3.0) on real files.
mkdir -p "$HOME/Pictures" "$HOME/Videos"
for f in $(ls /usr/share/wallpapers/FacetAurora/contents/images/*.png | head -3); do cp "$f" "$HOME/Pictures/"; done
first="$(ls "$HOME"/Pictures/*.png | head -1)"
ffmpeg -loglevel error -f lavfi -i testsrc=duration=6:size=640x360:rate=30 -f lavfi -i sine=duration=6 \
    -c:v mpeg4 -q:v 5 -c:a aac -shortest "$HOME/Videos/smoke test #1.mp4" > /tmp/ffmpeg.log 2>&1
FACET_MEDIA_TEST=1 facet-photos "$first" > /tmp/photos.log 2>&1 &
mp=$!
FACET_MEDIA_TEST=1 facet-player "$HOME/Videos/smoke test #1.mp4" > /tmp/player.log 2>&1 &
pp=$!
sleep 12
kill -0 $mp 2>/dev/null && echo PHOTOS-ALIVE >> /tmp/photos.log
kill -0 $pp 2>/dev/null && echo PLAYER-ALIVE >> /tmp/player.log
facet-media recent >> /tmp/player.log 2>&1
kill $mp $pp 2>/dev/null

# KWin's input-device interface used by facet-mouse (1.1.1).
busctl --user introspect org.kde.KWin /org/kde/KWin/InputDevice > /tmp/kwin-input.txt 2>&1
for d in $(busctl --user get-property org.kde.KWin /org/kde/KWin/InputDevice org.kde.KWin.InputDeviceManager devicesSysNames 2>/dev/null | grep -oE '"[^"]+"' | tr -d '"'); do
    busctl --user introspect org.kde.KWin "/org/kde/KWin/InputDevice/$d" >> /tmp/kwin-input.txt 2>&1
done
facet-mouse apply >> /tmp/kwin-input.txt 2>&1

# Plasma with the animated Facet Aurora wallpaper (switched on by the real helper).
if command -v plasmashell >/dev/null; then
    plasmashell --no-respawn > /tmp/plasma.log 2>&1 &
    ppid=$!
    sleep 20
    facet-wallpaper on >> /tmp/plasma.log 2>&1 && echo "WALLPAPER-ON-OK" >> /tmp/plasma.log
    sleep 12
    facet-wallpaper status >> /tmp/plasma.log 2>&1
    kill -0 $ppid 2>/dev/null && echo PLASMA-ALIVE >> /tmp/plasma.log
    kill $ppid 2>/dev/null
fi
# Real screenshots for previews (saved to /shots when CI mounts it).
shot() { [ -d /shots ] && command -v spectacle >/dev/null && timeout 20 spectacle -b -n -f -o "/shots/$1.png" >> /tmp/shots.log 2>&1; echo "shot $1 rc=$?" >> /tmp/shots.log; }

# 1.3.4: Files (Dolphin) with the Facet look.
mkdir -p "$HOME/Documents" "$HOME/Downloads" "$HOME/Music" "$HOME/Videos/Clips" "$HOME/Desktop"
timeout 30 facet-files-look apply > /tmp/fileslook.log 2>&1 && echo FILES-LOOK-OK >> /tmp/fileslook.log
grep -q "Theme=Facet" "$HOME/.config/kdeglobals" 2>/dev/null && echo ICONS-OK >> /tmp/fileslook.log
grep -q "MenuBar=Disabled" "$HOME/.config/dolphinrc" 2>/dev/null && echo DOLPHIN-OK >> /tmp/fileslook.log
dolphin --new-window "$HOME" >> /tmp/fileslook.log 2>&1 &
dp=$!
sleep 10
kill -0 $dp 2>/dev/null && echo DOLPHIN-ALIVE >> /tmp/fileslook.log
shot "files"
kill $dp 2>/dev/null

# 1.6.0 previews, drawn by the shell itself (grabToImage).
kill $wp 2>/dev/null
qs -c facet ipc call shot take taskbar >/dev/null 2>&1; sleep 2
qs -c facet ipc call weather open >/dev/null 2>&1; sleep 2; qs -c facet ipc call shot take weather >/dev/null 2>&1; sleep 2; qs -c facet ipc call weather close >/dev/null 2>&1
qs -c facet ipc call calendar open >/dev/null 2>&1; sleep 2; qs -c facet ipc call shot take calendar >/dev/null 2>&1; sleep 2; qs -c facet ipc call calendar close >/dev/null 2>&1
qs -c facet ipc call settings page weather >/dev/null 2>&1; sleep 2; qs -c facet ipc call shot take settings >/dev/null 2>&1; sleep 2; qs -c facet ipc call settings close >/dev/null 2>&1
qs -c facet ipc call launcher open >/dev/null 2>&1; sleep 2; qs -c facet ipc call shot take launcher >/dev/null 2>&1; sleep 2; qs -c facet ipc call launcher close >/dev/null 2>&1

# Screenshots last (best effort; never blocks the test).
qs -c facet ipc call launcher open >/dev/null 2>&1; sleep 2; shot "start-menu"; qs -c facet ipc call launcher close >/dev/null 2>&1
qs -c facet ipc call settings page gaming >/dev/null 2>&1; sleep 2; shot "settings-gaming"; qs -c facet ipc call settings close >/dev/null 2>&1
qs -c facet ipc call taskbarmenu kind pin-browser >/dev/null 2>&1; sleep 2; shot "taskbar-menu-chrome"; qs -c facet ipc call taskbarmenu close >/dev/null 2>&1
qs -c facet ipc call taskbarmenu kind bar >/dev/null 2>&1; sleep 2; shot "taskbar-menu"; qs -c facet ipc call taskbarmenu close >/dev/null 2>&1

kill $pid 2>/dev/null; sleep 1
EOF
chmod +x /tmp/session.sh

timeout 420 dbus-run-session -- kwin_wayland --virtual --no-lockscreen --width 3440 --height 1440 \
    --exit-with-session /tmp/session.sh > /tmp/kwin.log 2>&1
# 1.2.2 boot setup, for real inside the image (scratch root, a throwaway admin account).
useradd -m -G wheel facetsmoke >/dev/null 2>&1
bh="$(getent passwd facetsmoke | cut -d: -f6)"
mkdir -p /tmp/bsroot/boot/grub2 "/tmp/bsroot$bh/.config"; chown -R facetsmoke "/tmp/bsroot$bh"
FACET_ROOT=/tmp/bsroot FACET_GRUBDIR=/tmp/bsroot/boot/grub2 /usr/libexec/facet/boot-setup > /tmp/bootsetup.log 2>&1
echo "== boot setup"; cat /tmp/bootsetup.log; cat /tmp/bsroot/etc/plasmalogin.conf.d/zz-facet-autologin.conf 2>/dev/null
[ -f /tmp/bsroot/etc/plasmalogin.conf.d/zz-facet-autologin.conf ] && BOOTFAIL="automatic sign-in was turned on (1.3.2: never by itself)"
grep -q "timeout_style=hidden" /tmp/bsroot/boot/grub2/custom.cfg 2>/dev/null || BOOTFAIL="boot menu wasn't hidden"
userdel -r facetsmoke >/dev/null 2>&1

echo "== kwin (tail)"; tail -5 /tmp/kwin.log
echo "== ipc"; cat /tmp/ipc.log 2>/dev/null
echo "== quickshell log"; cat "$LOG" 2>/dev/null

fail=0
[ -f /tmp/alive ] || { echo "SMOKE FAIL: the Facet shell did not stay running"; fail=1; }
grep -q "Configuration Loaded" "$LOG" 2>/dev/null || { echo "SMOKE FAIL: configuration did not load"; fail=1; }
# Any QML error/warning coming from Facet's own files fails the test.
if grep -E "facet/icons/" "$LOG" | grep -iE "cannot|error|fail"; then
    echo "SMOKE FAIL: a Facet icon didn't load"; fail=1
fi
if grep -E "(ERROR|WARN)" "$LOG" | grep -E "quickshell/facet/|facet/[A-Za-z]+\.qml|ReferenceError|TypeError|is not a type|Cannot assign|Unable to assign|is not defined|Type .* unavailable|Failed to load" \
    | grep -vE "${FACET_SMOKE_ALLOW:-^$}"; then
    echo "SMOKE FAIL: QML problems above"; fail=1
fi
# Settings window self-check (1.2.1): every page must get real room.
echo "== settings layout"; grep -E "FACET-LAYOUT-(OK|FAIL)" "$LOG" | sed 's/.*FACET-/FACET-/' | sort -u
if grep -q "FACET-LAYOUT-FAIL" "$LOG"; then
    echo "SMOKE FAIL: a Settings page was squeezed or blank"; fail=1
fi
for pg in display sound internet appearance weather gaming files security account updates about; do
    grep -q "FACET-LAYOUT-OK settings page=$pg " "$LOG" || { echo "SMOKE FAIL: Settings page '$pg' didn't pass its layout check"; fail=1; }
done
if grep -qE "No such target|not found|not expected|Run with --help|[Ee]rror" /tmp/ipc.log 2>/dev/null; then
    echo "SMOKE FAIL: an IPC call didn't work"; grep -B1 -E "No such target|not found|not expected|Run with --help|[Ee]rror" /tmp/ipc.log; fail=1
fi
echo "== facet photos"; cat /tmp/photos.log 2>/dev/null | tail -30
echo "== facet player"; cat /tmp/ffmpeg.log 2>/dev/null; cat /tmp/player.log 2>/dev/null | tail -30
grep -q "PHOTOS-ALIVE" /tmp/photos.log || { echo "SMOKE FAIL: Facet Photos didn't stay open"; fail=1; }
grep -q "PLAYER-ALIVE" /tmp/player.log || { echo "SMOKE FAIL: Facet Player didn't stay open"; fail=1; }
grep -qE "FACET-PHOTOS viewing=true count=[1-9].* image=1 " /tmp/photos.log || { echo "SMOKE FAIL: Facet Photos didn't show the pictures"; fail=1; }
grep -qE "FACET-PLAYER loaded=true video=true pos=[1-9][0-9]* .* error=0 " /tmp/player.log || { echo "SMOKE FAIL: Facet Player didn't play the test video"; fail=1; }
grep -q "smoke test #1.mp4" /tmp/player.log || { echo "SMOKE FAIL: Facet Player didn't remember the recent file"; fail=1; }
if cat /tmp/photos.log /tmp/player.log | grep -E "(ERROR|WARN)" | grep -E "facet-media/|ReferenceError|TypeError"; then
    echo "SMOKE FAIL: QML problems in Facet Photos/Player"; fail=1
fi
/usr/libexec/facet/accounts.py list | python3 -c 'import json,sys; json.load(sys.stdin)' || { echo "SMOKE FAIL: accounts list"; fail=1; }
echo "== files look (1.3.4)"; cat /tmp/fileslook.log 2>/dev/null | grep -vE "^\s*$" | tail -15; cat /tmp/shots.log 2>/dev/null | tail -5; ls -la /shots 2>/dev/null
for w in FILES-LOOK-OK ICONS-OK DOLPHIN-OK DOLPHIN-ALIVE; do grep -q "$w" /tmp/fileslook.log || { echo "SMOKE FAIL: Files look: $w missing"; fail=1; }; done
echo "== 1.4.0 helpers"
python3 -c 'import json; g=json.load(open("/usr/share/facet/anticheat.json")); print("anticheat games:", len(g["games"]), g["source"])' || { echo "SMOKE FAIL: anti-cheat list missing"; fail=1; }
facet-anticheat match reaper SteamLaunch AppId=578080 -- x || { echo "SMOKE FAIL: Needs Windows check doesn't know PUBG"; fail=1; }
facet-drives plan > /tmp/drives.json 2>&1 && python3 -c 'import json; json.load(open("/tmp/drives.json"))' \
    || { echo "SMOKE FAIL: facet-drives can't read the drives"; cat /tmp/drives.json; fail=1; }
HOME=/tmp/ovl facet-overlay on && grep -q "toggle_hud" /tmp/ovl/.config/MangoHud/MangoHud.conf || { echo "SMOKE FAIL: FPS overlay config"; fail=1; }
command -v kdeconnect-cli >/dev/null || { echo "SMOKE FAIL: KDE Connect missing"; fail=1; }
firewall-offline-cmd --zone=facet-home --list-ports 2>/dev/null | grep -q 1714-1764 || { echo "SMOKE FAIL: facet-home zone"; fail=1; }
firewall-offline-cmd --zone=facet --list-ports 2>/dev/null | grep -q 1714 && { echo "SMOKE FAIL: phone link open on every network"; fail=1; }
echo "== facet mail"; tail -15 /tmp/mail.log 2>/dev/null
grep -q MAIL-ALIVE /tmp/mail.log || { echo "SMOKE FAIL: Facet Mail didn't stay open"; fail=1; }
grep -E "(ERROR|WARN)" /tmp/mail.log | grep -E "facet-mail/|ReferenceError|TypeError" && { echo "SMOKE FAIL: QML problems in Facet Mail"; fail=1; }
command -v secret-tool >/dev/null || { echo "SMOKE FAIL: secret-tool missing (Facet Mail keyring)"; fail=1; }
/usr/libexec/facet/mail.py accounts | grep -q '"ok": true' || { echo "SMOKE FAIL: mail helper"; fail=1; }
echo "== weather (1.6.0)"; cat /tmp/weather.json 2>/dev/null | head -c 400; echo
python3 -c 'import json; d=json.load(open("/tmp/weather.json")); assert d["ok"] and d["place"] == "Amherst" and len(d["hourly"]) == 12, d' \
    || { echo "SMOKE FAIL: weather helper didn't read the forecast"; fail=1; }
grep -q "FACET-LAYOUT-OK settings page=weather " "$LOG" || true
echo "== vertex write (1.6.0)"; tail -15 /tmp/write.log 2>/dev/null
echo "== preview grabs"; grep -h "FACET-SHOT" "$LOG" /tmp/write.log 2>/dev/null | grep -v "FACET-SHOT [a-z]* [A-Za-z0-9+/=]\{100\}" | cut -c1-160
grep -q WRITE-ALIVE /tmp/write.log || { echo "SMOKE FAIL: Vertex Write didn't stay open"; fail=1; }
grep -qE "FACET-WRITE loaded=true words=[1-9]" /tmp/write.log || { echo "SMOKE FAIL: Vertex Write didn't open the test document"; fail=1; }
grep -qE "FACET-WRITE .* bold=[0-9]" /tmp/write.log || { echo "SMOKE FAIL: Vertex Write lost the bold text"; fail=1; }
grep -E "(ERROR|WARN)" /tmp/write.log | grep -E "facet-write/|ReferenceError|TypeError|is not a type|Cannot assign" && { echo "SMOKE FAIL: QML problems in Vertex Write"; fail=1; }
command -v kdialog >/dev/null || { echo "SMOKE FAIL: kdialog missing (Vertex Write's Open/Save window)"; fail=1; }
echo "== kwin input"; grep -E "devicesSysNames|pointerAccelerationProfile|supportsPointerAccelerationProfileFlat|mouse acceleration" /tmp/kwin-input.txt | head
# The virtual test screen has no real mice (no libinput), so KWin doesn't publish
# its input devices there. Check KWin itself provides exactly what facet-mouse uses.
kwin_libs="$(ls /usr/lib64/libkwin.so* /usr/bin/kwin_wayland 2>/dev/null)"
for want in "/org/kde/KWin/InputDevice" "org.kde.KWin.InputDeviceManager" "devicesSysNames" \
            "org.kde.KWin.InputDevice" "pointerAccelerationProfileFlat" "pointerAccelerationProfileAdaptive" \
            "supportsPointerAccelerationProfileFlat"; do
    # Qt keeps some strings as UTF-16, so look for both spellings.
    if ! python3 -c 'import sys; w=sys.argv[1]; d=b"".join(open(f,"rb").read() for f in sys.argv[2:]); sys.exit(0 if (w.encode() in d or w.encode("utf-16-le") in d) else 1)' "$want" $kwin_libs; then
        echo "SMOKE FAIL: KWin doesn't provide '$want' (needed by facet-mouse)"; fail=1
    fi
done
if [ -f /tmp/plasma.log ]; then
    echo "== plasma (wallpaper lines)"; grep -iE "aurora|wallpaper|WALLPAPER|PLASMA-ALIVE|^on$|^off$" /tmp/plasma.log | head -40
    grep -q "WALLPAPER-ON-OK" /tmp/plasma.log || { echo "SMOKE FAIL: couldn't switch on the animated wallpaper"; fail=1; }
    grep -qx "on" /tmp/plasma.log || { echo "SMOKE FAIL: Plasma didn't keep the animated wallpaper"; fail=1; }
    grep -q "PLASMA-ALIVE" /tmp/plasma.log || { echo "SMOKE FAIL: Plasma crashed with the animated wallpaper"; fail=1; }
    if grep -E "org\.facet\.aurora" /tmp/plasma.log | grep -iE "error|warn|not a type|not installed|cannot|unable|undefined"; then
        echo "SMOKE FAIL: the animated wallpaper has QML problems"; fail=1
    fi
fi
[ -n "${BOOTFAIL:-}" ] && { echo "SMOKE FAIL: boot setup: $BOOTFAIL"; fail=1; }
# Preview pictures into the log (CI artifacts can't always be fetched): "FACET-SHOT name <base64 line>".
echo "== preview pictures"; ls -la "$FACET_SHOTS" 2>/dev/null
for f in "$FACET_SHOTS"/*.png; do
    [ -f "$f" ] || continue
    n="$(basename "$f" .png)"
    python3 -c 'import sys,base64,textwrap; d=base64.b64encode(open(sys.argv[1],"rb").read()).decode(); [print("FACET-SHOT", sys.argv[2], l) for l in textwrap.wrap(d, 2000)]' "$f" "$n"
done
[ $fail = 0 ] && echo "SMOKE OK: Facet shell loaded, all panels opened without QML errors"
exit $fail
