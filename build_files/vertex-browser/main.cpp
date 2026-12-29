// Alloy Browser host: starts Qt WebEngine (Chromium) and shows the browser's
// interface, which is plain QML in /usr/share/vertex/browser (same look as the
// rest of Alloy). Quickshell can't show web pages, so the browser gets this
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
#include <QLockFile>
#include <QMimeData>
#include <QNetworkCookie>
#include <QProcess>
#include <QRandomGenerator>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QStandardPaths>
#include <QUrl>
#include <QWebEngineCookieStore>
#include <QWebEngineUrlRequestInfo>
#include <QWebEngineUrlRequestInterceptor>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QSet>
#include <QThread>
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


// Ad blocker (2.2.3). Blocks requests to known ad and tracker domains before
// they leave the PC, for the pages you open (never the page itself). The list
// is built into Vertex OS (/usr/share/vertex/browser/adblock-domains.txt, from
// StevenBlack's hosts list, refreshed with every image build). You can switch
// it off everywhere, or just for one site, from the shield on the toolbar.
class AdBlock : public QWebEngineUrlRequestInterceptor
{
    Q_OBJECT
public:
    explicit AdBlock(QObject *parent = nullptr) : QWebEngineUrlRequestInterceptor(parent)
    {
        QFile f(qEnvironmentVariable("VERTEX_ADBLOCK_LIST", "/usr/share/vertex/browser/adblock-domains.txt"));
        if (f.open(QIODevice::ReadOnly | QIODevice::Text)) {
            while (!f.atEnd()) {
                const QByteArray line = f.readLine().trimmed();
                if (line.isEmpty() || line.startsWith('#')) continue;
                m_domains.insert(QString::fromLatin1(line).toLower());
            }
        }
    }
    int size() const { return m_domains.size(); }
    bool enabled = true;
    QSet<QString> allowed;          // sites where you switched it off
    QHash<QString, int> counts;     // site -> requests blocked since the browser opened

    static QString site(const QUrl &u) {
        QString h = u.host().toLower();
        if (h.startsWith("www.")) h = h.mid(4);
        return h;
    }
    bool listed(QString host) const {
        // the host itself or any parent domain (ads.example.com -> example.com)
        while (true) {
            if (m_domains.contains(host)) return true;
            const int dot = host.indexOf('.');
            if (dot < 0 || host.indexOf('.', dot + 1) < 0) return false;
            host = host.mid(dot + 1);
        }
    }

    // 3.9.2: Google's sign-in page turns away browsers built on QtWebEngine
    // ("This browser or app may not be secure"), even with Chrome's name. For
    // accounts.google.com only, Alloy Browser introduces itself as Firefox, which
    // Google lets sign in (the same fix qutebrowser and Falkon use).
    static bool googleSignIn(const QUrl &u) { return u.host().toLower() == QLatin1String("accounts.google.com"); }
    static QByteArray signInAgent()
    {
        return QByteArrayLiteral("Mozilla/5.0 (X11; Linux x86_64; rv:146.0) Gecko/20100101 Firefox/146.0");
    }

    void interceptRequest(QWebEngineUrlRequestInfo &info) override
    {
        if (googleSignIn(info.requestUrl()))
            info.setHttpHeader(QByteArrayLiteral("User-Agent"), signInAgent());
        if (!enabled) return;
        if (info.resourceType() == QWebEngineUrlRequestInfo::ResourceTypeMainFrame) return;   // never the page you asked for
        const QString first = site(info.firstPartyUrl());
        if (first.isEmpty() || allowed.contains(first)) return;
        const QString host = info.requestUrl().host().toLower();
        if (host.isEmpty() || host == first || host.endsWith("." + first)) return;           // the site's own files
        if (!listed(host)) return;
        info.block(true);
        const int n = ++counts[first];
        emit blocked(first, n);
    }

signals:
    void blocked(const QString &site, int count);

private:
    QSet<QString> m_domains;
};

class Host : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString dataDir READ dataDir CONSTANT)
    Q_PROPERTY(QString cacheDir READ cacheDir CONSTANT)
    Q_PROPERTY(QString downloadsDir READ downloadsDir CONSTANT)
    Q_PROPERTY(QStringList startUrls READ startUrls CONSTANT)
    Q_PROPERTY(bool startPrivate READ startPrivate CONSTANT)
