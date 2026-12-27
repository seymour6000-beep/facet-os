// Alloy Prism window frame for Qt apps on Niri (Alloy OS 3.0).
//
// Alloy's own frame: the window's name on a dark slanted tab at the top left, with
// three slanted plates beside it (put away, fill the screen, close). There is no bar
// across the top: the rest of that strip is see-through, and still drags the window.
// A maximised window gets the metal all the way across.
//
// Niri has no "minimise": the minimise button asks Niri to move the window to
// Alloy's hidden workspace (never shown; the taskbar brings it back), see
// niri-windows.py.
#include <QtWaylandClient/private/qwaylandabstractdecoration_p.h>
#include <QtWaylandClient/private/qwaylanddecorationplugin_p.h>
#include <QtWaylandClient/private/qwaylandwindow_p.h>

#include <QCursor>
#include <QDir>
#include <QFile>
#include <QHash>
#include <QElapsedTimer>
#include <QEventPoint>
#include <QStyleHints>
#include <QFontMetricsF>
#include <QGuiApplication>
#include <QIcon>
#include <QLinearGradient>
#include <QPainter>
#include <QPainterPath>
#include <QPolygonF>
#include <QProcess>
#include <QWindow>

using namespace QtWaylandClient;

namespace Alloy
{
constexpr int TitleHeight = 44;
constexpr int Cut = 16;
constexpr int Side = 1;
constexpr int Grab = 6;           // invisible resize strip around the frame
constexpr int ButtonW = 46;       // from one plate to the next
constexpr int Slant = 24;         // how far the tab's end leans (the taskbar's angle)
constexpr int TabMax = 460;

// 3.1.0: the coloured edges follow Settings > Look & feel > Accent colour
// (~/.local/state/facet/accent), read when the window opens.
// 4.0: and again when it's painted, so open windows change colour with you.
struct Edge { QColor first, second; };
static QString stateDir()
{
    const QString state = qEnvironmentVariable("XDG_STATE_HOME");
    return state.isEmpty() ? QDir::homePath() + QStringLiteral("/.local/state") : state;
}
static QString readWord(const QString &file)
{
    QFile f(stateDir() + QStringLiteral("/facet/") + file);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.read(32)).trimmed() : QString();
}
// 4.0: how far the title bar's two corners are cut, for the corner styles that cut
// (Theme.qml: cut, notch, mirror, gem). Sharp has none; the rounded styles are
// rounded by Niri itself (niri-config).
struct Corners { int tl, tr; };
static Corners cornerCuts()
{
    const QString s = readWord(QStringLiteral("corner-style"));
    if (s == QLatin1String("halo") || (s.isEmpty() && qEnvironmentVariable("VERTEX_ROUND_CORNERS") != QLatin1String("1")))
        return {0, 0};       // Alloy: square, like machined metal
    if (s == QLatin1String("cut") || s == QLatin1String("notch"))
        return {Cut, 0};
    if (s == QLatin1String("mirror"))
        return {0, Cut};
    if (s == QLatin1String("gem"))
        return {11, 11};
    return {0, 0};
}
static Edge accentEdges()
{
    const QString name = readWord(QStringLiteral("accent"));
    // (4.0: every accent in Theme.qml, its two light shades; tests/test_accent.py keeps them in step)
    static const QHash<QString, Edge> edges = {
        {QStringLiteral("vertex"), {QColor(0x8f, 0xb0, 0xff), QColor(0xa4, 0x8d, 0xfb)}},
        {QStringLiteral("ocean"), {QColor(0x7d, 0xd3, 0xfc), QColor(0x93, 0xc5, 0xfd)}},
        {QStringLiteral("aurora"), {QColor(0x86, 0xef, 0xcb), QColor(0x5e, 0xea, 0xd4)}},
        {QStringLiteral("ember"), {QColor(0xfd, 0xba, 0x74), QColor(0xfc, 0xa5, 0xa5)}},
        {QStringLiteral("rose"), {QColor(0xf9, 0xa8, 0xd4), QColor(0xd8, 0xb4, 0xfe)}},
        {QStringLiteral("gold"), {QColor(0xfd, 0xe6, 0x8a), QColor(0xfd, 0xc5, 0x8a)}},
        {QStringLiteral("graphite"), {QColor(0xe2, 0xe8, 0xf0), QColor(0xcb, 0xd5, 0xe1)}},
        {QStringLiteral("sky"), {QColor(0x92, 0xdb, 0xfb), QColor(0xa9, 0xab, 0xf7)}},
        {QStringLiteral("lagoon"), {QColor(0x7e, 0xd8, 0xce), QColor(0x7a, 0xce, 0xf3)}},
        {QStringLiteral("mint"), {QColor(0x9b, 0xed, 0xb9), QColor(0x8c, 0xe7, 0xdc)}},
        {QStringLiteral("forest"), {QColor(0x85, 0xdf, 0xa6), QColor(0x7e, 0xb9, 0x94)}},
        {QStringLiteral("lime"), {QColor(0xcc, 0xf1, 0x90), QColor(0xaa, 0xcc, 0x7a)}},
        {QStringLiteral("citrus"), {QColor(0xfc, 0xe3, 0x7e), QColor(0xbb, 0xe3, 0x7f)}},
        {QStringLiteral("sunset"), {QColor(0xfd, 0xc3, 0x94), QColor(0xf5, 0x9a, 0xc7)}},
        {QStringLiteral("coral"), {QColor(0xfd, 0xb1, 0xbc), QColor(0xfc, 0xb2, 0x7f)}},
        {QStringLiteral("ruby"), {QColor(0xee, 0x83, 0x9a), QColor(0xca, 0x7d, 0x92)}},
        {QStringLiteral("crimson"), {QColor(0xf6, 0x98, 0x98), QColor(0xd8, 0x82, 0x82)}},
        {QStringLiteral("cherry"), {QColor(0xf9, 0x95, 0xa6), QColor(0xdc, 0x88, 0xe7)}},
        {QStringLiteral("magenta"), {QColor(0xea, 0x99, 0xf6), QColor(0xc4, 0x8f, 0xf3)}},
        {QStringLiteral("orchid"), {QColor(0xdc, 0xbb, 0xfd), QColor(0xf2, 0xb5, 0xfc)}},
        {QStringLiteral("lavender"), {QColor(0xcf, 0xbf, 0xfc), QColor(0xdf, 0xd6, 0xfe)}},
        {QStringLiteral("indigo"), {QColor(0xa9, 0xab, 0xf7), QColor(0x98, 0x92, 0xe2)}},
        {QStringLiteral("cobalt"), {QColor(0x87, 0xa9, 0xf4), QColor(0x83, 0x9e, 0xea)}},
        {QStringLiteral("arctic"), {QColor(0xab, 0xf2, 0xfc), QColor(0xce, 0xf8, 0xfd)}},
        {QStringLiteral("teal"), {QColor(0x7a, 0xc4, 0xbe), QColor(0x77, 0xc2, 0xd5)}},
        {QStringLiteral("jade"), {QColor(0x7c, 0xd8, 0xba), QColor(0x75, 0xb5, 0xa3)}},
        {QStringLiteral("copper"), {QColor(0xea, 0xb4, 0x76), QColor(0xd6, 0xa0, 0x78)}},
        {QStringLiteral("amber"), {QColor(0xfa, 0xca, 0x79), QColor(0xfd, 0xdc, 0x87)}},
        {QStringLiteral("bronze"), {QColor(0xdd, 0xbe, 0xa4), QColor(0xc0, 0xa4, 0x94)}},
        {QStringLiteral("sand"), {QColor(0xf2, 0xe0, 0xc7), QColor(0xe7, 0xcc, 0xb2)}},
        {QStringLiteral("peach"), {QColor(0xfe, 0xd9, 0xb3), QColor(0xfe, 0xcd, 0xd3)}},
        {QStringLiteral("bubblegum"), {QColor(0xfc, 0xcf, 0xe7), QColor(0xce, 0xd6, 0xfd)}},
        {QStringLiteral("neon"), {QColor(0x92, 0xff, 0xbe), QColor(0x73, 0xf1, 0xff)}},
        {QStringLiteral("cyber"), {QColor(0xff, 0x8a, 0xe8), QColor(0x73, 0xf7, 0xff)}},
        {QStringLiteral("volcano"), {QColor(0xff, 0x9d, 0x81), QColor(0xff, 0xd4, 0x84)}},
        {QStringLiteral("midnight"), {QColor(0x9e, 0xae, 0xea), QColor(0x83, 0x8a, 0xb5)}},
        {QStringLiteral("silver"), {QColor(0xe2, 0xe8, 0xee), QColor(0xc4, 0xcc, 0xd8)}},
        {QStringLiteral("candycane"), {QColor(0xf6, 0x86, 0x94), QColor(0xfb, 0xfc, 0xfd)}},
        {QStringLiteral("evergreen"), {QColor(0x84, 0xbf, 0xa5), QColor(0xe1, 0xcc, 0x9b)}},
        {QStringLiteral("holly"), {QColor(0x7f, 0xcc, 0x9b), QColor(0xec, 0x88, 0x88)}},
        {QStringLiteral("frost"), {QColor(0xce, 0xea, 0xff), QColor(0xee, 0xf8, 0xfe)}},
        {QStringLiteral("aqua"), {QColor(0x76, 0xe8, 0xe8), QColor(0x85, 0xe7, 0xf6)}},
        {QStringLiteral("seafoam"), {QColor(0xc0, 0xf0, 0xdd), QColor(0xaf, 0xe0, 0xea)}},
        {QStringLiteral("pistachio"), {QColor(0xd6, 0xea, 0xc9), QColor(0xb9, 0xd7, 0xbc)}},
        {QStringLiteral("olive"), {QColor(0xcc, 0xcf, 0x9a), QColor(0xae, 0xb6, 0x8c)}},
        {QStringLiteral("mustard"), {QColor(0xf0, 0xd5, 0x94), QColor(0xd4, 0xb9, 0x8a)}},
        {QStringLiteral("honey"), {QColor(0xff, 0xdd, 0x99), QColor(0xff, 0xbf, 0x94)}},
        {QStringLiteral("tangerine"), {QColor(0xff, 0xb6, 0x73), QColor(0xff, 0xd7, 0x74)}},
        {QStringLiteral("rust"), {QColor(0xdd, 0x9f, 0x8a), QColor(0xb7, 0x8c, 0x7d)}},
        {QStringLiteral("maple"), {QColor(0xe6, 0x90, 0x84), QColor(0xfa, 0xca, 0x79)}},
        {QStringLiteral("wine"), {QColor(0xc8, 0x82, 0x9b), QColor(0xa5, 0x7c, 0x90)}},
        {QStringLiteral("plum"), {QColor(0xc1, 0x99, 0xbc), QColor(0xa6, 0x8a, 0xbb)}},
        {QStringLiteral("grape"), {QColor(0xb7, 0x93, 0xf5), QColor(0xdc, 0x88, 0xe7)}},
        {QStringLiteral("flamingo"), {QColor(0xff, 0xb0, 0xc2), QColor(0xff, 0xc5, 0xb1)}},
        {QStringLiteral("cotton"), {QColor(0xff, 0xca, 0xe5), QColor(0xc1, 0xe2, 0xff)}},
        {QStringLiteral("denim"), {QColor(0x9e, 0xb7, 0xd1), QColor(0x8d, 0x9c, 0xaf)}},
        {QStringLiteral("steel"), {QColor(0xb8, 0xc4, 0xd2), QColor(0x9c, 0xa6, 0xb2)}},
    };
    return edges.value(name, Edge{QColor(0x8f, 0xc3, 0xcd), QColor(0x8f, 0xc3, 0xcd)});
}
// Alloy: the frame is the theme's metal: light on Alloy, Light and Cream, dark on the others
struct Metal { QColor ink, inkInactive, text, textInactive, line; bool light; };
static Metal metalNow()
{
    const QString t = readWord(QStringLiteral("theme"));
    const bool light = t.isEmpty() || t == QLatin1String("alloy") || t == QLatin1String("light") || t == QLatin1String("cream");
    if (light)
        return {QColor(0xe3, 0xe7, 0xea), QColor(0xee, 0xf1, 0xf3), QColor(0x1c, 0x23, 0x28), QColor(0x4f, 0x5c, 0x64), QColor(0x1c, 0x2b, 0x35, 48), true};
    return {QColor(0x26, 0x31, 0x38), QColor(0x1c, 0x23, 0x28), QColor(0xee, 0xf1, 0xf3), QColor(0x87, 0x94, 0x9b), QColor(255, 255, 255, 28), false};
}
static const QColor Bad(0xc8, 0x1e, 0x2b);

