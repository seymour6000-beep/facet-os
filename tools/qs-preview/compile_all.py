#!/usr/bin/env python3
"""Compiles every QML file of the shell and the Vertex apps with real Qt (PySide6)
and the preview's stand-ins. Finds what the structural lint can't: a property set
twice, a missing type, a syntax slip. Nothing is drawn.

  python3 tools/qs-preview/compile_all.py      (needs PySide6; exit 77 without it)
"""
import os
import sys
import tempfile

try:
    from PySide6.QtCore import QUrl
    from PySide6.QtGui import QGuiApplication
    from PySide6.QtQml import QQmlComponent, QQmlEngine
except ImportError:
    print("skipped: PySide6 isn't installed")
    sys.exit(77)

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import preview  # noqa: E402

# not in the stand-ins: only exist inside Quickshell itself
SKIP = {"shell.qml", "KeepAwake.qml", "LockScreen.qml"}


def main():
    app = QGuiApplication(sys.argv[:1])
    tmp = tempfile.mkdtemp(prefix="qscomp-")
    preview.preprocess(preview.QS, os.path.join(tmp, "qs"))
    bad = n = 0
    for d in ("facet", "facet-files", "facet-tasks", "facet-store", "facet-mail", "facet-media", "facet-write", "facet-bandbox"):
        eng = QQmlEngine()
        eng.addImportPath(os.path.join(preview.HERE, "stubs"))
        eng.rootContext().setContextProperty("PreviewEnv", preview.Env(tmp))
        for f in sorted(os.listdir(os.path.join(tmp, "qs", d))):
            if not f.endswith(".qml") or f in SKIP:
                continue
            n += 1
            c = QQmlComponent(eng, QUrl.fromLocalFile(os.path.join(tmp, "qs", d, f)))
            for e in c.errors():
                if os.sep + d + os.sep + f in e.toString():
                    bad += 1
                    print("%s/%s: line %d: %s" % (d, f, e.line(), e.description()))
    print("%d QML files compiled, %d problem(s)" % (n, bad))
    app.quit()
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
