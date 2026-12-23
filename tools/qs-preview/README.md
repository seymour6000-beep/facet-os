# Vertex QML preview (development only)

Runs pieces of the Vertex shell in PySide6 with stand-ins for Quickshell
(`stubs/`), on a 3440×1440 screen, and saves a PNG. Prints every QML warning,
so it also catches runtime errors the structural lint can't (it found a
self-binding bug in the 4.0 taskbar buttons).

    pip install PySide6        # once
    xvfb-run -a -s "-screen 0 3440x1440x24" \
      python3 tools/qs-preview/preview.py out.png "Taskbar { id: tb; screen: Quickshell.screens[0] }" steps.json

`steps.json` is `[[ms, "js"], …]`, run in the preview window: `find(stage, o => test)`
finds an item, ids in the snippet work (`tb.peekAt(…)`). `VP_ACCENT`, `VP_CORNERS`,
`VP_W`, `VP_H` and `VP_DIR` (another app folder, e.g. facet-files) change the setup.
The stand-ins are only good enough to draw; real behaviour is checked in CI
(tests/smoke-niri.sh, inside the built image).

`python3 tools/qs-preview/compile_all.py` compiles every QML file of the shell and
the apps (seconds, no drawing); tests/run-all.sh runs it when PySide6 is there.