enum Btn { None = 0, Minimize, Maximize, Close };

class Decoration : public QWaylandAbstractDecoration
{
public:
    Decoration()
        : m_cuts(cornerCuts())
        , m_edge(accentEdges())
        , m_metal(metalNow())
    {
    }

    QMargins margins(MarginsType type = Full) const override
    {
        if (isMaximized())
            return type == ShadowsOnly ? QMargins() : QMargins(0, TitleHeight, 0, 0);
        const QMargins shadow(Grab, Grab, Grab, Grab);
        const QMargins frame(Side, TitleHeight, Side, Side);
        switch (type) {
        case ShadowsOnly:
            return shadow;
        case ShadowsExcluded:
            return frame;
        default:
            return shadow + frame;
        }
    }

protected:
    void paint(QPaintDevice *device) override
    {
        refreshLook();
        const bool maxed = isMaximized();
        const bool active = waylandWindow()->isActive();
        const QMargins sh = margins(ShadowsOnly);
        const QRectF r(sh.left(), sh.top(), device->width() / device->devicePixelRatioF() - sh.left() - sh.right(),
                       device->height() / device->devicePixelRatioF() - sh.top() - sh.bottom());
        const qreal x0 = r.left(), y0 = r.top(), x1 = r.right() + 1, y1 = r.bottom() + 1;
        const qreal yt = y0 + TitleHeight;

        QPainter p(device);
        p.setRenderHint(QPainter::Antialiasing, true);
        p.setCompositionMode(QPainter::CompositionMode_Source);
        p.fillRect(QRectF(0, 0, device->width(), device->height()), Qt::transparent);
        p.setCompositionMode(QPainter::CompositionMode_SourceOver);

        // what's under the app, and the strip across the top when it fills the screen
        p.fillRect(QRectF(x0, yt, x1 - x0, y1 - yt), m_metal.ink);
        if (maxed) {
            QLinearGradient strip(0, y0, 0, yt);
            strip.setColorAt(0, m_metal.light ? QColor(0xf1, 0xf4, 0xf5) : QColor(0x3a, 0x47, 0x4f));
            strip.setColorAt(1, m_metal.light ? QColor(0xcb, 0xd3, 0xd7) : QColor(0x23, 0x2d, 0x33));
            p.fillRect(QRectF(x0, y0, x1 - x0, TitleHeight), strip);
        }

        // the tab
        const qreal tabW = tabWidth();
        QLinearGradient dark(0, y0, 0, yt);
        dark.setColorAt(0, active ? QColor(0x36, 0x42, 0x4a) : QColor(0x5a, 0x66, 0x6e));
        dark.setColorAt(1, active ? QColor(0x16, 0x1c, 0x20) : QColor(0x46, 0x51, 0x58));
        p.fillPath(plate(x0, tabW, y0, true), dark);

        for (int t = Minimize; t <= Close; ++t)
            paintButton(p, Btn(t), active);

        // icon + name
        qreal tx = x0 + 16;
        const QIcon icon = window()->icon();
        if (!icon.isNull()) {
            const qreal is = 20;
            icon.paint(&p, QRectF(tx, y0 + (TitleHeight - is) / 2.0, is, is).toRect());
            tx += is + 11;
        }
        p.setFont(titleFont());
        p.setPen(active ? QColor(0xf4, 0xf6, 0xf7) : QColor(0xd5, 0xdc, 0xe0));
        const QRectF textRect(tx, y0, qMax<qreal>(0, x0 + tabW - Slant - 10 - tx), TitleHeight);
        p.drawText(textRect, Qt::AlignVCenter | Qt::AlignLeft | Qt::TextSingleLine,
                   QFontMetricsF(titleFont()).elidedText(window()->title(), Qt::ElideRight, textRect.width()));
    }