public:
    Host(QStringList urls, bool priv) : m_urls(urls), m_private(priv)
    {
        connect(&m_adblock, &AdBlock::blocked, this, &Host::adBlocked);
    }
    QString dataDir() const { return dataHome(); }
    QString cacheDir() const { return cacheHome(); }
    QString downloadsDir() const { return QStandardPaths::writableLocation(QStandardPaths::DownloadLocation); }
    QStringList startUrls() const { return m_urls; }
    bool startPrivate() const { return m_private; }

    // ---- ad blocker (2.2.3)
    Q_INVOKABLE void adblockAttach(QObject *profileObject)
    {
        if (auto *profile = qobject_cast<QQuickWebEngineProfile *>(profileObject))
            profile->setUrlRequestInterceptor(&m_adblock);
    }
    Q_INVOKABLE void adblockSetEnabled(bool on) { m_adblock.enabled = on; }
    Q_INVOKABLE bool adblockEnabled() const { return m_adblock.enabled; }
    Q_INVOKABLE void adblockSetAllowed(const QStringList &sites) { m_adblock.allowed = QSet<QString>(sites.begin(), sites.end()); }
    Q_INVOKABLE int adblockCount(const QString &url) const { return m_adblock.counts.value(AdBlock::site(QUrl(url)), 0); }
    Q_INVOKABLE QString adblockSite(const QString &url) const { return AdBlock::site(QUrl(url)); }
    Q_INVOKABLE int adblockListSize() const { return m_adblock.size(); }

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
            // no dot: only for that exact host, which is how a cookie without a domain
            // works (and "__Host-" ones, like GitHub's sign-in, aren't accepted with one)
            if (domain.startsWith('.')) k.setDomain(domain);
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

    // FOLDER/NAME, or "NAME (2)" and so on when that's taken
    Q_INVOKABLE QString freePath(const QString &folder, const QString &name) const
    {
        const QFileInfo f(name);
        const QString ext = f.suffix().isEmpty() ? QString() : "." + f.suffix();
        QString path = folder + "/" + name;
        for (int n = 2; QFileInfo::exists(path); n++)
            path = folder + "/" + f.completeBaseName() + QStringLiteral(" (%1)").arg(n) + ext;
        return path;
    }

    Q_INVOKABLE void copy(const QString &text) { QGuiApplication::clipboard()->setText(text); }
    // A password: marked the way password managers do, so clipboard lists (Super+V) don't keep it
    Q_INVOKABLE void copySecret(const QString &text)
    {
        auto *d = new QMimeData;
        d->setText(text);
        d->setData(QStringLiteral("x-kde-passwordManagerHint"), QByteArrayLiteral("secret"));
        QGuiApplication::clipboard()->setMimeData(d);
    }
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
    void adBlocked(const QString &site, int count);
    void finished(int id, const QString &output);
    void openRequested(const QStringList &urls, bool privateWindow);

private:
    AdBlock m_adblock;
    QStringList m_urls;
    bool m_private = false;
    int m_next = 0;
};

int main(int argc, char **argv)
{
    // Middle-click autoscroll like Alloy's Chrome (1.7.2); smooth scrolling on.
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
            if (u.isValid()) urls << u.toString(QUrl::FullyEncoded);
        }
    }

    // Already running? Hand over and leave. The lock covers the second or so between
    // starting and listening: two quick clicks would otherwise start two browsers on
    // the same data.
    QDir().mkpath(dataHome());
    QLockFile lock(dataHome() + "/running.lock");
    lock.setStaleLockTime(0);
    for (int tries = 0; tries < 50; tries++) {
        QLocalSocket s;
        s.connectToServer(socketName());
        if (s.waitForConnected(300)) {
            QJsonObject msg{{"urls", QJsonArray::fromStringList(urls)}, {"private", priv}};
            s.write(QJsonDocument(msg).toJson(QJsonDocument::Compact) + "\n");
            s.waitForBytesWritten(1000);
            s.disconnectFromServer();
            return 0;
        }
        if (lock.tryLock(0) || lock.error() != QLockFile::LockFailedError) break;
        QThread::msleep(200);
    }

    QtWebEngineQuick::initialize();
    QGuiApplication app(argc, argv);
    // These two decide where your browsing data is kept: they stay as they were in Vertex, so
    // nothing is lost when a PC moves to Alloy.
    QGuiApplication::setApplicationName("Vertex Browser");
    QGuiApplication::setApplicationDisplayName("Alloy Browser");
    QGuiApplication::setOrganizationName("Vertex");
    QGuiApplication::setDesktopFileName("vertex-browser");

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
