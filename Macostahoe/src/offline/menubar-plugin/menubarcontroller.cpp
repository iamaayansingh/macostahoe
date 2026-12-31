#include "menubarcontroller.h"

#include <KConfigGroup>
#include <KSharedConfig>
#include <KWindowEffects>

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDateTime>
#include <QDir>
#include <QEvent>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImage>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegion>
#include <QSaveFile>
#include <QScreen>
#include <QStandardPaths>
#include <QUrl>
#include <QtMath>

#include <cmath>
#include <limits>

namespace {
constexpr double kWcagMidpoint = 0.17912878;
constexpr double kHysteresisHigh = 0.195;
constexpr double kHysteresisLow = 0.165;

QString configDir()
{
    return QStandardPaths::writableLocation(QStandardPaths::ConfigLocation);
}

QString stateDir()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericStateLocation)
        + QStringLiteral("/mac-tahoe-liquid-kde");
}

QString watchedFilesStamp()
{
    const QString cfg = configDir();
    const QString st = stateDir();
    const QString paths[] = {
        cfg + QStringLiteral("/mac-tahoe-menubar.json"),
        cfg + QStringLiteral("/kwinrc"),
        cfg + QStringLiteral("/kdeglobals"),
        cfg + QStringLiteral("/plasma-org.kde.plasma.desktop-appletsrc"),
        st + QStringLiteral("/appearance.json"),
        st + QStringLiteral("/personalization.json"),
        st + QStringLiteral("/wallpapers.json"),
    };
    QString stamp;
    for (const QString &p : paths) {
        const QFileInfo fi(p);
        stamp += QStringLiteral("|%1:%2").arg(
            fi.exists() ? fi.lastModified().toMSecsSinceEpoch() : -1).arg(fi.size());
    }
    return stamp;
}

// Match acrylic-glass/roundedblurshape.h integerRoundedRegion() so KWin hits
// its O(1) exact-region fast path instead of running 6-pass QPainter curve fitting.
QRegion integerRoundedDockRegion(const QRect &bounds)
{
    const int minDim = qMin(bounds.width(), bounds.height());
    if (bounds.isEmpty() || minDim < 8) {
        return bounds.isEmpty() ? QRegion() : QRegion(bounds);
    }
    const int radius = qBound(4, 21, minDim / 2);
    QRegion region(bounds.adjusted(radius, 0, -radius, 0));
    region += QRegion(bounds.adjusted(0, radius, 0, -radius));
    for (int x : {bounds.x(), bounds.x() + bounds.width() - 2 * radius}) {
        for (int y : {bounds.y(), bounds.y() + bounds.height() - 2 * radius}) {
            region += QRegion(QRect(x, y, 2 * radius, 2 * radius), QRegion::Ellipse);
        }
    }
    return region;
}

QJsonObject readJsonFile(const QString &path)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        return {};
    }
    return QJsonDocument::fromJson(file.readAll()).object();
}

QJsonObject panelMaterialPreset(const QString &profile)
{
    if (profile == QStringLiteral("translucent-tinted")) {
        return QJsonObject{
            {QStringLiteral("BlurDecorations"), true},
            {QStringLiteral("BlurStrength"), 15.0},
            {QStringLiteral("SurfaceBlur"), 1.0},
            {QStringLiteral("Brightness"), 1.0},
            {QStringLiteral("Contrast"), 1.0},
            {QStringLiteral("Saturation"), 1.33},
            {QStringLiteral("HighlightStrength"), 0.08},
            {QStringLiteral("HighlightWidth"), 3.5},
            {QStringLiteral("MagnifyGlassStrength"), 0.015},
            {QStringLiteral("RefractionWidth"), 20.0},
            {QStringLiteral("RgbDriftStrength"), 1.5},
            {QStringLiteral("NoiseStrength"), 4},
            {QStringLiteral("DarkGradientOverlay"), false},
            {QStringLiteral("GradientTopOpacity"), 0.0},
            {QStringLiteral("GradientCenterOpacity"), 0.0},
            {QStringLiteral("GradientBottomOpacity"), 0.0},
            {QStringLiteral("SurfaceTransparencyLight"), 99.0},
            {QStringLiteral("SurfaceTransparencyDark"), 99.0},
        };
    }
    if (profile == QStringLiteral("translucent-clear")) {
        return QJsonObject{
            {QStringLiteral("BlurDecorations"), true},
            {QStringLiteral("BlurStrength"), 10.0},
            {QStringLiteral("SurfaceBlur"), 1.0},
            {QStringLiteral("Brightness"), 1.0},
            {QStringLiteral("Contrast"), 1.0},
            {QStringLiteral("Saturation"), 1.25},
            {QStringLiteral("HighlightStrength"), 0.04},
            {QStringLiteral("HighlightWidth"), 3.5},
            {QStringLiteral("MagnifyGlassStrength"), 0.008},
            {QStringLiteral("RefractionWidth"), 16.0},
            {QStringLiteral("RgbDriftStrength"), 0.8},
            {QStringLiteral("NoiseStrength"), 0},
            {QStringLiteral("DarkGradientOverlay"), false},
            {QStringLiteral("GradientTopOpacity"), 0.0},
            {QStringLiteral("GradientCenterOpacity"), 0.0},
            {QStringLiteral("GradientBottomOpacity"), 0.0},
            {QStringLiteral("SurfaceTransparencyLight"), 99.0},
            {QStringLiteral("SurfaceTransparencyDark"), 99.0},
        };
    }
    // "passthrough": pixel-exact unmodified transparent bar while keeping controlBackdrop active
    return QJsonObject{
        {QStringLiteral("BlurDecorations"), true},
        {QStringLiteral("BlurStrength"), 0.0},
        {QStringLiteral("SurfaceBlur"), 0.0},
        {QStringLiteral("Brightness"), 1.0},
        {QStringLiteral("Contrast"), 1.0},
        {QStringLiteral("Saturation"), 1.0},
        {QStringLiteral("HighlightStrength"), 0.0},
        {QStringLiteral("HighlightWidth"), 0.0},
        {QStringLiteral("MagnifyGlassStrength"), 0.0},
        {QStringLiteral("RefractionWidth"), 0.0},
        {QStringLiteral("RgbDriftStrength"), 0.0},
        {QStringLiteral("NoiseStrength"), 0},
        {QStringLiteral("DarkGradientOverlay"), false},
        {QStringLiteral("GradientTopOpacity"), 0.0},
        {QStringLiteral("GradientCenterOpacity"), 0.0},
        {QStringLiteral("GradientBottomOpacity"), 0.0},
        {QStringLiteral("SurfaceTransparencyLight"), 100.0},
        {QStringLiteral("SurfaceTransparencyDark"), 100.0},
    };
}