    bool handleMouse(QWaylandInputDevice *dev, const QPointF &local, const QPointF &, Qt::MouseButtons b,
                     Qt::KeyboardModifiers) override
    {
        const Btn over = buttonAt(local);
        if (over != m_hover) {
            m_hover = over;
            update();
        }
        const QRectF content = contentRect();
        const bool maxed = isMaximized();

        // resize strips (not when maximised)
        if (!maxed) {
            Qt::Edges e;
            const QRectF fr = frameRect();
            if (local.x() < fr.left() + 2) e |= Qt::LeftEdge;
            if (local.x() > fr.right() - 2) e |= Qt::RightEdge;
            if (local.y() < fr.top() + 2) e |= Qt::TopEdge;
            if (local.y() > fr.bottom() - 2) e |= Qt::BottomEdge;
            if (e) {
                waylandWindow()->applyCursor(dev, cursorFor(e));
                startResize(dev, e, b);
                return true;
            }
        }
        waylandWindow()->restoreMouseCursor(dev);

        if (local.y() >= content.top())
            return false;   // the app's own area

        if (over != None) {
            if (isLeftClicked(b)) {
                m_pressed = over;
            } else if (isLeftReleased(b) && m_pressed == over) {
                activate(over);
                m_pressed = None;
            }
            setMouseButtons(b);
            return true;
        }
        m_pressed = None;
        if (isLeftClicked(b)) {
            if (m_lastClick.isValid() && m_lastClick.elapsed() < QGuiApplication::styleHints()->mouseDoubleClickInterval()) {
                activate(Maximize);
                m_lastClick.invalidate();
            } else {
                m_lastClick.start();
                startMove(dev, b);
            }
        } else if (isRightClicked(b)) {
            showWindowMenu(dev);
        }
        setMouseButtons(b);
        return true;
    }

