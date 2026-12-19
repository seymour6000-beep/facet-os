// Vertex Prism (2.0.2): Vertex 2 window frames for KDE apps.
//
// Matches the shell's Prism panels: deep-navy title bar, the top-left corner cut
// at the logo's angle, a thin edge lit blue at the top left and violet at the
// bottom right, the app's icon and name on the left and flat minimise /
// maximise / close buttons on the right. Maximised windows lose the cut.
// Settings > Look & feel > Corner style "Rounded" switches back to Breeze.

#include <KDecoration3/DecoratedWindow>
#include <KDecoration3/Decoration>
#include <KDecoration3/DecorationButton>
#include <KDecoration3/DecorationButtonGroup>
#include <KDecoration3/DecorationSettings>
#include <KDecoration3/DecorationShadow>
#include <KPluginFactory>

#include <QFontMetricsF>
#include <QIcon>
#include <QLinearGradient>
#include <QPainter>
#include <QPainterPath>
#include <QPolygonF>
#include <QRadialGradient>

#include <memory>

namespace Vertex
{

constexpr int TitleHeight = 44;
constexpr int Cut = 16;          // the top-left corner cut
constexpr int Side = 1;          // thin visible frame
constexpr int Grab = 6;          // invisible resize area outside the frame
constexpr int ButtonW = 44;
constexpr int ButtonH = 32;
constexpr int ShadowSize = 28;

static const QColor Ink(0x0f, 0x14, 0x26);
static const QColor InkInactive(0x0c, 0x10, 0x1d);
static const QColor TextActive(0xee, 0xf2, 0xff);
static const QColor TextInactive(0x7c, 0x88, 0xa8);
static const QColor Blue(0x8f, 0xb0, 0xff);
static const QColor Violet(0xa4, 0x8d, 0xfb);
static const QColor Bad(0xf8, 0x71, 0x71);

class Decoration;

class Button : public KDecoration3::DecorationButton
{
    Q_OBJECT
public:
    Button(KDecoration3::DecorationButtonType type, KDecoration3::Decoration *deco, QObject *parent = nullptr)
        : KDecoration3::DecorationButton(type, deco, parent)
    {
        setGeometry(QRectF(0, 0, ButtonW, ButtonH));
        connect(this, &KDecoration3::DecorationButton::hoveredChanged, this, [this] { update(); });
        connect(this, &KDecoration3::DecorationButton::pressedChanged, this, [this] { update(); });
    }

    void paint(QPainter *p, const QRectF &) override
    {
        if (!isVisible())
            return;
        const QRectF g = geometry();
        const bool active = decoration()->window()->isActive();
        p->save();
        p->setRenderHint(QPainter::Antialiasing, true);

        if (isHovered() || isPressed()) {
            QColor bg = type() == KDecoration3::DecorationButtonType::Close ? Bad : QColor(255, 255, 255);
            bg.setAlphaF(type() == KDecoration3::DecorationButtonType::Close ? (isPressed() ? 0.70 : 0.85)
                                                                          : (isPressed() ? 0.14 : 0.08));
            // small cut-corner tile, like the shell's buttons
            const qreal c = 6;
            QPolygonF tile;
            tile << QPointF(g.left() + c, g.top()) << QPointF(g.right(), g.top()) << QPointF(g.right(), g.bottom() - c)
                 << QPointF(g.right() - c, g.bottom()) << QPointF(g.left(), g.bottom()) << QPointF(g.left(), g.top() + c);
            QPainterPath tp;
            tp.addPolygon(tile);
            tp.closeSubpath();
            p->fillPath(tp, bg);
        }

        QColor ink = active ? TextActive : TextInactive;
        if (type() == KDecoration3::DecorationButtonType::Close && isHovered())
            ink = QColor(255, 255, 255);
        QPen pen(ink, 1.4);
        pen.setCapStyle(Qt::SquareCap);
        pen.setJoinStyle(Qt::MiterJoin);
        p->setPen(pen);
        p->setBrush(Qt::NoBrush);

        const QPointF c = g.center();
        const qreal s = 5;   // half the glyph size
        switch (type()) {
        case KDecoration3::DecorationButtonType::Minimize:
            p->drawLine(QPointF(c.x() - s, c.y()), QPointF(c.x() + s, c.y()));
            break;
        case KDecoration3::DecorationButtonType::Maximize:
            if (isChecked()) {   // restore: two squares
                p->drawRect(QRectF(c.x() - s, c.y() - s + 2.5, 2 * s - 2.5, 2 * s - 2.5));
                p->drawPolyline(QPolygonF() << QPointF(c.x() - s + 2.5, c.y() - s) << QPointF(c.x() + s, c.y() - s)
                                            << QPointF(c.x() + s, c.y() + s - 2.5));
            } else {
                p->drawRect(QRectF(c.x() - s, c.y() - s, 2 * s, 2 * s));
            }
            break;
        case KDecoration3::DecorationButtonType::Close:
            p->drawLine(QPointF(c.x() - s, c.y() - s), QPointF(c.x() + s, c.y() + s));
            p->drawLine(QPointF(c.x() + s, c.y() - s), QPointF(c.x() - s, c.y() + s));
            break;
        default:
            break;
        }
        p->restore();
    }
};

class Decoration : public KDecoration3::Decoration
{
    Q_OBJECT
public:
    explicit Decoration(QObject *parent = nullptr, const QVariantList &args = QVariantList())
        : KDecoration3::Decoration(parent, args)
    {
    }