QJsonObject dockMaterialPreset(const QString &style)
{
    if (style == QStringLiteral("transparent")) {
        return panelMaterialPreset(QStringLiteral("passthrough"));
    }
    if (style == QStringLiteral("frosted")) {
        return QJsonObject{
            {QStringLiteral("BlurDecorations"), true},
            {QStringLiteral("BlurStrength"), 4.73},
            {QStringLiteral("SurfaceBlur"), 1.0},
            {QStringLiteral("Brightness"), 0.99},
            {QStringLiteral("Contrast"), 1.0},
            {QStringLiteral("Saturation"), 1.12},
            {QStringLiteral("HighlightStrength"), 0.10},
            {QStringLiteral("HighlightWidth"), 4.0},
            {QStringLiteral("EdgeLensDepth"), 55},
            {QStringLiteral("MagnifyGlassStrength"), 0.08},
            {QStringLiteral("RefractionWidth"), 14.0},
            {QStringLiteral("RgbDriftStrength"), 1.2},
            {QStringLiteral("NoiseStrength"), 0},
            {QStringLiteral("DarkGradientOverlay"), false},
            {QStringLiteral("GradientTopOpacity"), 0.0},
            {QStringLiteral("GradientCenterOpacity"), 0.0},
            {QStringLiteral("GradientBottomOpacity"), 0.0},
            {QStringLiteral("SurfaceTransparencyLight"), 94.0},
            {QStringLiteral("SurfaceTransparencyDark"), 96.5},
        };
    }
    // "liquid": crystal-clear light-bending glass (crisp center + strong curved edge refraction + prism drift + rim highlight)
    return QJsonObject{
        {QStringLiteral("BlurDecorations"), true},
        {QStringLiteral("BlurStrength"), 0.45},
        {QStringLiteral("SurfaceBlur"), 0.0},
        {QStringLiteral("Brightness"), 1.0},
        {QStringLiteral("Contrast"), 1.02},
        {QStringLiteral("Saturation"), 1.18},
        {QStringLiteral("HighlightStrength"), 0.18},
        {QStringLiteral("HighlightWidth"), 3.2},
        {QStringLiteral("EdgeLensDepth"), 55},
        {QStringLiteral("MagnifyGlassStrength"), 0.195},
        {QStringLiteral("RefractionWidth"), 26.0},
        {QStringLiteral("RgbDriftStrength"), 3.2},
        {QStringLiteral("NoiseStrength"), 0},
        {QStringLiteral("DarkGradientOverlay"), false},
        {QStringLiteral("GradientTopOpacity"), 0.0},
        {QStringLiteral("GradientCenterOpacity"), 0.0},
        {QStringLiteral("GradientBottomOpacity"), 0.0},
        {QStringLiteral("SurfaceTransparencyLight"), 98.5},
        {QStringLiteral("SurfaceTransparencyDark"), 99.0},
    };
}
} // namespace

MenuBarController::MenuBarController(QObject *parent)
    : QObject(parent)
{
    m_reloadDebounce.setSingleShot(true);
    m_reloadDebounce.setInterval(40);
    connect(&m_reloadDebounce, &QTimer::timeout, this, &MenuBarController::reloadAll);

    m_windowRefreshTimer.setSingleShot(true);
    m_windowRefreshTimer.setInterval(80);
    connect(&m_windowRefreshTimer, &QTimer::timeout, this, [this] {
        if (m_panelWindow && m_panelWindow->isVisible()) {
            applyWindowBlur();
            m_panelWindow->requestUpdate();
        }
    });

    m_scheduleTimer.setInterval(30000);
    connect(&m_scheduleTimer, &QTimer::timeout, this, [this] {
        if (m_appearancePref == QStringLiteral("auto")) {
            loadNightLightState();
            recompute();
        }
    });
    m_scheduleTimer.start();

    m_thicknessTimer.setSingleShot(true);
    m_thicknessTimer.setInterval(40);
    connect(&m_thicknessTimer, &QTimer::timeout, this, [this] {
        if (m_desiredPanelThickness < 44 || !m_dockWindow) {
            return;
        }
        const QVariant curVar = m_dockWindow->property("thickness");
        if (curVar.isValid()) {
            if (curVar.toInt() != m_desiredPanelThickness) {
                m_dockWindow->setProperty("thickness", m_desiredPanelThickness);
            }
            return;
        }
        const QString script = QStringLiteral(
            "for (var p of panels()) {"
            "  for (var w of p.widgets()) {"
            "    if (w.type === 'org.kde.mac.tahoe.liquid.icontasks') {"
            "      if (Math.round(p.height) !== %1) p.height = %1;"
            "      break;"
            "    }"
            "  }"
            "}").arg(m_desiredPanelThickness);
        QDBusMessage msg = QDBusMessage::createMethodCall(
            QStringLiteral("org.kde.plasmashell"),
            QStringLiteral("/PlasmaShell"),
            QStringLiteral("org.kde.PlasmaShell"),
            QStringLiteral("evaluateScript"));
        msg << script;
        QDBusConnection::sessionBus().asyncCall(msg);
    });

    m_dockMaskSyncTimer.setSingleShot(true);
    m_dockMaskSyncTimer.setInterval(50);
    connect(&m_dockMaskSyncTimer, &QTimer::timeout, this, [this] {
        m_lastDockBlurRegion = QRegion();
        syncDockGlassMask();
    });

    QDir().mkpath(stateDir());
    m_watcher.addPath(configDir());
    m_watcher.addPath(stateDir());
    const QString kwinrcPath = configDir() + QStringLiteral("/kwinrc");
    if (QFileInfo::exists(kwinrcPath)) {
        m_watcher.addPath(kwinrcPath);
    }
    m_lastWatchedStamp = watchedFilesStamp();
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &MenuBarController::onWatchedPathChanged);
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, &MenuBarController::onWatchedPathChanged);

    auto bus = QDBusConnection::sessionBus();
    bus.connect(QStringLiteral("org.kde.KWin"),
                QStringLiteral("/org/kde/MacTahoe/Glass"),
                QStringLiteral("org.kde.MacTahoe.Glass"),
                QStringLiteral("controlBackdrop"),
                this,
                SLOT(onControlBackdrop(int, QRect, QRect, QByteArray, QString)));

    bus.connect(QStringLiteral("org.kde.KWin"),
                QStringLiteral("/org/kde/KWin/NightLight"),
                QStringLiteral("org.freedesktop.DBus.Properties"),
                QStringLiteral("PropertiesChanged"),
                this,
                SLOT(onNightLightPropertiesChanged(QString, QVariantMap, QStringList)));

    bus.connect(QString(),
                QStringLiteral("/org/kde/MacTahoe/Glass"),
                QStringLiteral("org.kde.MacTahoe.Glass"),
                QStringLiteral("changed"),
                this,
                SLOT(scheduleReload()));

    bus.connect(QString(),
                QStringLiteral("/org/kde/MacTahoe/MenuBar"),
                QStringLiteral("org.kde.MacTahoe.MenuBar"),
                QStringLiteral("reconfigure"),
                this,
                SLOT(scheduleReload()));

    bus.connect(QStringLiteral("org.freedesktop.portal.Desktop"),
                QStringLiteral("/org/freedesktop/portal/desktop"),
                QStringLiteral("org.freedesktop.portal.Settings"),
                QStringLiteral("SettingChanged"),
                this,
                SLOT(scheduleReload()));

    reloadAll();
}