    bool handleTouch(QWaylandInputDevice *dev, const QPointF &local, const QPointF &, QEventPoint::State state,
                     Qt::KeyboardModifiers) override
    {
        if (local.y() >= contentRect().top())
            return false;
        const Btn over = buttonAt(local);
        if (state == QEventPoint::Released && over != None) {
            activate(over);
            return true;
        }
        if (state == QEventPoint::Pressed && over == None)
            startMove(dev, Qt::LeftButton);
        return true;
    }

private:
    bool isMaximized() const { return window()->windowStates() & (Qt::WindowMaximized | Qt::WindowFullScreen); }

    QRectF frameRect() const
    {
        const QMargins sh = margins(ShadowsOnly);
        const QSize s = waylandWindow()->surfaceSize();
        return QRectF(sh.left(), sh.top(), s.width() - sh.left() - sh.right(), s.height() - sh.top() - sh.bottom());
    }
    QRectF contentRect() const
    {
        const QMargins m = margins(Full);
        const QSize s = waylandWindow()->surfaceSize();
        return QRectF(m.left(), m.top(), s.width() - m.left() - m.right(), s.height() - m.top() - m.bottom());
    }
    static QFont titleFont()
    {
        QFont f(QStringLiteral("Barlow"));
        f.setPixelSize(17);
        f.setWeight(QFont::DemiBold);
        return f;
    }
    // as wide as the name needs, leaving room for the plates on a narrow window
    qreal tabWidth() const
    {
        const qreal want = 16 + (window()->icon().isNull() ? 0 : 31) + QFontMetricsF(titleFont()).horizontalAdvance(window()->title()) + 14 + Slant;
        const qreal room = frameRect().width() - 3 * ButtonW - Slant;
        return qMax<qreal>(60, qMin(qMin<qreal>(want, TabMax), room));
    }
    // a slanted plate `w` wide in all, from x at its foot; `flat` keeps its left side straight
    static QPainterPath plate(qreal x, qreal w, qreal y, bool flat)
    {
        QPolygonF q;
        q << QPointF(flat ? x : x + Slant, y) << QPointF(x + w, y) << QPointF(x + w - Slant, y + TitleHeight) << QPointF(x, y + TitleHeight);
        QPainterPath path;
        path.addPolygon(q);
        path.closeSubpath();
        return path;
    }
    // where a plate starts, at its foot
    qreal plateX(Btn t) const { return frameRect().left() + tabWidth() - Slant + 3 + (t - Minimize) * ButtonW; }
    QRectF buttonRect(Btn t) const
    {
        return QRectF(plateX(t) + Slant / 2.0, frameRect().top(), ButtonW, TitleHeight);
    }
    Btn buttonAt(const QPointF &pt) const
    {
        for (int t = Minimize; t <= Close; ++t)
            if (buttonRect(Btn(t)).contains(pt))
                return Btn(t);
        return None;
    }
    static QCursor cursorFor(Qt::Edges e)
    {
        if ((e & Qt::LeftEdge && e & Qt::TopEdge) || (e & Qt::RightEdge && e & Qt::BottomEdge))
            return Qt::SizeFDiagCursor;
        if ((e & Qt::RightEdge && e & Qt::TopEdge) || (e & Qt::LeftEdge && e & Qt::BottomEdge))
            return Qt::SizeBDiagCursor;
        if (e & (Qt::LeftEdge | Qt::RightEdge))
            return Qt::SizeHorCursor;
        return Qt::SizeVerCursor;
    }

