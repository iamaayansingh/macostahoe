#pragma once

#include <QByteArray>
#include <QColor>
#include <QFileSystemWatcher>
#include <QJsonObject>
#include <QPointer>
#include <QQuickItem>
#include <QQuickWindow>
#include <QRect>
#include <QRegion>
#include <QString>
#include <QTimer>
#include <QVariantMap>
#include <qqmlregistration.h>

class MenuBarController : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(QColor foreground READ foreground NOTIFY stateChanged)
    Q_PROPERTY(QColor panelBackgroundColor READ panelBackgroundColor NOTIFY stateChanged)
    Q_PROPERTY(bool panelBlurBehind READ panelBlurBehind NOTIFY stateChanged)
    Q_PROPERTY(bool panelBorderEnabled READ panelBorderEnabled NOTIFY stateChanged)
    Q_PROPERTY(QColor panelBorderColor READ panelBorderColor NOTIFY stateChanged)
    Q_PROPERTY(bool isDarkAppearance READ isDarkAppearance NOTIFY stateChanged)
    Q_PROPERTY(bool showMenuBarBackground READ showMenuBarBackground NOTIFY stateChanged)
    Q_PROPERTY(bool reduceTransparency READ reduceTransparency NOTIFY stateChanged)
    Q_PROPERTY(bool effectiveReduceTransparency READ effectiveReduceTransparency NOTIFY stateChanged)
    Q_PROPERTY(bool increaseContrast READ increaseContrast NOTIFY stateChanged)
    Q_PROPERTY(bool liquidGlassTinted READ liquidGlassTinted NOTIFY stateChanged)
    Q_PROPERTY(double backdropLuminance READ backdropLuminance NOTIFY stateChanged)
    Q_PROPERTY(QString activeMode READ activeMode NOTIFY stateChanged)
    Q_PROPERTY(bool dockTransparent READ dockTransparent NOTIFY stateChanged)
    Q_PROPERTY(QString dockStyle READ dockStyle NOTIFY stateChanged)
    Q_PROPERTY(QString foregroundMode READ foregroundMode NOTIFY stateChanged)
    Q_PROPERTY(int dockHeight READ dockHeight NOTIFY stateChanged)
    Q_PROPERTY(int dockIconSize READ dockIconSize NOTIFY stateChanged)
    Q_PROPERTY(int dockSpacing READ dockSpacing NOTIFY stateChanged)
    Q_PROPERTY(int dockHoverGap READ dockHoverGap NOTIFY stateChanged)
    Q_PROPERTY(int dockWidthPadding READ dockWidthPadding NOTIFY stateChanged)
    Q_PROPERTY(int dockMagnification READ dockMagnification NOTIFY stateChanged)
    Q_PROPERTY(bool dockHoverExpand READ dockHoverExpand NOTIFY stateChanged)
    Q_PROPERTY(int dockScreenWidth READ dockScreenWidth NOTIFY stateChanged)
    Q_PROPERTY(int dockScreenHeight READ dockScreenHeight NOTIFY stateChanged)
    Q_PROPERTY(QRegion emptyRegion READ emptyRegion CONSTANT)

public:
    explicit MenuBarController(QObject *parent = nullptr);

    QColor foreground() const { return m_foreground; }
    QColor panelBackgroundColor() const { return m_panelBackgroundColor; }
    bool panelBlurBehind() const { return m_panelBlurBehind; }
    bool panelBorderEnabled() const { return m_panelBorderEnabled; }
    QColor panelBorderColor() const { return m_panelBorderColor; }
    bool isDarkAppearance() const { return m_isDarkAppearance; }
    bool showMenuBarBackground() const { return m_showMenuBarBackground; }
    bool reduceTransparency() const { return m_reduceTransparency; }
    bool effectiveReduceTransparency() const { return m_effectiveReduceTransparency; }
    bool increaseContrast() const { return m_increaseContrast; }
    bool liquidGlassTinted() const { return m_liquidGlassTinted; }
    double backdropLuminance() const { return m_backdropLuminance; }
    QString activeMode() const { return m_activeMode; }
    bool dockTransparent() const { return m_dockStyle == QStringLiteral("transparent"); }
    QString dockStyle() const { return m_dockStyle; }
    QString foregroundMode() const { return m_foregroundMode; }
    int dockHeight() const { return m_dockHeight; }
    int dockIconSize() const { return m_dockIconSize; }
    int dockSpacing() const { return m_dockSpacing; }
    int dockHoverGap() const { return m_dockHoverGap; }
    int dockWidthPadding() const { return m_dockWidthPadding; }
    int dockMagnification() const { return m_dockMagnification; }
    bool dockHoverExpand() const { return m_dockHoverExpand; }
    int dockScreenWidth() const;
    int dockScreenHeight() const;
    QRegion emptyRegion() const { return {}; }

    Q_INVOKABLE void registerPanelWindow(QQuickWindow *window);
    Q_INVOKABLE void registerDockWindow(QQuickWindow *window);
    Q_INVOKABLE void registerDockGlassItem(QQuickItem *item);
    Q_INVOKABLE QRegion mapMaskToItem(QQuickItem *source, QQuickItem *target) const;
    Q_INVOKABLE void resyncDockGlass();
    Q_INVOKABLE void setDockHoverActive(bool active);
    Q_INVOKABLE void setDockPanelThickness(int thickness);
    Q_INVOKABLE void setSetting(const QString &key, bool value);
    Q_INVOKABLE void setStringSetting(const QString &key, const QString &value);
    Q_INVOKABLE void setIntSetting(const QString &key, int value);
    Q_INVOKABLE QVariantMap status() const;