double MenuBarController::linearLuminance(const QColor &c)
{
    const auto lin = [](double v) {
        return v <= 0.04045 ? v / 12.92 : std::pow((v + 0.055) / 1.055, 2.4);
    };
    return 0.2126 * lin(c.redF()) + 0.7152 * lin(c.greenF()) + 0.0722 * lin(c.blueF());
}

QColor MenuBarController::blendColor(const QColor &a, const QColor &b, double t)
{
    const double u = qBound(0.0, t, 1.0);
    return QColor::fromRgbF(
        a.redF() * (1.0 - u) + b.redF() * u,
        a.greenF() * (1.0 - u) + b.greenF() * u,
        a.blueF() * (1.0 - u) + b.blueF() * u,
        a.alphaF() * (1.0 - u) + b.alphaF() * u);
}

void MenuBarController::registerPanelWindow(QQuickWindow *window)
{
    if (m_panelWindow == window) {
        return;
    }
    if (m_panelWindow) {
        disconnect(m_panelWindow, nullptr, this, nullptr);
    }
    m_panelWindow = window;
    if (m_panelWindow) {
        connect(m_panelWindow, &QWindow::widthChanged, this, &MenuBarController::applyWindowBlur);
        connect(m_panelWindow, &QWindow::heightChanged, this, &MenuBarController::applyWindowBlur);
        connect(m_panelWindow, &QWindow::visibleChanged, this, &MenuBarController::applyWindowBlur);
        applyWindowBlur();
        m_windowRefreshTimer.start();
    }
}

void MenuBarController::registerDockWindow(QQuickWindow *window)
{
    if (m_dockWindow == window) {
        return;
    }
    if (m_dockWindow) {
        m_dockWindow->removeEventFilter(this);
        disconnect(m_dockWindow, nullptr, this, nullptr);
    }
    m_dockWindow = window;
    m_lastDockBlurRegion = QRegion();
    m_lastDockInputMask = QRegion();
    if (m_dockWindow) {
        m_dockWindow->installEventFilter(this);
        connect(m_dockWindow, &QWindow::widthChanged, this, &MenuBarController::applyDockBlur);
        connect(m_dockWindow, &QWindow::heightChanged, this, &MenuBarController::applyDockBlur);
        connect(m_dockWindow, &QWindow::visibleChanged, this, &MenuBarController::applyDockBlur);
        connect(m_dockWindow, &QWindow::windowStateChanged, this, &MenuBarController::applyDockBlur);
        connect(m_dockWindow, &QWindow::screenChanged, this, &MenuBarController::stateChanged);
        connect(m_dockWindow, &QQuickWindow::afterAnimating, this, &MenuBarController::syncDockGlassMask);
        applyDockBlur();
        Q_EMIT stateChanged();
    }
}

bool MenuBarController::eventFilter(QObject *watched, QEvent *event)
{
    if (watched == m_dockWindow && m_dockWindow && m_dockGlassItem) {
        switch (event->type()) {
        case QEvent::Show:
        case QEvent::Expose:
        case QEvent::Resize:
        case QEvent::Move:
        case QEvent::WindowStateChange:
            m_dockMaskSyncTimer.start();
            break;
        default:
            break;
        }
    }
    return QObject::eventFilter(watched, event);
}

QRegion MenuBarController::mapMaskToItem(QQuickItem *source, QQuickItem *target) const
{
    if (!source || !target) {
        return QRegion(0, 0, 1, 1);
    }
    const QSize sz = source->size().toSize();
    if (sz.isEmpty()) {
        return QRegion(0, 0, 1, 1);
    }
    const QPoint offset = source->mapToItem(target, QPointF(0.0, 0.0)).toPoint();
    const QRegion mapped = integerRoundedDockRegion(QRect(offset, sz));
    return mapped.isEmpty() ? QRegion(0, 0, 1, 1) : mapped;
}

void MenuBarController::resyncDockGlass()
{
    m_lastDockBlurRegion = QRegion();
    syncDockGlassMask();
    if (m_dockWindow) {
        m_dockMaskSyncTimer.start();
        m_dockWindow->requestUpdate();
    }
}

void MenuBarController::registerDockGlassItem(QQuickItem *item)
{
    if (m_dockGlassItem == item) {
        return;
    }
    m_dockGlassItem = item;
    m_lastDockBlurRegion = QRegion();
    m_lastDockInputMask = QRegion();
    if (m_dockWindow) {
        m_dockWindow->requestUpdate();
    }
    syncDockGlassMask();
}

void MenuBarController::setDockHoverActive(bool active)
{
    if (m_dockHoverActive == active) {
        return;
    }
    m_dockHoverActive = active;
    if (!active) {
        m_hoverInputRect = QRect();
    }
    if (m_dockWindow) {
        m_dockWindow->requestUpdate();
    }
    syncDockGlassMask();
}

void MenuBarController::setDockPanelThickness(int thickness)
{
    const int target = qBound(24, thickness, 320);
    m_desiredPanelThickness = target;
    m_thicknessTimer.start();
}