    void activate(Btn t)
    {
        switch (t) {
        case Close:
            window()->close();
            break;
        case Maximize:
            window()->setWindowStates(window()->windowStates() ^ Qt::WindowMaximized);
            break;
        case Minimize:
            if (qEnvironmentVariable("VERTEX_COMPOSITOR") == QLatin1String("niri")) {
                // this window has focus (it was just clicked): hide it like the taskbar does
                QProcess::startDetached(QStringLiteral("niri"),
                                        {QStringLiteral("msg"), QStringLiteral("action"), QStringLiteral("move-window-to-workspace"),
                                         QStringLiteral("--focus"), QStringLiteral("false"), QStringLiteral("vertex-hidden")});
            } else {
                window()->setWindowState(Qt::WindowMinimized);
            }
            break;
        default:
            break;
        }
    }

    void paintButton(QPainter &p, Btn t, bool active)
    {
        const QRectF g = buttonRect(t);
        const bool hov = m_hover == t;
        const bool prs = m_pressed == t;
        p.save();
        QColor bg = m_metal.light ? QColor(0xdf, 0xe5, 0xe8) : QColor(0x3c, 0x4a, 0x52);
        if (hov)
            bg = t == Close ? QColor(0xa6, 0x3a, 0x2b) : m_metal.light ? QColor(0xf7, 0xf9, 0xfa) : QColor(0x56, 0x65, 0x6e);
        if (prs)
            bg = bg.darker(115);
        p.fillPath(plate(plateX(t), ButtonW + Slant - 3, g.top(), false), bg);
        QColor ink = active ? m_metal.text : m_metal.textInactive;
        if (t == Close && hov)
            ink = Qt::white;
        QPen pen(ink, 2.6);
        pen.setCapStyle(Qt::FlatCap);
        pen.setJoinStyle(Qt::MiterJoin);
        p.setPen(pen);
        p.setBrush(Qt::NoBrush);
        const QPointF c = g.center();
        const qreal s = 5;
        switch (t) {
        case Minimize:
            p.setPen(Qt::NoPen);
            p.setBrush(ink);
            p.drawPolygon(QPolygonF() << QPointF(c.x() - s, c.y() + 2) << QPointF(c.x() + s + 2, c.y() + 2) << QPointF(c.x() + s, c.y() + 6) << QPointF(c.x() - s, c.y() + 6));
            break;
        case Maximize:
            p.setPen(Qt::NoPen);
            p.setBrush(ink);
            if (isMaximized()) {      // a smaller sheet in front of another
                p.drawPolygon(QPolygonF() << QPointF(c.x() - s, c.y() - 1) << QPointF(c.x() + 2, c.y() - 1) << QPointF(c.x() + 2, c.y() + 3) << QPointF(c.x(), c.y() + 6) << QPointF(c.x() - s, c.y() + 6));
                p.drawPolygon(QPolygonF() << QPointF(c.x() - 1, c.y() - s) << QPointF(c.x() + s + 1, c.y() - s) << QPointF(c.x() + s + 1, c.y() + 2) << QPointF(c.x() + 4, c.y() + 2)
                                          << QPointF(c.x() + 4, c.y() - 3) << QPointF(c.x() - 1, c.y() - 3));
            } else {
                p.drawPolygon(QPolygonF() << QPointF(c.x() - s + 2, c.y() - s) << QPointF(c.x() + s + 1, c.y() - s) << QPointF(c.x() + s + 1, c.y() + 2) << QPointF(c.x() + s - 2, c.y() + 6)
                                          << QPointF(c.x() - s - 1, c.y() + 6) << QPointF(c.x() - s - 1, c.y() - s + 3));
            }
            break;
        case Close:
            p.drawLine(QPointF(c.x() - s, c.y() - s), QPointF(c.x() + s, c.y() + s));
            p.drawLine(QPointF(c.x() + s, c.y() - s), QPointF(c.x() - s, c.y() + s));
            break;
        default:
            break;
        }
        p.restore();
    }

    // Look & feel as it is now, looked up at most twice a second
    void refreshLook()
    {
        if (m_looked.isValid() && m_looked.elapsed() < 500)
            return;
        m_looked.start();
        m_cuts = cornerCuts();
        m_edge = accentEdges();
        m_metal = metalNow();
    }

    Corners m_cuts;
    QElapsedTimer m_looked;
    Edge m_edge;
    Metal m_metal;
    Btn m_hover = None;
    Btn m_pressed = None;
    QElapsedTimer m_lastClick;
};

} // namespace Alloy

class VertexDecorationPlugin : public QWaylandDecorationPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QWaylandDecorationFactoryInterface_iid FILE "vertex.json")
public:
    QWaylandAbstractDecoration *create(const QString &, const QStringList &) override
    {
        return new Alloy::Decoration();
    }
};

#include "vertexdeco.moc"
