// Vertex OS 6.3: hold a finger still for a right-click, everywhere in Vertex's own
// programs (the taskbar, Start, Files…), the way tablets do. Qt turns a tap into a left
// click by itself, but nothing turns a hold into a right one. Loaded with
// QT_QPA_GENERIC_PLUGINS=vertextouch, so none of the shell's own files need it: without
// it everything still works, only holding does nothing.
#include <QCoreApplication>
#include <QFileInfo>
#include <QGenericPlugin>
#include <QGuiApplication>
#include <QMouseEvent>
#include <QPointer>
#include <QQuickItem>
#include <QQuickWindow>
#include <QTimer>
#include <QTouchEvent>

class Hold : public QObject
{
    Q_OBJECT
public:
    explicit Hold(QObject *parent = nullptr) : QObject(parent)
    {
        timer.setSingleShot(true);
        timer.setInterval(550);
        connect(&timer, &QTimer::timeout, this, &Hold::held);
        qApp->installEventFilter(this);
    }

    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (busy || !e->isPointerEvent())
            return false;
        auto *w = qobject_cast<QQuickWindow *>(o);
        if (!w)
            return false;
        switch (e->type()) {
        case QEvent::TouchBegin: {
            auto *t = static_cast<QTouchEvent *>(e);
            swallow = false;
            if (t->points().size() == 1 && !leaveAlone(w->contentItem(), t->points().first().scenePosition())) {
                window = w;
                device = t->pointingDevice();
                at = t->points().first().scenePosition();
                global = t->points().first().globalPosition();
                timer.start();
            }
            return false;
        }
        case QEvent::TouchUpdate: {
            if (swallow)
                return true;
            auto *t = static_cast<QTouchEvent *>(e);
            if (t->points().size() != 1 || (t->points().first().scenePosition() - at).manhattanLength() > 14)
                timer.stop();
            return false;
        }
        case QEvent::TouchEnd:
        case QEvent::TouchCancel:
            timer.stop();
            if (swallow) {
                swallow = false;
                return true;
            }
            return false;
        default:
            return false;
        }
    }

private:
    // web pages do this themselves, and so does anything named "touchKeys" (the keyboard)
    static bool leaveAlone(QQuickItem *in, const QPointF &p)
    {
        QQuickItem *i = in;
        for (int depth = 0; i && depth < 200; ++depth) {
            const QByteArray n = i->metaObject()->className();
            if (n.contains("WebEngine") || n.contains("RenderWidget") || i->objectName() == QLatin1String("touchKeys"))
                return true;
            const QPointF q = i->mapFromScene(p);
            i = i->childAt(q.x(), q.y());
        }
        return false;
    }

    void held()
    {
        if (!window)
            return;
        busy = true;
        // whatever the finger was holding lets go without a click, then the right-click
        QTouchEvent cancel(QEvent::TouchCancel, device);
        QCoreApplication::sendEvent(window, &cancel);
        QMouseEvent press(QEvent::MouseButtonPress, at, at, global, Qt::RightButton, Qt::RightButton, Qt::NoModifier);
        QCoreApplication::sendEvent(window, &press);
        if (window) {
            QMouseEvent release(QEvent::MouseButtonRelease, at, at, global, Qt::RightButton, Qt::NoButton, Qt::NoModifier);
            QCoreApplication::sendEvent(window, &release);
        }
        busy = false;
        swallow = true;     // the rest of this touch, up to lifting the finger
    }

    QTimer timer;
    QPointer<QQuickWindow> window;
    const QPointingDevice *device = nullptr;
    QPointF at, global;
    bool busy = false;
    bool swallow = false;
};

class VertexTouch : public QGenericPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QGenericPluginFactoryInterface_iid FILE "touch.json")
public:
    QObject *create(const QString &name, const QString &) override
    {
        if (name.compare(QLatin1String("vertextouch"), Qt::CaseInsensitive) != 0)
            return nullptr;
        // only Vertex's own programs; the others know what to do with a finger themselves
        const QString p = QFileInfo(QCoreApplication::applicationFilePath()).fileName();
        static const QStringList ours{QStringLiteral("qs"), QStringLiteral("quickshell"), QStringLiteral("vertex-browser-host"), QStringLiteral("vertextouch-test")};
        return ours.contains(p) ? new Hold : new QObject;
    }
};

#include "touch.moc"