    bool init() override
    {
        auto w = window();
        m_buttons = new KDecoration3::DecorationButtonGroup(
            KDecoration3::DecorationButtonGroup::Position::Right, this,
            [](KDecoration3::DecorationButtonType type, KDecoration3::Decoration *deco, QObject *parent) -> KDecoration3::DecorationButton * {
                switch (type) {
                case KDecoration3::DecorationButtonType::Minimize:
                case KDecoration3::DecorationButtonType::Maximize:
                case KDecoration3::DecorationButtonType::Close:
                    return new Button(type, deco, parent);
                default:
                    return nullptr;   // Vertex windows keep it simple: no help/menu/pin buttons
                }
            });
        m_buttons->setSpacing(2);

        auto relayout = [this] { updateLayout(); };
        auto repaint = [this] { update(); };
        connect(w, &KDecoration3::DecoratedWindow::widthChanged, this, relayout);
        connect(w, &KDecoration3::DecoratedWindow::heightChanged, this, relayout);
        connect(w, &KDecoration3::DecoratedWindow::maximizedChanged, this, relayout);
        connect(w, &KDecoration3::DecoratedWindow::activeChanged, this, repaint);
        connect(w, &KDecoration3::DecoratedWindow::captionChanged, this, repaint);
        connect(w, &KDecoration3::DecoratedWindow::iconChanged, this, repaint);

        makeShadow();
        updateLayout();
        return true;
    }

