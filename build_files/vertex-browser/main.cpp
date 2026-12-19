// Vertex Browser host: starts Qt WebEngine (Chromium) and shows the browser's
// interface, which is plain QML in /usr/share/vertex/browser (same look as the
// rest of Vertex). Quickshell can't show web pages, so the browser gets this
// small program of its own. Everything else lives in QML and in
// /usr/libexec/facet/browser.py (Chrome import, saved passwords).
//
// One browser process per user: opening it again (taskbar, a link from another
// app) hands the address to the running one, which opens it in a new tab
// right away instead of starting Chromium a second time.
#include <QClipboard>
#include <QDateTime>
#include <QDir>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QNetworkCookie>
#include <QProcess>
#include <QRandomGenerator>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QStandardPaths>
#include <QUrl>
#include <QWebEngineCookieStore>
#include <QtWebEngineQuick/QQuickWebEngineProfile>
#include <QtWebEngineQuick/qtwebenginequickglobal.h>

static QString dataHome()
{
    QString d = qEnvironmentVariable("XDG_DATA_HOME");
    if (d.isEmpty()) d = QDir::homePath() + "/.local/share";
    return d + "/facet/browser";
}

static QString cacheHome()
{
    QString d = qEnvironmentVariable("XDG_CACHE_HOME");
    if (d.isEmpty()) d = QDir::homePath() + "/.cache";
    return d + "/facet/browser";
}

static QString socketName()
{
    return QStringLiteral("vertex-browser-") + qEnvironmentVariable("USER", "user");
}

class Host : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString dataDir READ dataDir CONSTANT)
    Q_PROPERTY(QString cacheDir READ cacheDir CONSTANT)
    Q_PROPERTY(QString downloadsDir READ downloadsDir CONSTANT)
    Q_PROPERTY(QStringList startUrls READ startUrls CONSTANT)
    Q_PROPERTY(bool startPrivate READ startPrivate CONSTANT)
public:
    Host(QStringList urls, bool priv) : m_urls(urls), m_private(priv) {}
    QString dataDir() const { return dataHome(); }
    QString cacheDir() const { return cacheHome(); }
    QString downloadsDir() const { return QStandardPaths::writableLocation(QStandardPaths::DownloadLocation); }
    QStringList startUrls() const { return m_urls; }
    bool startPrivate() const { return m_private; }

    Q_INVOKABLE QString env(const QString &name) const { return qEnvironmentVariable(name.toUtf8().constData()); }

    // Runs the helper (browser.py ARGS...) with INPUT on stdin; `finished(id, output)` when done.
    Q_INVOKABLE int call(const QStringList &args, const QString &input)
    {
        const int id = ++m_next;
        auto *p = new QProcess(this);
        QString helper = qEnvironmentVariable("VERTEX_BROWSER_HELPER", "/usr/libexec/facet/browser.py");
        connect(p, &QProcess::finished, this, [this, p, id](int, QProcess::ExitStatus) {
            emit finished(id, QString::fromUtf8(p->readAllStandardOutput()));
            p->deleteLater();
        });
        connect(p, &QProcess::errorOccurred, this, [this, p, id](QProcess::ProcessError e) {
            if (e == QProcess::FailedToStart) {
                emit finished(id, QStringLiteral("{\"ok\":false,\"message\":\"The browser helper is missing.\"}"));
                p->deleteLater();
            }
        });
        p->start(helper, args);
        if (!input.isEmpty()) p->write(input.toUtf8());
        p->closeWriteChannel();
        return id;
    }

    // Cookies from Chrome (browser.py import), so websites stay signed in.
    Q_INVOKABLE int importCookies(QObject *profileObject, const QString &json)
    {
        auto *profile = qobject_cast<QQuickWebEngineProfile *>(profileObject);
        if (!profile) return 0;
        QWebEngineCookieStore *store = profile->cookieStore();
        const QJsonArray list = QJsonDocument::fromJson(json.toUtf8()).array();
        int n = 0;
        for (const QJsonValue &v : list) {
            const QJsonObject c = v.toObject();
            QNetworkCookie k(c["name"].toString().toUtf8(), c["value"].toString().toUtf8());
            QString domain = c["domain"].toString();
            k.setDomain(domain);
            k.setPath(c["path"].toString("/"));
            k.setSecure(c["secure"].toBool());
            k.setHttpOnly(c["httpOnly"].toBool());
            const qint64 exp = (qint64)c["expires"].toDouble();
            if (exp > 0) k.setExpirationDate(QDateTime::fromMSecsSinceEpoch(exp));
            switch (c["sameSite"].toInt(-1)) {
            case 0: k.setSameSitePolicy(QNetworkCookie::SameSite::None); break;
            case 1: k.setSameSitePolicy(QNetworkCookie::SameSite::Lax); break;
            case 2: k.setSameSitePolicy(QNetworkCookie::SameSite::Strict); break;
            default: break;
            }
            if (domain.startsWith('.')) domain.remove(0, 1);
            const QUrl origin(QString(k.isSecure() ? "https://" : "http://") + domain + k.path());
            store->setCookie(k, origin);
            ++n;
        }
        return n;
    }

    Q_INVOKABLE void clearCookies(QObject *profileObject)
    {
        if (auto *profile = qobject_cast<QQuickWebEngineProfile *>(profileObject))
            profile->cookieStore()->deleteAllCookies();
    }

    Q_INVOKABLE void copy(const QString &text) { QGuiApplication::clipboard()->setText(text); }
    Q_INVOKABLE QString paste() const { return QGuiApplication::clipboard()->text(); }
    Q_INVOKABLE QString randomToken() const
    {
        QString s;
        const char *abc = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
        for (int i = 0; i < 28; i++) s += QChar(abc[QRandomGenerator::system()->bounded(62)]);
        return s;
    }

    void deliver(const QStringList &urls, bool priv) { emit openRequested(urls, priv); }

