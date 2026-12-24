// Vertex Prism window frame for Qt apps on Niri (Vertex OS 3.0).
//
// The same frame as the KDE plugin (../vertex-prism/vertexprism.cpp): deep-navy
// title bar, the top corners cut to your corner style, a thin edge lit in
// your accent's two colours at the top left and at the bottom right, the app's icon and name on
// the left, and flat minimise / maximise / close buttons on the right.
// Maximised windows lose the cut.
//
// Niri has no "minimise": the minimise button asks Niri to move the window to
// Vertex's hidden workspace (never shown; the taskbar brings it back), see
// niri-windows.py.
#include <QtWaylandClient/private/qwaylandabstractdecoration_p.h>
#include <QtWaylandClient/private/qwaylanddecorationplugin_p.h>
#include <QtWaylandClient/private/qwaylandwindow_p.h>

#include <QCursor>
#include <QDate>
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

namespace Vertex
{
constexpr int TitleHeight = 44;
constexpr int Cut = 16;
constexpr int Side = 1;
constexpr int Grab = 6;           // invisible resize strip around the frame
constexpr int ButtonW = 44;
constexpr int ButtonH = 32;

static const QColor Ink(0x0c, 0x11, 0x26);
static const QColor InkInactive(0x08, 0x0b, 0x18);
static const QColor TextActive(0xee, 0xf2, 0xff);
static const QColor TextInactive(0x7c, 0x88, 0xa8);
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
        return {Cut, Cut};       // 5.0: the default
    if (s == QLatin1String("cut") || s == QLatin1String("notch"))
        return {Cut, 0};
    if (s == QLatin1String("mirror"))
        return {0, Cut};
    if (s == QLatin1String("gem"))
        return {11, 11};
    return {0, 0};
}
// 5.0: Halo: a line of light along the whole top of the window
static bool haloLook()
{
    const QString s = readWord(QStringLiteral("corner-style"));
    return s == QLatin1String("halo") || (s.isEmpty() && qEnvironmentVariable("VERTEX_ROUND_CORNERS") != QLatin1String("1"));
}
static Edge accentEdges()
{
    const QString state = stateDir();
    QString name = readWord(QStringLiteral("accent"));
    // 3.2.0: holiday themes (Christmas Dec 24-26, New Year Dec 30 - Jan 2)
    const QDate d = QDate::currentDate();
    QString season;
    if (d.month() == 12 && d.day() >= 24 && d.day() <= 26)
        season = QStringLiteral("christmas");
    else if ((d.month() == 12 && d.day() >= 30) || (d.month() == 1 && d.day() <= 2))
        season = QStringLiteral("newyear");
    if (QFile::exists(state + QStringLiteral("/facet/holidays-off")))
        season.clear();
    const QString preview = readWord(QStringLiteral("season-preview"));
    if (preview == QLatin1String("christmas") || preview == QLatin1String("newyear"))
        season = preview;
    if (!season.isEmpty())
        name = season;
    // (4.0: every accent in Theme.qml, its two light shades; tests/test_accent.py keeps them in step)
    static const QHash<QString, Edge> edges = {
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
        {QStringLiteral("christmas"), {QColor(0xff, 0xb4, 0xb7), QColor(0x8f, 0xe3, 0xb8)}},
        {QStringLiteral("newyear"), {QColor(0xfd, 0xe6, 0x8a), QColor(0xdd, 0xd6, 0xfe)}},
    };
    return edges.value(name, Edge{QColor(0x8f, 0xb0, 0xff), QColor(0xa4, 0x8d, 0xfb)});
}
static const QColor Bad(0xf8, 0x71, 0x71);

enum Btn { None = 0, Minimize, Maximize, Close };

class Decoration : public QWaylandAbstractDecoration
{
public:
    Decoration()
        : m_cuts(cornerCuts())
        , m_edge(accentEdges())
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
        const qreal c = maxed ? 0 : m_cuts.tl;
        const qreal cr = maxed ? 0 : m_cuts.tr;
        const qreal x0 = r.left(), y0 = r.top(), x1 = r.right() + 1, y1 = r.bottom() + 1;

        QPainter p(device);
        p.setRenderHint(QPainter::Antialiasing, true);
        p.setCompositionMode(QPainter::CompositionMode_Source);
        p.fillRect(QRectF(0, 0, device->width(), device->height()), Qt::transparent);
        p.setCompositionMode(QPainter::CompositionMode_SourceOver);