Q_SIGNALS:
    void stateChanged();

private Q_SLOTS:
    void onWatchedPathChanged(const QString &path);
    void scheduleReload();
    void reloadAll();
    void onControlBackdrop(int pid, const QRect &frame, const QRect &bounds, const QByteArray &rgb, const QString &role);
    void onNightLightPropertiesChanged(const QString &interfaceName, const QVariantMap &changedProps, const QStringList &invalidated);
    void applyWindowBlur();
    void applyDockBlur();
    void syncDockGlassMask();

private:
    bool eventFilter(QObject *watched, QEvent *event) override;
    void loadSettings();
    void loadNightLightState();
    void loadWallpaperMetrics();
    void recompute();
    void syncKWinMaterials(const QString &desiredPanelProfile, const QString &desiredDockStyle);
    void writeRuntimeStatus() const;

    static double linearLuminance(const QColor &c);
    static QColor blendColor(const QColor &a, const QColor &b, double t);

    QFileSystemWatcher m_watcher;
    QTimer m_reloadDebounce;
    QTimer m_scheduleTimer;
    QTimer m_windowRefreshTimer;
    QTimer m_thicknessTimer;
    QTimer m_dockMaskSyncTimer;

    QPointer<QQuickWindow> m_panelWindow;
    QPointer<QQuickWindow> m_dockWindow;
    QPointer<QQuickItem> m_dockGlassItem;
    bool m_dockHoverActive = false;
    QRect m_hoverInputRect;
    QRegion m_lastDockBlurRegion;
    bool m_lastDockBlurEnabled = true;
    QRegion m_lastDockInputMask;
    QString m_lastWatchedStamp;
    int m_desiredPanelThickness = 0;

    // Config / observed inputs
    QString m_appearancePref = QStringLiteral("light");
    bool m_systemIsDark = false;
    bool m_nightLightEnabled = false;
    bool m_nightLightDaylight = true;
    bool m_nightLightRunning = false;
    int m_nightLightMode = 1;

    bool m_showMenuBarBackground = false;
    bool m_reduceTransparency = false;
    bool m_increaseContrast = false;
    bool m_liquidGlassTinted = false;
    QString m_dockStyle = QStringLiteral("auto");
    QString m_foregroundMode = QStringLiteral("auto");
    int m_dockHeight = 0;
    int m_dockIconSize = 0;
    int m_dockSpacing = -1;
    int m_dockHoverGap = -1;
    int m_dockWidthPadding = -1;
    int m_dockMagnification = 0;
    bool m_dockHoverExpand = true;

    // Wallpaper metrics
    QString m_wallpaperKey;
    double m_wallpaperLuminance = 0.5;
    QColor m_wallpaperTintColor = QColor(240, 240, 245);

    // Live compositor backdrop behind top bar
    bool m_hasLiveBackdrop = false;
    double m_liveBackdropLuminance = 0.5;
    bool m_backdropIsLight = true;

    // Resolved outputs
    QColor m_foreground = Qt::black;
    QColor m_panelBackgroundColor = Qt::transparent;
    bool m_panelBlurBehind = true;
    bool m_panelBorderEnabled = false;
    QColor m_panelBorderColor = Qt::transparent;
    bool m_isDarkAppearance = false;
    bool m_effectiveReduceTransparency = false;
    double m_backdropLuminance = 0.5;
    QString m_activeMode = QStringLiteral("transparent");
    QString m_lastSyncedMaterialProfile;
    QString m_lastSyncedDockStyle;
};