signals:
    void finished(int id, const QString &output);
    void openRequested(const QStringList &urls, bool privateWindow);

private:
    QStringList m_urls;
    bool m_private = false;
    int m_next = 0;
};

int main(int argc, char **argv)
{
    // Middle-click autoscroll like Vertex's Chrome (1.7.2); smooth scrolling on.
    QByteArray flags = qgetenv("QTWEBENGINE_CHROMIUM_FLAGS");
    flags += " --enable-blink-features=MiddleClickAutoscroll --enable-smooth-scrolling";
    qputenv("QTWEBENGINE_CHROMIUM_FLAGS", flags.trimmed());

    QStringList urls;
    bool priv = false;
    for (int i = 1; i < argc; i++) {
        const QString a = QString::fromLocal8Bit(argv[i]);
        if (a == "--private" || a == "--incognito") priv = true;
        else if (a == "--new-window") continue;
        else if (!a.startsWith("--")) {
            QUrl u = QUrl::fromUserInput(a, QDir::currentPath(), QUrl::AssumeLocalFile);
            if (u.isValid()) urls << u.toString();
        }
    }

    // Already running? Hand over and leave.
    {
        QLocalSocket s;
        s.connectToServer(socketName());
        if (s.waitForConnected(300)) {
            QJsonObject msg{{"urls", QJsonArray::fromStringList(urls)}, {"private", priv}};
            s.write(QJsonDocument(msg).toJson(QJsonDocument::Compact) + "\n");
            s.waitForBytesWritten(1000);
            s.disconnectFromServer();
            return 0;
        }
    }

    QtWebEngineQuick::initialize();
    QGuiApplication app(argc, argv);
    QGuiApplication::setApplicationName("Vertex Browser");
    QGuiApplication::setOrganizationName("Vertex");
    QGuiApplication::setDesktopFileName("vertex-browser");
    QDir().mkpath(dataHome());

    Host host(urls, priv);
    QLocalServer::removeServer(socketName());
    QLocalServer server;
    server.setSocketOptions(QLocalServer::UserAccessOption);
    server.listen(socketName());
    QObject::connect(&server, &QLocalServer::newConnection, [&]() {
        while (QLocalSocket *c = server.nextPendingConnection()) {
            QObject::connect(c, &QLocalSocket::readyRead, c, [&host, c]() {
                if (!c->canReadLine()) return;
                const QJsonObject o = QJsonDocument::fromJson(c->readLine()).object();
                QStringList list;
                for (const QJsonValue &v : o["urls"].toArray()) list << v.toString();
                host.deliver(list, o["private"].toBool());
                c->disconnectFromServer();
            });
            QObject::connect(c, &QLocalSocket::disconnected, c, &QObject::deleteLater);
        }
    });

    QQmlApplicationEngine engine;
    engine.setOfflineStoragePath(dataHome());
    engine.rootContext()->setContextProperty("Host", &host);
    const QString qml = qEnvironmentVariable("VERTEX_BROWSER_QML", "/usr/share/vertex/browser/Browser.qml");
    engine.load(QUrl::fromLocalFile(qml));
    if (engine.rootObjects().isEmpty())
        return 1;
    return app.exec();
}

#include "main.moc"
