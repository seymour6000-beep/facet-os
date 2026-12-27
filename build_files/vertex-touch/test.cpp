// 6.3: runs while the image is built: a tap clicks, a hold right-clicks once (and doesn't
// click), a drag scrolls, and web pages and the keyboard are left alone.
#include <QGuiApplication>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QtTest>

static const char *QML = R"(
import QtQuick
import QtQuick.Window
Window { width: 400; height: 400; visible: true
    property string log: ""
    Flickable { id: f; objectName: "flick"; width: 200; height: 400; contentHeight: 2000
        MouseArea { width: 200; height: 2000; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: m => log += m.button === Qt.RightButton ? "R" : "L"; onCanceled: log += "c" } }
    Item { objectName: "touchKeys"; x: 200; width: 200; height: 200
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: m => log += m.button === Qt.RightButton ? "r" : "l" } }
    MouseArea { x: 200; y: 200; width: 200; height: 200; onClicked: log += "x"; onCanceled: log += "c" } })";

int main(int argc, char **argv)
{
    qputenv("QT_QPA_GENERIC_PLUGINS", "vertextouch");
    QGuiApplication app(argc, argv);
    QQmlEngine engine;
    QQmlComponent c(&engine);
    c.setData(QML, QUrl());
    auto *w = qobject_cast<QQuickWindow *>(c.create());
    if (!w) { qWarning() << c.errors(); return 2; }
    auto *dev = QTest::createTouchDevice();
    if (!QTest::qWaitForWindowExposed(w)) return 3;
    int bad = 0;
    auto touch = [&](QPoint p, int ms, QPoint to) {
        w->setProperty("log", "");
        QTest::touchEvent(w, dev).press(0, p, w);
        QTest::qWait(ms);
        for (int i = 1; i <= 8 && to != p; ++i) { QTest::touchEvent(w, dev).move(0, p + (to - p) * i / 8, w); QTest::qWait(15); }
        QTest::touchEvent(w, dev).release(0, to, w);
        QTest::qWait(60);
        return w->property("log").toString();
    };
    auto check = [&](const char *what, const QString &got, const QString &want) { if (got != want) { ++bad; qWarning() << "WRONG" << what << got << "not" << want; } else qInfo() << "ok" << what; };
    check("a tap", touch({50, 50}, 60, {50, 50}), "L");
    QString h = touch({50, 50}, 900, {50, 50});
    check("a hold is one right-click", QString::number(h.count('R')) + QString::number(h.count('L')), "10");
    check("a hold where only clicks count does nothing", touch({250, 350}, 900, {250, 350}).remove('c'), "");
    check("a tap after it", touch({50, 50}, 60, {50, 50}), "L");
    check("a long hold on the keyboard", touch({300, 50}, 900, {300, 50}), "l");
    touch({50, 350}, 30, {50, 50});
    QTest::qWait(300);
    auto *flick = w->findChild<QQuickItem *>("flick");
    check("a drag scrolls", flick->property("contentY").toReal() > 100 ? "yes" : "no", "yes");
    if (!bad) qInfo() << "TOUCH-OK";
    return bad;
}
