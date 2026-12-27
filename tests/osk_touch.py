#!/usr/bin/env python3
"""6.3: types on the on-screen keyboard with pretend fingers (needs PySide6; not part of
the image build): fast typing with two fingers, Shift, accents by holding, Ctrl+C, Backspace."""
import os
import shutil
import sys
import tempfile

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
from PySide6.QtCore import QPoint, QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtTest import QTest

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
T = tempfile.mkdtemp()
shutil.copy(os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet/Osk.qml"), T)
open(T + "/Theme.qml", "w").write("""pragma Singleton
import QtQuick
QtObject { property color text: "white"; property color faint: "grey"; property color edge: "grey"; property color solid: "black"; property string font: ""
  function cornerR(a, b) { return b } function acc(a) { return Qt.rgba(0, 0, 1, a) } function lit(a) { return acc(a) } function over(a) { return acc(a) } }""")
open(T + "/qmldir", "w").write("singleton Theme Theme.qml\nOsk Osk.qml\n")
open(T + "/main.qml", "w").write("""import QtQuick
import QtQuick.Window
import "."
Window { width: 1200; height: 336; visible: true; property string log: ""
  Osk { id: k; objectName: "touchKeys"; anchors.fill: parent; onTyped: t => log += t; onPressed: (m, c) => log += "<" + m + "," + c + ">" }
  function where(name) { for (var i of k.keys) if ((i.key.n !== undefined ? i.key.n : i.key.t) === name) return Qt.point(i.x + i.w / 2, i.y + i.h / 2); return Qt.point(-1, -1); } }""")
app = QGuiApplication(sys.argv)
eng = QQmlApplicationEngine(QUrl.fromLocalFile(T + "/main.qml"))
w = eng.rootObjects()[0]
dev = QTest.createTouchDevice()
QTest.qWait(200)


def at(n):
    p = w.where(n)
    assert p.x() >= 0, n
    return QPoint(int(p.x()), int(p.y()))


def down(i, p): QTest.touchEvent(w, dev).press(i, p, w).commit()
def up(i, p): QTest.touchEvent(w, dev).release(i, p, w).commit()


def tap(n, ms=20):
    p = at(n)
    down(0, p); QTest.qWait(ms); up(0, p); QTest.qWait(20)


def check(what, want):
    got = w.property("log")
    w.setProperty("log", "")
    print("ok" if got == want else "WRONG", what, repr(got), "" if got == want else "not " + repr(want))
    if got != want:
        sys.exit(1)


for c in "hi": tap(c)
check("letters", "hi")
tap("⇧"); tap("g"); tap("r"); check("Shift for one letter", "Gr")
tap("⇧"); tap("⇧"); tap("a"); tap("b"); tap("⇧"); tap("c"); check("Shift twice stays", "ABc")
a, b = at("t"), at("o")
down(0, a); QTest.qWait(15); QTest.touchEvent(w, dev).stationary(0).press(1, b, w).commit(); QTest.qWait(15)
QTest.touchEvent(w, dev).release(0, a, w).stationary(1).commit(); QTest.qWait(15); up(1, b); QTest.qWait(30)
check("two fingers, overlapping", "to")
tap("e", 600); check("holding e picks the first", "3")
p = at("e"); down(0, p); QTest.qWait(500)
for i in range(1, 7): QTest.touchEvent(w, dev).move(0, p + QPoint(18 * i, 0), w).commit(); QTest.qWait(10)
up(0, p + QPoint(108, 0)); QTest.qWait(30); check("and sliding along, an accent", "é")
tap("⌫"); check("Backspace once", "<0,14>")
tap("⌫", 800); n = w.property("log").count("<0,14>"); w.setProperty("log", ""); assert 4 <= n <= 9, n; print("ok holding Backspace", n)
tap("Ctrl…"); tap("Ctrl C"); tap("Ctrl"); tap("abc"); tap("z"); check("Ctrl+C, then Ctrl+Z", "<4,46><4,44>")
tap("?123"); tap("7"); tap("abc"); tap(" "); tap("Enter"); check("digits, space, Enter", "7 <0,28>")
print("OSK-TOUCH-OK")
shutil.rmtree(T)
