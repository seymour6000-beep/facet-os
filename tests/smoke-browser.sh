#!/usr/bin/env bash
# Vertex Browser: loads the real QML on Qt WebEngine (PySide6 stand-in for the
# C++ host), brings a fake Chrome over, opens every built-in page and a menu,
# and fails on any QML error. Skipped when PySide6 or Xvfb isn't installed.
set -u
cd "$(dirname "$0")/.."
python3 -c 'import PySide6.QtWebEngineQuick' 2>/dev/null && command -v xvfb-run >/dev/null || { echo "skipped (needs PySide6 and xvfb-run)"; exit 0; }
R="$PWD"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export HOME="$T" XDG_DATA_HOME="$T/data" XDG_CACHE_HOME="$T/cache" XDG_CONFIG_HOME="$T/config"
export PATH="$R/tests/fake:$PATH" FAKE_KEYRING="$T/keyring.json" FAKE_CHROME_KEY=kde-wallet-key
export VERTEX_RIDGELINE="$R/system_files/usr/share/wallpapers/VertexRidgeline/contents/images/1920x1080.jpg" VERTEX_ICON_DIR="$R/system_files/usr/share/facet/icons" VERTEX_DOWNLOADS="$T/Downloads"
export QTWEBENGINE_CHROMIUM_FLAGS="--no-sandbox" VERTEX_TEST_ECHO=1
python3 tests/fake_chrome.py "$T/.var/app/com.google.Chrome/config/google-chrome" kde-wallet-key >/dev/null
export VERTEX_TEST_STEPS='[[1500,"openImport()"],[3000,"importer.openTabs=true; importer.go()"],[8000,"importer.close(); tabs.length"],
 [8500,"browser.profile.offTheRecord"],[9000,"openPage(\"history\")"],[9800,"openPage(\"bookmarks\")"],[10600,"openPage(\"passwords\")"],
 [11400,"openPage(\"downloads\")"],[12200,"openPage(\"settings\")"],[13000,"openPage(\"extensions\")"],[13800,"mainMenu()"],
 [14600,"menu.close(); newTab(\"vertex://newtab\", {focus:true}); address.focusAndSelect(); address.update(\"git\"); address.rows.length"],
 [15400,"contentFocus(); closeTab(tab); tabs.length"]]'
export VERTEX_TEST_QUIT=16500
out="$(xvfb-run -a python3 tests/browser_host.py 2>&1)"
bad="$(printf '%s\n' "$out" | grep -E '\.qml:[0-9]+|STEP ERROR|ReferenceError|TypeError|Traceback' || true)"
steps="$(printf '%s\n' "$out" | grep -c '^STEP')"
if [ -n "$bad" ]; then printf '%s\n' "$bad"; echo "FAILED"; exit 1; fi
printf '%s\n' "$out" | grep -q '^STEP browser.profile.offTheRecord => False' || { echo "FAILED: profile doesn't keep data on disk"; exit 1; }
printf '%s\n' "$out" | grep -q '^STEP importer.close(); tabs.length => 4' || { echo "FAILED: Chrome's tabs didn't come over"; printf '%s\n' "$out" | grep '^STEP'; exit 1; }
echo "browser QML OK ($steps steps)"