    void paint(QPainter *p, const QRectF &repaintArea) override
    {
        auto w = window();
        const QRectF r = rect();
        const bool maxed = w->isMaximized();
        const bool active = w->isActive();
        const qreal c = maxed ? 0 : Cut;
        const qreal x0 = maxed ? 0 : Grab;          // the visible frame sits inside the grab area
        const qreal y0 = 0;
        const qreal x1 = r.width() - (maxed ? 0 : Grab);
        const qreal y1 = r.height() - (maxed ? 0 : Grab);

        p->save();
        p->setRenderHint(QPainter::Antialiasing, true);

        QPolygonF outline;
        outline << QPointF(x0 + c, y0) << QPointF(x1, y0) << QPointF(x1, y1) << QPointF(x0, y1) << QPointF(x0, y0 + c);
        QPainterPath frame;
        frame.addPolygon(outline);
        frame.closeSubpath();
        p->fillPath(frame, active ? Ink : InkInactive);

        // soft sheen across the title bar
        QLinearGradient sheen(0, y0, 0, y0 + TitleHeight);
        sheen.setColorAt(0, QColor(255, 255, 255, active ? 14 : 6));
        sheen.setColorAt(1, QColor(255, 255, 255, 0));
        QPainterPath titlePath;
        QPolygonF tp;
        tp << QPointF(x0 + c, y0) << QPointF(x1, y0) << QPointF(x1, y0 + TitleHeight) << QPointF(x0, y0 + TitleHeight)
           << QPointF(x0, y0 + c);
        titlePath.addPolygon(tp);
        titlePath.closeSubpath();
        p->fillPath(titlePath, sheen);

        // hairline under the title bar
        p->setPen(QPen(QColor(255, 255, 255, 22), 1));
        p->drawLine(QPointF(x0 + 1, y0 + TitleHeight - 0.5), QPointF(x1 - 1, y0 + TitleHeight - 0.5));

        if (!maxed) {
            // the frame's edge, then the lit parts: blue around the cut, violet bottom right
            p->setPen(QPen(QColor(255, 255, 255, active ? 30 : 18), 1));
            p->setBrush(Qt::NoBrush);
            QPolygonF edge = outline;
            edge << edge.first();
            p->drawPolyline(edge.translated(0, 0));

            const qreal h = y1 - y0;
            const qreal wdt = x1 - x0;
            QColor b = Blue;
            b.setAlphaF(active ? 0.65 : 0.25);
            p->setPen(QPen(b, 1.5));
            p->drawPolyline(QPolygonF() << QPointF(x0 + 0.5, y0 + c + h * 0.22) << QPointF(x0 + 0.5, y0 + c)
                                        << QPointF(x0 + c, y0 + 0.5) << QPointF(x0 + c + wdt * 0.18, y0 + 0.5));
            QColor v = Violet;
            v.setAlphaF(active ? 0.65 : 0.25);
            p->setPen(QPen(v, 1.5));
            p->drawPolyline(QPolygonF() << QPointF(x1 - 0.5, y1 - h * 0.22) << QPointF(x1 - 0.5, y1 - 0.5)
                                        << QPointF(x1 - wdt * 0.18, y1 - 0.5));
        }

        // icon + caption on the left
        const qreal textLeft = x0 + c + (maxed ? 16 : 10);
        const qreal iconSize = 18;
        const QIcon icon = w->icon();
        qreal tx = textLeft;
        if (!icon.isNull()) {
            const QRectF ir(textLeft, y0 + (TitleHeight - iconSize) / 2.0, iconSize, iconSize);
            icon.paint(p, ir.toRect());
            tx = ir.right() + 10;
        }
        QFont f = settings()->font();
        f.setWeight(QFont::DemiBold);
        p->setFont(f);
        p->setPen(active ? TextActive : TextInactive);
        const qreal textRight = m_buttons->geometry().left() - 12;
        const QRectF textRect(tx, y0, qMax<qreal>(0, textRight - tx), TitleHeight);
        const QString cap = QFontMetricsF(f).elidedText(w->caption(), Qt::ElideRight, textRect.width());
        p->drawText(textRect, Qt::AlignVCenter | Qt::AlignLeft | Qt::TextSingleLine, cap);

        m_buttons->paint(p, repaintArea);
        p->restore();
    }

private:
    void updateLayout()
    {
        auto w = window();
        const bool maxed = w->isMaximized();
        const qreal side = maxed ? 0 : Side;
        const qreal grab = maxed ? 0 : Grab;
        // visible frame + an invisible grab strip outside it (left, right, bottom)
        setBorders(QMarginsF(side + grab, TitleHeight, side + grab, side + grab));
        setResizeOnlyBorders(QMarginsF(grab, 0, grab, grab));
        const qreal width = w->width() + 2 * (side + grab);
        setTitleBar(QRectF(grab, 0, width - 2 * grab, TitleHeight));
        const QRectF bg = m_buttons->geometry();
        m_buttons->setPos(QPointF(width - grab - side - 6 - bg.width(), (TitleHeight - ButtonH) / 2.0));
        update();
    }

    void makeShadow()
    {
        const int s = ShadowSize;
        QImage img(2 * s + 1, 2 * s + 1, QImage::Format_ARGB32_Premultiplied);
        img.fill(Qt::transparent);
        QPainter p(&img);
        p.setRenderHint(QPainter::Antialiasing, true);
        QRadialGradient g(QPointF(s + 0.5, s + 0.5), s);
        g.setColorAt(0.0, QColor(0, 0, 0, 120));
        g.setColorAt(0.45, QColor(0, 0, 0, 50));
        g.setColorAt(1.0, QColor(0, 0, 0, 0));
        p.fillRect(img.rect(), g);
        p.end();
        auto shadow = std::make_shared<KDecoration3::DecorationShadow>();
        shadow->setShadow(img);
        shadow->setPadding(QMarginsF(s - Grab, s - 6, s - Grab, s - Grab));
        shadow->setInnerShadowRect(QRectF(s, s, 1, 1));
        setShadow(shadow);
    }

    KDecoration3::DecorationButtonGroup *m_buttons = nullptr;
};

} // namespace Vertex

K_PLUGIN_FACTORY_WITH_JSON(VertexPrismFactory, "vertexprism.json", registerPlugin<Vertex::Decoration>();)

#include "vertexprism.moc"
