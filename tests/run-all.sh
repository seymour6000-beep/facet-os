#!/usr/bin/env bash
# Runs every Facet OS check that works without a real PC.
set -e -o pipefail   # a failing check fails the whole run, also behind "| tail"
cd "$(dirname "$0")/.."
export PYTHONDONTWRITEBYTECODE=1
echo "== shell syntax";   for f in system_files/usr/bin/facet-{chrome,open,power,session,plasma-panel,reboot-windows,game,scan,lock-at-login,update,report,wallpaper,mouse,taskbar,settings,clips,overlay,photos,player,files-look,write,bandbox,look,dnd,snip,windows,core} system_files/usr/bin/vertex-niri-session system_files/usr/libexec/facet/* build_files/build.sh; do [ -f "$f" ] || continue; case "$f" in *.py) python3 -m py_compile "$f";; *) bash -n "$f";; esac; done; find system_files -name __pycache__ -exec rm -rf {} +; echo ok
python3 -m py_compile system_files/usr/bin/vertex-niri-display; find system_files -name __pycache__ -exec rm -rf {} + 2>/dev/null; echo "== facet-net";      python3 -W ignore tests/test_facet_net.py 2>&1 | tail -1
echo "== facet-display";  python3 -W ignore tests/test_facet_display.py 2>&1 | tail -1
echo "== fuzz";           python3 -W ignore tests/test_fuzz.py 2>&1 | tail -1
echo "== logic.js";       node tests/test_logic.mjs
echo "== QML structure";  node tests/qml_lint.mjs; node tests/qml_lint.mjs facet-media; node tests/qml_lint.mjs facet-mail; node tests/qml_lint.mjs facet-write; node tests/qml_lint.mjs facet-bandbox; node tests/qml_lint.mjs facet-files; node tests/qml_lint.mjs facet-tasks; node tests/qml_lint.mjs facet-store
echo "== QML compiles (with PySide6)"; rc=0; python3 tools/qs-preview/compile_all.py 2>/dev/null || rc=$?; [ $rc = 0 ] || [ $rc = 77 ]
echo "== build config";   python3 -W ignore tests/test_build_config.py 2>&1 | tail -1
echo "== soak";           bash tests/test_soak.sh | tail -1
echo "== security";       bash tests/test_security.sh | tail -1
echo "== pin";            bash tests/test_pin.sh | tail -1
echo "== weather (1.6.0)"; python3 -W ignore tests/test_weather.py 2>&1 | tail -1
echo "== bandbox (2.1.0)"; python3 -W ignore tests/test_bandbox.py 2>&1 | tail -1
echo "== write (1.6.0)";  python3 -W ignore tests/test_write.py 2>&1 | tail -1
echo "== rename (1.6.0)"; python3 -W ignore tests/test_vertex_160.py 2>&1 | tail -1
echo "== browser";        python3 -W ignore tests/test_browser.py 2>&1 | tail -1
echo "== browser QML";    bash tests/smoke-browser.sh | tail -1
echo "== mail";           python3 -W ignore tests/test_mail.py 2>&1 | tail -1
echo "== accounts";       python3 -W ignore tests/test_accounts.py 2>&1 | tail -1
echo "== windows (1.7.1)"; python3 -W ignore tests/test_windows.py 2>&1 | tail -1
echo "== niri windows (3.0)"; python3 -W ignore tests/test_niri_windows.py 2>&1 | tail -1
echo "== 3.6.0 (search, storage, recording, night light)"; python3 -W ignore tests/test_360.py 2>&1 | tail -1
echo "== 3.5.0 (settings pages)"; python3 -W ignore tests/test_350.py 2>&1 | tail -1
echo "== 3.4.0 (clipboard, sleep, desktop)"; python3 -W ignore tests/test_340.py 2>&1 | tail -1
echo "== snapping (2.4)"; python3 -W ignore tests/test_snap.py 2>&1 | tail -1
echo "== Super key (3.3.0)"; python3 -W ignore tests/test_superkey.py 2>&1 | tail -1
echo "== minimise (3.6.1)"; python3 -W ignore tests/test_minimize_361.py 2>&1 | tail -1
echo "== wallpapers (3.7.0)"; python3 -W ignore tests/test_wallpapers_370.py 2>&1 | tail -1
echo "== notifications (3.8.1)"; python3 -W ignore tests/test_notify_381.py 2>&1 | tail -1
echo "== accents (3.9.0)"; python3 -W ignore tests/test_accents_390.py 2>&1 | tail -1
echo "== Google sign-in (3.9.2)"; python3 -W ignore tests/test_google_signin_392.py 2>&1 | tail -1
echo "== boot screen (3.9.3)"; python3 -W ignore tests/test_boot_393.py 2>&1 | tail -1
echo "== notifications (3.10.1)"; python3 -W ignore tests/test_notify_3101.py 2>&1 | tail -1
echo "== rise notifications, glass taskbar (5.4.0)"; python3 -W ignore tests/test_540.py 2>&1 | tail -1
echo "== logo and boot screen (6.4.0)"; python3 -W ignore tests/test_640.py 2>&1 | tail -1
echo "== night drive (6.2.1)"; python3 -W ignore tests/test_drive.py 2>&1 | tail -1
echo "== settings, lifted (5.5.0)"; python3 -W ignore tests/test_550.py 2>&1 | tail -1
echo "== touch and tablets (6.3.0)"; python3 -W ignore tests/test_630.py 2>&1 | tail -1
echo "== Corsair (6.2.0)"; python3 -W ignore tests/test_620.py 2>&1 | tail -1
echo "== the equalizer (6.1.0)"; python3 -W ignore tests/test_610.py 2>&1 | tail -1
echo "== the wallet, and less KDE (6.0.1)"; python3 -W ignore tests/test_601.py 2>&1 | tail -1
echo "== Alloy Core (6.0.0)"; python3 -W ignore tests/test_600.py 2>&1 | tail -1
echo "== horizon start menu (3.12.0)"; python3 -W ignore tests/test_start_3120.py 2>&1 | tail -1
echo "== 4.0.0";          python3 -W ignore tests/test_400.py 2>&1 | tail -1
echo "== 5.0.0 (Halo)"; python3 -W ignore tests/test_500.py 2>&1 | tail -1
echo "== 5.1.0 (file windows, password, pointer)"; python3 -W ignore tests/test_510.py 2>&1 | tail -1
echo "== 5.2.0 (task manager, settings pages, terminal)"; python3 -W ignore tests/test_520.py 2>&1 | tail -1
echo "== 5.3.0 (store)"; python3 -W ignore tests/test_530.py 2>&1 | tail -1
echo "== 4.0.0 apps";     python3 -W ignore tests/test_400_apps.py 2>&1 | tail -1
echo "== 4.0.0 (the shell review)"; python3 -W ignore tests/test_400_shell.py 2>&1 | tail -1
echo "== 4.0.0 (scripts)"; python3 -W ignore tests/test_400_scripts.py 2>&1 | tail -1
echo "== 4.1.0";          python3 -W ignore tests/test_410.py 2>&1 | tail -1
echo "== 4.5.0";          python3 -W ignore tests/test_450.py 2>&1 | tail -1
echo "== 4.2.0";          python3 -W ignore tests/test_420.py 2>&1 | tail -1
echo "== 4.3.0";          python3 -W ignore tests/test_430.py 2>&1 | tail -1
echo "== 4.4.0 and 4.4.1"; python3 -W ignore tests/test_440.py 2>&1 | tail -1
echo "== accent colours (3.1.0)"; python3 -W ignore tests/test_accent.py 2>&1 | tail -1
echo "== niri settings (3.0.1)"; python3 -W ignore tests/test_niri_config.py 2>&1 | tail -1
echo "== niri screens (3.0)"; python3 -W ignore tests/test_niri_display.py 2>&1 | tail -1
echo "== scripts";        bash tests/test_scripts.sh | tail -1
echo "== updates";        bash tests/test_update.sh | tail -1
echo "== Vertex to Alloy and back"; python3 -W ignore tests/test_switch.py 2>&1 | tail -1
echo "== live updates (1.8.0)"; python3 -W ignore tests/test_live_update.py 2>&1 | tail -1
echo "== bug reports";    python3 -W ignore tests/test_report.py 2>&1 | tail -1
echo "== gaming (1.4.0)"; python3 -W ignore tests/test_gaming_140.py 2>&1 | tail -1
echo "== start menu (2.0.0)"; python3 -W ignore tests/test_steam_recent.py 2>&1 | tail -1
echo "== game mode bar (2.0.0)"; bash tests/test_gamebar.sh | tail -1
echo "== Alloy";            python3 -W ignore tests/test_alloy.py 2>&1 | tail -1
echo "== back from Vertex";   python3 -W ignore tests/test_sunholm_back.py 2>&1 | tail -1
echo "== Alloy 1.4.1 (the review)"; python3 -W ignore tests/test_alloy_141.py 2>&1 | tail -1
echo "== Alloy 2.0 (the refresh)"; python3 -W ignore tests/test_alloy_200.py 2>&1 | tail -1
echo "== Alloy 2.1 (the equalizer)"; python3 -W ignore tests/test_alloy_210.py 2>&1 | tail -1
echo "== Alloy 2.3 (glass and the Deck)"; python3 -W ignore tests/test_alloy_230.py 2>&1 | tail -1
echo "== Alloy 2.4 (Bridge, the way in)"; python3 -W ignore tests/test_alloy_240.py 2>&1 | tail -1
echo "== Alloy 2.7 (the deck of cards)"; python3 -W ignore tests/test_alloy_270.py 2>&1 | tail -1
echo "== Alloy 2.6 (Alloy Core)"; python3 -W ignore tests/test_alloy_260.py 2>&1 | tail -1
echo "== the phone, live (2.10)"; python3 -W ignore tests/test_phone_live.py 2>&1 | tail -1
echo "== Alloy 2.10 (the phone window)"; python3 -W ignore tests/test_alloy_2100.py 2>&1 | tail -1
echo "== Alloy 3.0 (scenes and the live desktop)"; python3 -W ignore tests/test_alloy_300.py 2>&1 | tail -1
echo "== Alloy 3.1 (the truck logbook)"; python3 -W ignore tests/test_alloy_310.py 2>&1 | tail -1
echo "== Alloy 3.3 (Ask, doctor, company, dashboard)"; python3 -W ignore tests/test_alloy_330.py 2>&1 | tail -1
echo "== Alloy 3.3.1 (your truck on the keyboard)"; python3 -W ignore tests/test_alloy_331.py 2>&1 | tail -1
echo "== Alloy 3.4 (your Ford)"; python3 -W ignore tests/test_alloy_340.py 2>&1 | tail -1
echo "== Alloy 3.5 (your picture)"; python3 -W ignore tests/test_alloy_350.py 2>&1 | tail -1
echo "== Alloy 3.2 (the Time machine)"; python3 -W ignore tests/test_alloy_320.py 2>&1 | tail -1
echo "== Alloy 3.6 (lighter)"; python3 -W ignore tests/test_alloy_360.py 2>&1 | tail -1
echo "== Alloy 3.7 (optional updates)"; python3 -W ignore tests/test_alloy_370.py 2>&1 | tail -1
echo "== Alloy and Sunholm in Updates"; python3 -W ignore tests/test_sister.py 2>&1 | tail -1
echo "== the names (tools/rename.py)"; python3 tools/rename.py --check && echo OK
