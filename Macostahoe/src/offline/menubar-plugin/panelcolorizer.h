#pragma once

#include <QMap>
#include <QObject>
#include <QPointF>
#include <QQuickItem>
#include <QRegion>
#include <QVariant>
#include <qqmlregistration.h>

class PanelColorizer : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QRegion mask READ mask NOTIFY maskChanged)
    Q_PROPERTY(bool hasRegions READ hasRegions NOTIFY maskChanged)

public:
    explicit PanelColorizer(QObject *parent = nullptr);

    QRegion mask() const { return m_mask; }
    bool hasRegions() const { return !m_mask.isEmpty(); }

    Q_INVOKABLE void updatePanelMask(int index, QQuickItem *item, qreal topLeftRadius, qreal topRightRadius,
                                       qreal bottomRightRadius, qreal bottomLeftRadius, QPointF pos,
                                       int padding, bool visible);
    Q_INVOKABLE void removeMaskRegion(int index);
    Q_INVOKABLE void popLastVisibleMaskRegion();
    Q_INVOKABLE QString getIconHash(const QVariant &source) const;

Q_SIGNALS:
    void maskChanged();

private:
    void rebuildMask();

    QMap<int, QRegion> m_regions;
    QRegion m_mask;
};