        QPolygonF outline;
        outline << QPointF(x0 + c, y0) << QPointF(x1 - cr, y0) << QPointF(x1, y0 + cr) << QPointF(x1, y1) << QPointF(x0, y1) << QPointF(x0, y0 + c);
        QPainterPath frame;
        frame.addPolygon(outline);
        frame.closeSubpath();
        p.fillPath(frame, active ? Ink : InkInactive);

        QLinearGradient sheen(0, y0, 0, y0 + TitleHeight);
        sheen.setColorAt(0, QColor(255, 255, 255, active ? 14 : 6));
        sheen.setColorAt(1, QColor(255, 255, 255, 0));
        QPolygonF tp;
        tp << QPointF(x0 + c, y0) << QPointF(x1 - cr, y0) << QPointF(x1, y0 + cr) << QPointF(x1, y0 + TitleHeight) << QPointF(x0, y0 + TitleHeight)
           << QPointF(x0, y0 + c);
        QPainterPath titlePath;
        titlePath.addPolygon(tp);
        titlePath.closeSubpath();
        p.fillPath(titlePath, sheen);

        // 4.0: the window in front has your accent glowing in from the left, like the
        // light on Vertex's own panels, and along the line under the title
        if (active) {
            QLinearGradient glow(x0, y0, x0 + qMin<qreal>(420, x1 - x0), y0 + TitleHeight);
            QColor g0 = m_edge.first, g1 = m_edge.second;
            g0.setAlphaF(0.13);
            g1.setAlphaF(0.0);
            glow.setColorAt(0, g0);
            glow.setColorAt(1, g1);
            p.fillPath(titlePath, glow);
        }
        p.setPen(QPen(QColor(255, 255, 255, 22), 1));
        p.drawLine(QPointF(x0 + 1, y0 + TitleHeight - 0.5), QPointF(x1 - 1, y0 + TitleHeight - 0.5));
        if (active) {
            QLinearGradient line(x0, 0, x1, 0);
            QColor l0 = m_edge.first, l1 = m_edge.second;
            l0.setAlphaF(0.55);
            l1.setAlphaF(0.0);
            line.setColorAt(0, l0);
            line.setColorAt(0.6, l1);
            p.setPen(QPen(QBrush(line), 1));
            p.drawLine(QPointF(x0 + 1, y0 + TitleHeight - 0.5), QPointF(x1 - 1, y0 + TitleHeight - 0.5));
        }

        if (!maxed) {
            p.setPen(QPen(QColor(255, 255, 255, active ? 30 : 18), 1));
            p.setBrush(Qt::NoBrush);
            QPolygonF edge = outline;
            edge << edge.first();
            p.drawPolyline(edge);
            const qreal h = y1 - y0, w = x1 - x0;
            if (haloLook()) {
                // up the left cut, along the top, dying away to the right; a soft light under it
                const QPolygonF top = QPolygonF() << QPointF(x0 + 0.5, y0 + c) << QPointF(x0 + c, y0 + 1)
                                                  << QPointF(x1 - cr, y0 + 1) << QPointF(x1 - 0.5, y0 + cr);
                const qreal k = active ? 1.0 : 0.35;
                const qreal pens[3][2] = {{9, 0.10}, {5, 0.20}, {2, 1.0}};
                for (const auto &pen : pens) {
                    QLinearGradient light(x0, 0, x1, 0);
                    QColor a = m_edge.first, z = m_edge.second;
                    a.setAlphaF(pen[1] * k);
                    z.setAlphaF(pen[1] * k * 0.9);
                    light.setColorAt(0, a);
                    light.setColorAt(0.55, z);
                    z.setAlphaF(pen[1] * k * 0.08);
                    light.setColorAt(1, z);
                    p.setPen(QPen(QBrush(light), pen[0]));
                    p.setClipPath(frame);
                    p.drawPolyline(top);
                }
                p.setClipping(false);
            } else {
            QColor b = m_edge.first;
            b.setAlphaF(active ? 0.65 : 0.25);
            p.setPen(QPen(b, 1.5));
            p.drawPolyline(QPolygonF() << QPointF(x0 + 0.5, y0 + c + h * 0.22) << QPointF(x0 + 0.5, y0 + c)
                                       << QPointF(x0 + c, y0 + 0.5) << QPointF(x0 + c + w * 0.18, y0 + 0.5));
            QColor v = m_edge.second;
            v.setAlphaF(active ? 0.65 : 0.25);
            p.setPen(QPen(v, 1.5));
            p.drawPolyline(QPolygonF() << QPointF(x1 - 0.5, y1 - h * 0.22) << QPointF(x1 - 0.5, y1 - 0.5)
                                       << QPointF(x1 - w * 0.18, y1 - 0.5));
            }
        }