void MenuBarController::syncDockGlassMask()
{
    if (!m_dockWindow || !m_dockWindow->isVisible() || m_dockWindow->size().isEmpty() || !m_dockGlassItem) {
        return;
    }
    const QRectF sceneF = m_dockGlassItem->mapRectToScene(
        QRectF(0.0, 0.0, m_dockGlassItem->width(), m_dockGlassItem->height()));
    const QRect bounds(QPoint(0, 0), m_dockWindow->size());
    const QRect sceneRect = sceneF.toAlignedRect().intersected(bounds);
    if (sceneRect.isEmpty()) {
        return;
    }

    QRegion blurRegion = integerRoundedDockRegion(sceneRect);
    if (blurRegion.isEmpty()) {
        blurRegion = QRegion(sceneRect);
    }

    const bool wantBlur = (m_dockStyle != QStringLiteral("transparent")) && !blurRegion.isEmpty();
    const QRegion targetBlur = wantBlur ? blurRegion : QRegion();
    if (wantBlur != m_lastDockBlurEnabled || targetBlur != m_lastDockBlurRegion) {
        m_lastDockBlurEnabled = wantBlur;
        m_lastDockBlurRegion = targetBlur;
        KWindowEffects::enableBlurBehind(m_dockWindow, wantBlur, targetBlur);
    }

    QRegion targetInput(sceneRect);
    if (m_dockHoverActive) {
        const QRect wantedInput = QRect(sceneRect.x() - 24, 0, sceneRect.width() + 48, m_dockWindow->height())
                                      .intersected(bounds);
        if (m_hoverInputRect.isEmpty() || !m_hoverInputRect.contains(wantedInput)) {
            m_hoverInputRect = m_hoverInputRect.isEmpty()
                ? wantedInput
                : m_hoverInputRect.united(wantedInput).intersected(bounds);
        }
        targetInput = QRegion(m_hoverInputRect);
    } else {
        m_hoverInputRect = QRect();
    }
    if (targetInput != m_lastDockInputMask) {
        m_lastDockInputMask = targetInput;
        m_dockWindow->setMask(targetInput);
    }
}

int MenuBarController::dockScreenWidth() const
{
    if (m_dockWindow && m_dockWindow->screen()) {
        return m_dockWindow->screen()->geometry().width();
    }
    if (const QScreen *screen = QGuiApplication::primaryScreen()) {
        return screen->geometry().width();
    }
    return 1920;
}

int MenuBarController::dockScreenHeight() const
{
    if (m_dockWindow && m_dockWindow->screen()) {
        return m_dockWindow->screen()->geometry().height();
    }
    if (const QScreen *screen = QGuiApplication::primaryScreen()) {
        return screen->geometry().height();
    }
    return 1080;
}

void MenuBarController::setSetting(const QString &key, bool value)
{
    const QString bin = QDir::homePath() + QStringLiteral("/.local/bin/mac-tahoe-menubar");
    if (!QFileInfo::exists(bin)) {
        return;
    }
    QStringList args;
    if (key == QStringLiteral("show_menubar_background")) {
        args << QStringLiteral("--show-background") << (value ? QStringLiteral("on") : QStringLiteral("off"));
    } else if (key == QStringLiteral("reduce_transparency")) {
        args << QStringLiteral("--reduce-transparency") << (value ? QStringLiteral("on") : QStringLiteral("off"));
    } else if (key == QStringLiteral("increase_contrast")) {
        args << QStringLiteral("--increase-contrast") << (value ? QStringLiteral("on") : QStringLiteral("off"));
    } else if (key == QStringLiteral("liquid_glass_tinted")) {
        args << QStringLiteral("--liquid-glass") << (value ? QStringLiteral("tinted") : QStringLiteral("clear"));
    } else if (key == QStringLiteral("dock_transparent")) {
        args << QStringLiteral("--dock-style") << (value ? QStringLiteral("transparent") : QStringLiteral("liquid"));
    } else if (key == QStringLiteral("dock_hover_expand")) {
        args << QStringLiteral("--dock-hover-expand") << (value ? QStringLiteral("on") : QStringLiteral("off"));
    } else {
        return;
    }
    QProcess::startDetached(bin, args);
}

void MenuBarController::setIntSetting(const QString &key, int value)
{
    const QString bin = QDir::homePath() + QStringLiteral("/.local/bin/mac-tahoe-menubar");
    if (!QFileInfo::exists(bin)) {
        return;
    }
    QStringList args;
    if (key == QStringLiteral("dock_height")) {
        args << QStringLiteral("--dock-height") << QString::number(value);
    } else if (key == QStringLiteral("dock_icon_size")) {
        args << QStringLiteral("--dock-icon-size") << QString::number(value);
    } else if (key == QStringLiteral("dock_spacing")) {
        args << QStringLiteral("--dock-spacing") << QString::number(value);
    } else if (key == QStringLiteral("dock_width_padding")) {
        args << QStringLiteral("--dock-width-pad") << QString::number(value);
    } else if (key == QStringLiteral("dock_magnification")) {
        args << QStringLiteral("--dock-magnification") << QString::number(value);
    } else {
        return;
    }
    QProcess::startDetached(bin, args);
}

void MenuBarController::setStringSetting(const QString &key, const QString &value)
{
    const QString bin = QDir::homePath() + QStringLiteral("/.local/bin/mac-tahoe-menubar");
    if (!QFileInfo::exists(bin)) {
        return;
    }
    QStringList args;
    if (key == QStringLiteral("foreground_mode")
        && (value == QStringLiteral("auto") || value == QStringLiteral("white") || value == QStringLiteral("black"))) {
        args << QStringLiteral("--foreground") << value;
    } else if (key == QStringLiteral("dock_style")
               && (value == QStringLiteral("auto") || value == QStringLiteral("liquid")
                   || value == QStringLiteral("transparent") || value == QStringLiteral("frosted"))) {
        args << QStringLiteral("--dock-style") << value;
    } else {
        return;
    }
    QProcess::startDetached(bin, args);
}

void MenuBarController::applyDockBlur()
{
    if (!m_dockWindow || !m_dockWindow->isVisible() || m_dockWindow->size().isEmpty()) {
        return;
    }
    if (m_desiredPanelThickness >= 44) {
        m_thicknessTimer.start();
    }
    if (m_dockGlassItem) {
        m_lastDockBlurRegion = QRegion();
        m_lastDockInputMask = QRegion();
        syncDockGlassMask();
        m_dockMaskSyncTimer.start();
        m_dockWindow->requestUpdate();
        return;
    }
    if (m_dockStyle == QStringLiteral("transparent")) {
        KWindowEffects::enableBlurBehind(m_dockWindow, false, QRegion());
    } else {
        m_dockWindow->requestUpdate();
    }
}

void MenuBarController::applyWindowBlur()
{
    if (!m_panelWindow || !m_panelWindow->isVisible() || m_panelWindow->size().isEmpty()) {
        return;
    }
    const QRegion region = m_panelBlurBehind
        ? QRegion(0, 0, m_panelWindow->width(), m_panelWindow->height())
        : QRegion();
    KWindowEffects::enableBlurBehind(m_panelWindow, m_panelBlurBehind, region);
}

void MenuBarController::onWatchedPathChanged(const QString &path)
{
    Q_UNUSED(path)
    const QString kwinrcPath = configDir() + QStringLiteral("/kwinrc");
    if (QFileInfo::exists(kwinrcPath) && !m_watcher.files().contains(kwinrcPath)) {
        m_watcher.addPath(kwinrcPath);
    }
    const QString stamp = watchedFilesStamp();
    if (stamp == m_lastWatchedStamp) {
        return;
    }
    m_lastWatchedStamp = stamp;
    scheduleReload();
}

