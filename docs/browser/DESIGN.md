# Vertex Browser — how it's built

- `build_files/vertex-browser/main.cpp` — `vertex-browser-host`: starts Qt WebEngine, loads
  `/usr/share/vertex/browser/Browser.qml`, exposes `Host` (helper calls, cookie import,
  clipboard). One process per user: a second launch hands its URLs over a local socket.
  Built in the Containerfile's `browser` stage (no compilers in the image).
  Quickshell can't host Qt WebEngine, which is why the browser has its own small host.
- `system_files/usr/share/vertex/browser/*.qml` — the whole interface. Same Theme tokens and
  Prism panel as the shell (Prism.qml is copied in at build time).
- `system_files/usr/libexec/facet/browser.py` — Chrome import and the keyring.
  Chrome's passwords/cookies are AES-128-CBC with a key from KDE Wallet / Secret Service
  ("Chrome Safe Storage"), or Chrome's fixed fallback key; decrypted in plain Python.
- Data: `~/.local/share/facet/browser` (Databases/ = bookmarks, history, settings, sign-in
  list without passwords; engine/ = Chromium profile: cookies, cache, extensions).
  Passwords: one keyring item, "Vertex Browser saved passwords".
- Qt 6.9+: a profile declared directly in QML is always off-the-record, so the profile is
  made from `WebEngineProfilePrototype` (falls back to the old way on older Qt).
- Extensions need Qt WebEngine 6.10+ (`profile.extensionManager`); without it the page
  says so and everything else works.

Tests: `tests/test_browser.py` (helper, fake Chrome via `tests/fake_chrome.py` and
`tests/fake/secret-tool`), `tests/smoke-browser.sh` (real QML on PySide6's WebEngine via
`tests/browser_host.py`, a stand-in for the C++ host).