        // buttons
        for (int t = Minimize; t <= Close; ++t)
            paintButton(p, Btn(t), active);

        // icon + title
        qreal tx = x0 + c + (maxed ? 16 : 10);
        const QIcon icon = window()->icon();
        if (!icon.isNull()) {
            const qreal is = 18;
            icon.paint(&p, QRectF(tx, y0 + (TitleHeight - is) / 2.0, is, is).toRect());
            tx += is + 10;
        }
        QFont f = QGuiApplication::font();
        f.setWeight(QFont::DemiBold);
        p.setFont(f);
        p.setPen(active ? TextActive : TextInactive);
        const qreal textRight = buttonRect(Minimize).left() - 12;
        const QRectF textRect(tx, y0, qMax<qreal>(0, textRight - tx), TitleHeight);
        p.drawText(textRect, Qt::AlignVCenter | Qt::AlignLeft | Qt::TextSingleLine,
                   QFontMetricsF(f).elidedText(window()->title(), Qt::ElideRight, textRect.width()));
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
    QRectF buttonRect(Btn t) const
    {
        const QRectF fr = frameRect();
        const qreal right = fr.right() + 1 - Side - 6 - (m_cuts.tr > 0 && !isMaximized() ? 6 : 0);     // clear of a cut corner
        const int idx = Close - t;    // Close is right-most
        return QRectF(right - (idx + 1) * ButtonW - idx * 2, fr.top() + (TitleHeight - ButtonH) / 2.0, ButtonW, ButtonH);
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
        if (hov || prs) {
            QColor bg = t == Close ? Bad : QColor(255, 255, 255);
            bg.setAlphaF(t == Close ? (prs ? 0.70 : 0.85) : (prs ? 0.14 : 0.08));
            const qreal c = 6;
            QPolygonF tile;
            tile << QPointF(g.left() + c, g.top()) << QPointF(g.right(), g.top()) << QPointF(g.right(), g.bottom() - c)
                 << QPointF(g.right() - c, g.bottom()) << QPointF(g.left(), g.bottom()) << QPointF(g.left(), g.top() + c);
            QPainterPath tp;
            tp.addPolygon(tile);
            tp.closeSubpath();
            p.fillPath(tp, bg);
        }
        QColor ink = active ? TextActive : TextInactive;
        if (t == Close && hov)
            ink = Qt::white;
        QPen pen(ink, 1.4);
        pen.setCapStyle(Qt::SquareCap);
        pen.setJoinStyle(Qt::MiterJoin);
        p.setPen(pen);
        p.setBrush(Qt::NoBrush);
        const QPointF c = g.center();
        const qreal s = 5;
        switch (t) {
        case Minimize:
            p.drawLine(QPointF(c.x() - s, c.y()), QPointF(c.x() + s, c.y()));
            break;
        case Maximize:
            if (isMaximized()) {
                p.drawRect(QRectF(c.x() - s, c.y() - s + 2.5, 2 * s - 2.5, 2 * s - 2.5));
                p.drawPolyline(QPolygonF() << QPointF(c.x() - s + 2.5, c.y() - s) << QPointF(c.x() + s, c.y() - s)
                                           << QPointF(c.x() + s, c.y() + s - 2.5));
            } else {
                p.drawRect(QRectF(c.x() - s, c.y() - s, 2 * s, 2 * s));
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
    }

    Corners m_cuts;
    QElapsedTimer m_looked;
    Edge m_edge;
    Btn m_hover = None;
    Btn m_pressed = None;
    QElapsedTimer m_lastClick;
};

} // namespace Vertex

class VertexDecorationPlugin : public QWaylandDecorationPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QWaylandDecorationFactoryInterface_iid FILE "vertex.json")
public:
    QWaylandAbstractDecoration *create(const QString &, const QStringList &) override
    {
        return new Vertex::Decoration();
    }
};

#include "vertexdeco.moc"
