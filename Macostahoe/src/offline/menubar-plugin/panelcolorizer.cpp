#include "panelcolorizer.h"

#include <QCryptographicHash>
#include <QImage>
#include <QPainterPath>
#include <QPixmap>
#include <QRect>
#include <QtMath>

PanelColorizer::PanelColorizer(QObject *parent)
    : QObject(parent)
{
}

void PanelColorizer::updatePanelMask(int index, QQuickItem *item, qreal topLeftRadius, qreal topRightRadius,
                                     qreal bottomRightRadius, qreal bottomLeftRadius, QPointF pos,
                                     int padding, bool visible)
{
    Q_UNUSED(padding);
    if (!visible || !item || item->width() <= 0 || item->height() <= 0) {
        if (m_regions.remove(index) > 0) {
            rebuildMask();
        }
        return;
    }

    const QRect rect(qRound(pos.x()), qRound(pos.y()), qRound(item->width()), qRound(item->height()));
    QRegion region;
    if (topLeftRadius <= 0.5 && topRightRadius <= 0.5 && bottomRightRadius <= 0.5 && bottomLeftRadius <= 0.5) {
        region = QRegion(rect);
    } else {
        QPainterPath path;
        const qreal x = rect.x();
        const qreal y = rect.y();
        const qreal w = rect.width();
        const qreal h = rect.height();
        const qreal maxR = qMin(w, h) / 2.0;
        const qreal tl = qBound(0.0, topLeftRadius, maxR);
        const qreal tr = qBound(0.0, topRightRadius, maxR);
        const qreal br = qBound(0.0, bottomRightRadius, maxR);
        const qreal bl = qBound(0.0, bottomLeftRadius, maxR);

        path.moveTo(x + tl, y);
        path.lineTo(x + w - tr, y);
        if (tr > 0.0) {
            path.arcTo(x + w - 2 * tr, y, 2 * tr, 2 * tr, 90, -90);
        }
        path.lineTo(x + w, y + h - br);
        if (br > 0.0) {
            path.arcTo(x + w - 2 * br, y + h - 2 * br, 2 * br, 2 * br, 0, -90);
        }
        path.lineTo(x + bl, y + h);
        if (bl > 0.0) {
            path.arcTo(x, y + h - 2 * bl, 2 * bl, 2 * bl, 270, -90);
        }
        path.lineTo(x, y + tl);
        if (tl > 0.0) {
            path.arcTo(x, y, 2 * tl, 2 * tl, 180, -90);
        }
        path.closeSubpath();
        region = QRegion(path.toFillPolygon().toPolygon());
    }

    if (m_regions.value(index) != region) {
        m_regions.insert(index, region);
        rebuildMask();
    }
}

void PanelColorizer::removeMaskRegion(int index)
{
    if (m_regions.remove(index) > 0) {
        rebuildMask();
    }
}

void PanelColorizer::popLastVisibleMaskRegion()
{
    if (!m_regions.isEmpty()) {
        m_regions.remove(m_regions.lastKey());
        rebuildMask();
    }
}

void PanelColorizer::rebuildMask()
{
    QRegion combined;
    for (const auto &reg : std::as_const(m_regions)) {
        combined += reg;
    }
    if (combined != m_mask) {
        m_mask = combined;
        Q_EMIT maskChanged();
    }
}

QString PanelColorizer::getIconHash(const QVariant &source) const
{
    if (!source.isValid()) {
        return {};
    }
    QImage img;
    if (source.canConvert<QPixmap>()) {
        img = source.value<QPixmap>().toImage();
    } else if (source.canConvert<QImage>()) {
        img = source.value<QImage>();
    }
    if (!img.isNull()) {
        const QImage converted = img.convertToFormat(QImage::Format_RGBA8888);
        return QString::fromLatin1(
            QCryptographicHash::hash(QByteArrayView(converted.constBits(), converted.sizeInBytes()), QCryptographicHash::Sha1).toHex());
    }
    const QString str = source.toString();
    if (str.isEmpty()) {
        return {};
    }
    return QString::fromLatin1(QCryptographicHash::hash(str.toUtf8(), QCryptographicHash::Sha1).toHex());
}