void MenuBarController::scheduleReload()
{
    m_reloadDebounce.start();
}

void MenuBarController::reloadAll()
{
    loadSettings();
    loadNightLightState();
    loadWallpaperMetrics();
    recompute();
}

void MenuBarController::loadSettings()
{
    const auto appearanceObj = readJsonFile(stateDir() + QStringLiteral("/appearance.json"));
    QString pref = appearanceObj.value(QStringLiteral("preference")).toString();
    if (pref == QStringLiteral("native-auto")) {
        pref = QStringLiteral("auto");
    }
    const QString applied = appearanceObj.value(QStringLiteral("applied")).toString();

    const auto kdeConfig = KSharedConfig::openConfig(QStringLiteral("kdeglobals"));
    kdeConfig->reparseConfiguration();
    const KConfigGroup kdeGroup(kdeConfig, QStringLiteral("KDE"));
    const KConfigGroup genGroup(kdeConfig, QStringLiteral("General"));
    const KConfigGroup accGroup(kdeConfig, QStringLiteral("Accessibility"));

    const bool autoLnf = kdeGroup.readEntry("AutomaticLookAndFeel", false);
    const QString colorScheme = genGroup.readEntry("ColorScheme", QString());
    m_systemIsDark = (applied == QStringLiteral("dark"))
        || (applied.isEmpty() && colorScheme.contains(QStringLiteral("Dark"), Qt::CaseInsensitive));

    if (pref.isEmpty()) {
        pref = autoLnf ? QStringLiteral("auto") : (m_systemIsDark ? QStringLiteral("dark") : QStringLiteral("light"));
    }
    m_appearancePref = pref;

    const auto menuObj = readJsonFile(configDir() + QStringLiteral("/mac-tahoe-menubar.json"));
    const auto persObj = readJsonFile(stateDir() + QStringLiteral("/personalization.json"));
    const auto blendObj = persObj.value(QStringLiteral("material_blend")).toObject();

    const auto kwinConfig = KSharedConfig::openConfig(QStringLiteral("kwinrc"));
    kwinConfig->reparseConfiguration();
    const KConfigGroup glassGroup(kwinConfig, QStringLiteral("Effect-liquidglass"));

    m_showMenuBarBackground = menuObj.value(QStringLiteral("show_menubar_background")).toBool(false);

    QString dockStyle = menuObj.value(QStringLiteral("dock_style")).toString();
    if (dockStyle != QStringLiteral("auto") && dockStyle != QStringLiteral("liquid")
        && dockStyle != QStringLiteral("transparent") && dockStyle != QStringLiteral("frosted")) {
        dockStyle = menuObj.value(QStringLiteral("dock_transparent")).toBool(false)
            ? QStringLiteral("transparent")
            : QStringLiteral("auto");
    }
    m_dockStyle = dockStyle;

    QString fgMode = menuObj.value(QStringLiteral("menubar_foreground")).toString(QStringLiteral("auto"));
    if (fgMode != QStringLiteral("auto") && fgMode != QStringLiteral("white") && fgMode != QStringLiteral("black")) {
        fgMode = QStringLiteral("auto");
    }
    m_foregroundMode = fgMode;

    if (menuObj.contains(QStringLiteral("reduce_transparency"))) {
        m_reduceTransparency = menuObj.value(QStringLiteral("reduce_transparency")).toBool(false);
    } else {
        m_reduceTransparency = blendObj.value(QStringLiteral("reduce_transparency")).toBool(false)
            || !glassGroup.readEntry("OriginalTransparency", QString()).isEmpty();
    }

    m_increaseContrast = menuObj.value(QStringLiteral("increase_contrast")).toBool(false)
        || accGroup.readEntry("IncreaseContrast", false);

    if (menuObj.contains(QStringLiteral("liquid_glass_tinted"))) {
        m_liquidGlassTinted = menuObj.value(QStringLiteral("liquid_glass_tinted")).toBool(false);
    } else {
        const int preset = glassGroup.readEntry("MaterialPreset", 2);
        const int blendPos = glassGroup.readEntry("MaterialBlendPosition",
                                                  blendObj.value(QStringLiteral("position")).toInt(0));
        m_liquidGlassTinted = (preset == 1) || (blendPos >= 75);
    }

    const int dh = menuObj.value(QStringLiteral("dock_height")).toInt(0);
    m_dockHeight = (dh > 0) ? qBound(24, dh, 140) : 0;

    const int dis = menuObj.value(QStringLiteral("dock_icon_size")).toInt(0);
    m_dockIconSize = (dis > 0) ? qBound(18, dis, 128) : 0;

    const int ds = menuObj.value(QStringLiteral("dock_spacing")).toInt(-1);
    m_dockSpacing = (ds >= 0) ? qBound(0, ds, 32) : -1;

    const int dhg = menuObj.value(QStringLiteral("dock_hover_gap")).toInt(-1);
    m_dockHoverGap = (dhg >= 0) ? qBound(0, dhg, 32) : -1;

    const int dwp = menuObj.value(QStringLiteral("dock_width_padding")).toInt(-1);
    m_dockWidthPadding = (dwp >= 0) ? qBound(0, dwp, 80) : -1;

    const int dmag = menuObj.value(QStringLiteral("dock_magnification")).toInt(0);
    m_dockMagnification = (dmag > 0) ? qBound(100, dmag, 300) : 0;

    m_dockHoverExpand = menuObj.value(QStringLiteral("dock_hover_expand")).toBool(true);
}

void MenuBarController::loadNightLightState()
{
    QDBusInterface iface(QStringLiteral("org.kde.KWin"),
                         QStringLiteral("/org/kde/KWin/NightLight"),
                         QStringLiteral("org.freedesktop.DBus.Properties"),
                         QDBusConnection::sessionBus());
    if (iface.isValid()) {
        const QDBusReply<QVariantMap> reply = iface.call(QStringLiteral("GetAll"), QStringLiteral("org.kde.KWin.NightLight"));
        if (reply.isValid()) {
            const auto props = reply.value();
            m_nightLightEnabled = props.value(QStringLiteral("enabled")).toBool();
            m_nightLightDaylight = props.value(QStringLiteral("daylight"), true).toBool();
            m_nightLightRunning = props.value(QStringLiteral("running")).toBool();
            m_nightLightMode = props.value(QStringLiteral("mode"), 1).toInt();
            return;
        }
    }
    m_nightLightEnabled = false;
    m_nightLightDaylight = true;
    m_nightLightRunning = false;
}

void MenuBarController::onNightLightPropertiesChanged(const QString &interfaceName,
                                                      const QVariantMap &changedProps,
                                                      const QStringList &invalidated)
{
    Q_UNUSED(invalidated);
    if (interfaceName != QStringLiteral("org.kde.KWin.NightLight")) {
        return;
    }
    bool relevant = false;
    if (changedProps.contains(QStringLiteral("enabled"))) {
        m_nightLightEnabled = changedProps.value(QStringLiteral("enabled")).toBool();
        relevant = true;
    }
    if (changedProps.contains(QStringLiteral("daylight"))) {
        m_nightLightDaylight = changedProps.value(QStringLiteral("daylight")).toBool();
        relevant = true;
    }
    if (changedProps.contains(QStringLiteral("running"))) {
        m_nightLightRunning = changedProps.value(QStringLiteral("running")).toBool();
        relevant = true;
    }
    if (changedProps.contains(QStringLiteral("mode"))) {
        m_nightLightMode = changedProps.value(QStringLiteral("mode")).toInt();
        relevant = true;
    }
    if (relevant && m_appearancePref == QStringLiteral("auto")) {
        recompute();
    }
}

void MenuBarController::loadWallpaperMetrics()
{
    const auto appletsConfig = KSharedConfig::openConfig(QStringLiteral("plasma-org.kde.plasma.desktop-appletsrc"));
    appletsConfig->reparseConfiguration();

    QString source;
    QString plugin = QStringLiteral("org.kde.image");
    int fillMode = 2;
    QColor solidColor(QStringLiteral("#1d99f3"));

    const KConfigGroup containments(appletsConfig, QStringLiteral("Containments"));
    for (const QString &id : containments.groupList()) {
        const KConfigGroup cg(&containments, id);
        const QString cPlugin = cg.readEntry("plugin", QString());
        if (cPlugin != QStringLiteral("org.kde.plasma.folder") && cPlugin != QStringLiteral("org.kde.desktopcontainment")) {
            continue;
        }
        plugin = cg.readEntry("wallpaperplugin", QStringLiteral("org.kde.image"));
        const KConfigGroup wpRoot(&cg, QStringLiteral("Wallpaper"));
        const KConfigGroup wpPlugin(&wpRoot, plugin);
        const KConfigGroup wpGen(&wpPlugin, QStringLiteral("General"));
        source = wpGen.readEntry("Image", QString());
        if (wpGen.hasKey("FillMode")) {
            fillMode = wpGen.readEntry("FillMode", 2);
        }
        if (wpGen.hasKey("Color")) {
            const QColor parsed = wpGen.readEntry("Color", solidColor);
            if (parsed.isValid()) {
                solidColor = parsed;
            }
        }
        break;
    }

    if (source.isEmpty()) {
        const auto wpObj = readJsonFile(stateDir() + QStringLiteral("/wallpapers.json"));
        const auto arr = wpObj.value(QStringLiteral("last_applied")).toArray();
        if (!arr.isEmpty()) {
            source = arr.first().toObject().value(QStringLiteral("image")).toString();
        }
    }

    const QString key = QStringLiteral("%1|%2|%3|%4").arg(plugin, source, QString::number(fillMode), solidColor.name());
    if (key == m_wallpaperKey) {
        return;
    }
    m_wallpaperKey = key;

    if (plugin == QStringLiteral("org.kde.color")) {
        m_wallpaperLuminance = linearLuminance(solidColor);
        m_wallpaperTintColor = solidColor;
        return;
    }

    const QUrl url(source);
    QString path = url.isLocalFile() ? url.toLocalFile() : source;
    if (path.isEmpty() || !QFileInfo::exists(path)) {
        return;
    }

    if (QFileInfo(path).isDir()) {
        const bool wantDark = (m_appearancePref == QStringLiteral("dark"))
            || (m_appearancePref == QStringLiteral("auto") && m_systemIsDark);
        const QDir pkg(path);
        const QStringList dirs = wantDark
            ? QStringList{QStringLiteral("contents/images_dark"), QStringLiteral("contents/images")}
            : QStringList{QStringLiteral("contents/images")};
        double bestCost = std::numeric_limits<double>::infinity();
        const QSize screenSize = QGuiApplication::primaryScreen()
            ? QGuiApplication::primaryScreen()->size()
            : QSize(1920, 1080);
        for (const QString &sub : dirs) {
            const QDir imgDir(pkg.filePath(sub));
            for (const QString &name : imgDir.entryList(QDir::Files | QDir::Readable)) {
                const QString cand = imgDir.filePath(name);
                const QSize sz = QImageReader(cand).size();
                if (sz.isEmpty()) {
                    continue;
                }
                const double rx = double(screenSize.width()) / sz.width();
                const double ry = double(screenSize.height()) / sz.height();
                const double cost = 4.0 * std::abs(std::log(rx / ry)) + std::abs(std::log(std::max(rx, ry)));
                if (cost < bestCost) {
                    bestCost = cost;
                    path = cand;
                }
            }
            if (std::isfinite(bestCost)) {
                break;
            }
        }
    }

    QImageReader reader(path);
    reader.setAutoTransform(true);
    const QImage image = reader.read();
    if (image.isNull()) {
        return;
    }

    const QSize screenSize = QGuiApplication::primaryScreen()
        ? QGuiApplication::primaryScreen()->size()
        : QSize(1536, 864);
    const QSize targetSize(384, qMax(1, qRound(384.0 * screenSize.height() / qMax(1, screenSize.width()))));
    QImage scaled;
    if (fillMode == 0) {
        scaled = image.scaled(targetSize, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    } else if (fillMode == 1) {
        QImage canvas(targetSize, QImage::Format_RGB32);
        canvas.fill(solidColor);
        const QImage fit = image.scaled(targetSize, Qt::KeepAspectRatio, Qt::SmoothTransformation);
        // Sample the centered fit region
        scaled = fit;
    } else {
        const QImage expanded = image.scaled(targetSize, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
        const int ox = qMax(0, (expanded.width() - targetSize.width()) / 2);
        const int oy = qMax(0, (expanded.height() - targetSize.height()) / 2);
        scaled = expanded.copy(ox, oy, qMin(targetSize.width(), expanded.width()), qMin(targetSize.height(), expanded.height()));
    }
    scaled = scaled.convertToFormat(QImage::Format_RGB32);

    const int stripH = qBound(2, qRound(scaled.height() * 30.0 / qMax(1, screenSize.height())), scaled.height());
    double lumSum = 0.0;
    double rSum = 0.0, gSum = 0.0, bSum = 0.0;
    int count = 0;
    for (int y = 0; y < stripH; ++y) {
        const QRgb *line = reinterpret_cast<const QRgb *>(scaled.constScanLine(y));
        for (int x = 0; x < scaled.width(); ++x) {
            const QColor c = QColor::fromRgb(line[x]);
            lumSum += linearLuminance(c);
            rSum += c.redF();
            gSum += c.greenF();
            bSum += c.blueF();
            ++count;
        }
    }
    if (count > 0) {
        m_wallpaperLuminance = lumSum / count;
        m_wallpaperTintColor = QColor::fromRgbF(rSum / count, gSum / count, bSum / count);
    }
}

void MenuBarController::onControlBackdrop(int pid, const QRect &frame, const QRect &bounds,
                                          const QByteArray &rgb, const QString &role)
{
    Q_UNUSED(bounds);
    if (role != QStringLiteral("mttkde-panel-ink") || pid != QCoreApplication::applicationPid()) {
        return;
    }
    if (rgb.size() != 64 * 64 * 3) {
        return;
    }
    if (m_panelWindow && frame != m_panelWindow->geometry()) {
        return;
    }
    if (!m_panelWindow && (frame.y() > 8 || frame.height() > 64)) {
        return;
    }

    const auto *data = reinterpret_cast<const uchar *>(rgb.constData());
    double lumSum = 0.0;
    int count = 0;
    for (int row = 4; row < 60; ++row) {
        for (int col = 0; col < 64; ++col) {
            const int idx = (row * 64 + col) * 3;
            const QColor c(data[idx], data[idx + 1], data[idx + 2]);
            lumSum += linearLuminance(c);
            ++count;
        }
    }
    if (count <= 0) {
        return;
    }
    const double lum = lumSum / count;
    const bool first = !m_hasLiveBackdrop;
    m_hasLiveBackdrop = true;
    m_liveBackdropLuminance = lum;

    bool nextLight = m_backdropIsLight;
    if (first) {
        nextLight = lum > kWcagMidpoint;
    } else if (lum > kHysteresisHigh) {
        nextLight = true;
    } else if (lum < kHysteresisLow) {
        nextLight = false;
    }

    if (first || nextLight != m_backdropIsLight || std::abs(lum - m_backdropLuminance) > 0.01) {
        m_backdropIsLight = nextLight;
        recompute();
    }
}

void MenuBarController::syncKWinMaterials(const QString &desiredPanelProfile, const QString &desiredDockStyle)
{
    const auto kwinConfig = KSharedConfig::openConfig(QStringLiteral("kwinrc"));
    kwinConfig->reparseConfiguration();
    KConfigGroup group(kwinConfig, QStringLiteral("Effect-liquidglass"));
    QJsonObject saved = QJsonDocument::fromJson(group.readEntry("ComponentMaterials", QString()).toUtf8()).object();
    bool modified = false;

    if (!desiredPanelProfile.isEmpty()) {
        const QJsonObject desiredPanel = panelMaterialPreset(desiredPanelProfile);
        if (saved.value(QStringLiteral("panel")).toObject() != desiredPanel) {
            saved.insert(QStringLiteral("panel"), desiredPanel);
            modified = true;
        }
        m_lastSyncedMaterialProfile = desiredPanelProfile;
    }

    if (desiredDockStyle == QStringLiteral("auto")) {
        const QJsonObject passthrough = panelMaterialPreset(QStringLiteral("passthrough"));
        const bool wasOverridden = (m_lastSyncedDockStyle == QStringLiteral("transparent")
            || m_lastSyncedDockStyle == QStringLiteral("liquid")
            || m_lastSyncedDockStyle == QStringLiteral("frosted")
            || saved.value(QStringLiteral("dock")).toObject() == passthrough
            || saved.value(QStringLiteral("dock")).toObject() == dockMaterialPreset(QStringLiteral("liquid")));
        if (wasOverridden) {
            const int preset = group.readEntry("MaterialPreset", 2);
            const int tint = group.readEntry("BackingTint", 0);
            const QString profileKey = QString::number(preset) + QLatin1Char(':') + QString::number(tint);
            const QJsonObject profiles = QJsonDocument::fromJson(group.readEntry("ComponentMaterialProfiles", QString()).toUtf8()).object();
            const QJsonObject presetDock = profiles.value(profileKey).toObject().value(QStringLiteral("dock")).toObject();
            if (!presetDock.isEmpty() && saved.value(QStringLiteral("dock")).toObject() != presetDock) {
                saved.insert(QStringLiteral("dock"), presetDock);
                modified = true;
            }
        }
        m_lastSyncedDockStyle = desiredDockStyle;
    } else if (!desiredDockStyle.isEmpty()) {
        const QJsonObject desiredDock = dockMaterialPreset(desiredDockStyle);
        if (saved.value(QStringLiteral("dock")).toObject() != desiredDock) {
            saved.insert(QStringLiteral("dock"), desiredDock);
            modified = true;
        }
        m_lastSyncedDockStyle = desiredDockStyle;
    }

    if (modified) {
        group.writeEntry("ComponentMaterials", QString::fromUtf8(QJsonDocument(saved).toJson(QJsonDocument::Compact)));
        kwinConfig->sync();

        QDBusMessage msg = QDBusMessage::createMethodCall(
            QStringLiteral("org.kde.KWin"),
            QStringLiteral("/Effects"),
            QStringLiteral("org.kde.kwin.Effects"),
            QStringLiteral("reconfigureEffect"));
        msg << QStringLiteral("liquidglass");
        QDBusConnection::sessionBus().asyncCall(msg);
    }
}

void MenuBarController::recompute()
{
    // 1. Resolve effective Light vs Dark appearance
    bool dark = m_systemIsDark;
    if (m_appearancePref == QStringLiteral("dark")) {
        dark = true;
    } else if (m_appearancePref == QStringLiteral("light")) {
        dark = false;
    } else if (m_appearancePref == QStringLiteral("auto")) {
        if (m_nightLightEnabled) {
            dark = !m_nightLightDaylight;
        } else {
            const int hour = QDateTime::currentDateTime().time().hour();
            dark = !(hour >= 6 && hour < 18);
        }
    }

    // 2. Increase contrast automatically forces Reduce Transparency ON
    const bool effReduce = m_reduceTransparency || m_increaseContrast;

    // 3. Backdrop luminance (live behind-bar pixels if available, else wallpaper top strip)
    const double lum = m_hasLiveBackdrop ? m_liveBackdropLuminance : m_wallpaperLuminance;
    if (!m_hasLiveBackdrop) {
        m_backdropIsLight = lum > kWcagMidpoint;
    }

    QColor nextFg;
    QColor nextBg;
    bool nextBlur = false;
    bool nextBorderEnabled = false;
    QColor nextBorderColor = Qt::transparent;
    QString nextMode;
    QString desiredMaterialProfile;

    if (effReduce) {
        nextBlur = false;
        nextFg = dark ? QColor(QStringLiteral("#ffffff")) : QColor(QStringLiteral("#000000"));
        if (m_increaseContrast) {
            nextMode = QStringLiteral("opaque-high-contrast");
            nextBg = dark ? QColor(QStringLiteral("#121214")) : QColor(QStringLiteral("#f7f7f9"));
            nextBorderEnabled = true;
            nextBorderColor = dark ? QColor(QStringLiteral("#54545a")) : QColor(QStringLiteral("#a0a0a6"));
        } else {
            nextMode = QStringLiteral("opaque");
            nextBg = dark ? QColor(QStringLiteral("#1d1d1f")) : QColor(QStringLiteral("#ededf0"));
        }
    } else if (m_showMenuBarBackground) {
        nextBlur = true;
        nextFg = dark ? QColor(QStringLiteral("#ffffff")) : QColor(QStringLiteral("#000000"));
        if (m_liquidGlassTinted) {
            nextMode = QStringLiteral("translucent-tinted");
            desiredMaterialProfile = QStringLiteral("translucent-tinted");
            const QColor base = dark ? QColor(22, 22, 26) : QColor(242, 242, 246);
            QColor mixed = blendColor(base, m_wallpaperTintColor, dark ? 0.18 : 0.20);
            mixed.setAlphaF(dark ? 0.68 : 0.64);
            nextBg = mixed;
        } else {
            nextMode = QStringLiteral("translucent");
            desiredMaterialProfile = QStringLiteral("translucent-clear");
            const QColor base = dark ? QColor(24, 24, 28) : QColor(245, 245, 247);
            QColor mixed = blendColor(base, m_wallpaperTintColor, dark ? 0.25 : 0.28);
            mixed.setAlphaF(dark ? 0.48 : 0.42);
            nextBg = mixed;
        }
    } else {
        nextBlur = true;
        nextMode = QStringLiteral("transparent");
        desiredMaterialProfile = QStringLiteral("passthrough");
        nextBg = QColor(0, 0, 0, 0);
        nextFg = m_backdropIsLight ? QColor(QStringLiteral("#000000")) : QColor(QStringLiteral("#ffffff"));
    }

    if (m_foregroundMode == QStringLiteral("white")) {
        nextFg = QColor(QStringLiteral("#ffffff"));
    } else if (m_foregroundMode == QStringLiteral("black")) {
        nextFg = QColor(QStringLiteral("#000000"));
    }

    syncKWinMaterials(desiredMaterialProfile, m_dockStyle);

    const bool blurTurnedOn = !m_panelBlurBehind && nextBlur;
    const bool changed = (m_isDarkAppearance != dark)
        || (m_effectiveReduceTransparency != effReduce)
        || (m_backdropLuminance != lum)
        || (m_foreground != nextFg)
        || (m_panelBackgroundColor != nextBg)
        || (m_panelBlurBehind != nextBlur)
        || (m_panelBorderEnabled != nextBorderEnabled)
        || (m_panelBorderColor != nextBorderColor)
        || (m_activeMode != nextMode);

    m_isDarkAppearance = dark;
    m_effectiveReduceTransparency = effReduce;
    m_backdropLuminance = lum;
    m_foreground = nextFg;
    m_panelBackgroundColor = nextBg;
    m_panelBlurBehind = nextBlur;
    m_panelBorderEnabled = nextBorderEnabled;
    m_panelBorderColor = nextBorderColor;
    m_activeMode = nextMode;

    if (blurTurnedOn) {
        m_hasLiveBackdrop = false;
        m_windowRefreshTimer.start();
    }
    applyWindowBlur();
    applyDockBlur();
    writeRuntimeStatus();

    Q_UNUSED(changed);
    Q_EMIT stateChanged();
}

void MenuBarController::writeRuntimeStatus() const
{
    const QString runtimeDir = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    if (runtimeDir.isEmpty()) {
        return;
    }
    QSaveFile file(runtimeDir + QStringLiteral("/mac-tahoe-menubar-status.json"));
    if (!file.open(QIODevice::WriteOnly)) {
        return;
    }
    const QJsonObject obj = QJsonObject::fromVariantMap(status());
    file.write(QJsonDocument(obj).toJson(QJsonDocument::Indented));
    file.commit();
}

QVariantMap MenuBarController::status() const
{
    return {
        {QStringLiteral("appearance_preference"), m_appearancePref},
        {QStringLiteral("effective_appearance"), m_isDarkAppearance ? QStringLiteral("dark") : QStringLiteral("light")},
        {QStringLiteral("night_light_enabled"), m_nightLightEnabled},
        {QStringLiteral("night_light_daylight"), m_nightLightDaylight},
        {QStringLiteral("show_menubar_background"), m_showMenuBarBackground},
        {QStringLiteral("reduce_transparency"), m_reduceTransparency},
        {QStringLiteral("increase_contrast"), m_increaseContrast},
        {QStringLiteral("effective_reduce_transparency"), m_effectiveReduceTransparency},
        {QStringLiteral("liquid_glass_tinted"), m_liquidGlassTinted},
        {QStringLiteral("dock_style"), m_dockStyle},
        {QStringLiteral("dock_transparent"), dockTransparent()},
        {QStringLiteral("dock_height"), m_dockHeight},
        {QStringLiteral("dock_icon_size"), m_dockIconSize},
        {QStringLiteral("dock_spacing"), m_dockSpacing},
        {QStringLiteral("dock_hover_gap"), m_dockHoverGap},
        {QStringLiteral("dock_width_padding"), m_dockWidthPadding},
        {QStringLiteral("dock_magnification"), m_dockMagnification},
        {QStringLiteral("dock_hover_expand"), m_dockHoverExpand},
        {QStringLiteral("foreground_mode"), m_foregroundMode},
        {QStringLiteral("has_live_backdrop"), m_hasLiveBackdrop},
        {QStringLiteral("backdrop_luminance"), m_backdropLuminance},
        {QStringLiteral("wallpaper_luminance"), m_wallpaperLuminance},
        {QStringLiteral("wallpaper_tint"), m_wallpaperTintColor.name(QColor::HexRgb)},
        {QStringLiteral("active_mode"), m_activeMode},
        {QStringLiteral("foreground"), m_foreground.name(QColor::HexRgb)},
        {QStringLiteral("background"), m_panelBackgroundColor.name(QColor::HexArgb)},
        {QStringLiteral("blur_behind"), m_panelBlurBehind},
        {QStringLiteral("border_enabled"), m_panelBorderEnabled},
    };
}
