#include "previewerservice.h"

#include <KWindowEffects>

#include <QCoreApplication>
#include <QCursor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMimeDatabase>
#include <QPainterPath>
#include <QRegion>
#include <QScreen>
#include <QSettings>
#include <QStandardPaths>

#include <algorithm>
#include <cmath>

namespace {

const QString kDbusServiceName = QStringLiteral("org.gnome.NautilusPreviewer");
const QString kDbusObjectPath = QStringLiteral("/org/gnome/NautilusPreviewer");
const QString kDbusInterface = QStringLiteral("org.gnome.NautilusPreviewer2");

QString kdeGlobalsPath() {
    QString cfgDir = qEnvironmentVariable("XDG_CONFIG_HOME");
    if (cfgDir.isEmpty()) {
        cfgDir = QStandardPaths::writableLocation(QStandardPaths::ConfigLocation);
    }
    return QDir(cfgDir).filePath(QStringLiteral("kdeglobals"));
}

QString formatResolutionBadge(int w, int h) {
    if (w <= 0 || h <= 0) {
        return {};
    }
    const int longEdge = std::max(w, h);
    const int shortEdge = std::min(w, h);
    if (longEdge >= 3800 || shortEdge >= 2100) {
        return QStringLiteral("4K");
    }
    if (longEdge >= 2500 || shortEdge >= 1400) {
        return QStringLiteral("1440p");
    }
    if (shortEdge >= 1070 && shortEdge <= 1090) {
        return QStringLiteral("1080p");
    }
    if (shortEdge >= 710 && shortEdge <= 730) {
        return QStringLiteral("720p");
    }
    return QStringLiteral("%1×%2").arg(w).arg(h);
}

const char *kSushiFallbackScript = R"JS(
const {Gio, GLib} = imports.gi;
Gio.Resource.load('/usr/share/sushi/org.gnome.NautilusPreviewer.data.gresource')._register();
Gio.Resource.load('/usr/share/sushi/org.gnome.NautilusPreviewer.src.gresource')._register();
imports.searchPath.unshift('resource:///org/gnome/NautilusPreviewer/js');
imports.package._findEffectiveApplicationId = () => 'org.gnome.NautilusPreviewer';
const sushiLibDir = ['/usr/lib/x86_64-linux-gnu', '/usr/lib/aarch64-linux-gnu', '/usr/lib64', '/usr/lib']
    .find(dir => GLib.file_test(dir + '/sushi', GLib.FileTest.IS_DIR)) || '/usr/lib/x86_64-linux-gnu';
imports.package.init({
    name: 'sushi',
    version: '50.0',
    prefix: '/usr',
    libdir: sushiLibDir,
});
imports.ui.main;
const Application = imports.ui.application;
const app = new Application.Application({
    application_id: 'org.gnome.NautilusPreviewer.SushiFallback',
    flags: Gio.ApplicationFlags.NON_UNIQUE,
});
app._skeleton2 = { impl: { emit_property_changed() {}, emit_signal() {} } };
app.vfunc_dbus_register = function() { return true; };
app.vfunc_dbus_unregister = function() {};
app.connect('activate', () => {
    const uri = GLib.getenv('QL_URI') || '';
    const handle = GLib.getenv('QL_HANDLE') || '';
    const token = GLib.getenv('QL_TOKEN') || '';
    if (uri) {
        app.showFile(uri, handle, false, token);
    }
});
app.run([]);
)JS";

} // namespace

NautilusPreviewer2Adaptor::NautilusPreviewer2Adaptor(PreviewerController *parent)
    : QDBusAbstractAdaptor(parent)
    , m_controller(parent) {
}

QString NautilusPreviewer2Adaptor::parentHandle() const {
    return m_controller->parentHandle();
}

bool NautilusPreviewer2Adaptor::visible() const {
    return m_controller->isAnyPreviewVisible();
}

void NautilusPreviewer2Adaptor::ShowFile(const QString &uri,
                                         const QString &windowHandle,
                                         bool closeIfAlreadyShown,
                                         const QString &activationToken) {
    m_controller->handleShowFile(uri, windowHandle, closeIfAlreadyShown, activationToken);
}

void NautilusPreviewer2Adaptor::Close() {
    m_controller->handleClose();
}

PreviewerController::PreviewerController(bool serviceMode, QObject *parent)
    : QObject(parent)
    , m_serviceMode(serviceMode) {
    m_adaptor = new NautilusPreviewer2Adaptor(this);

    const QString cfgPath = kdeGlobalsPath();
    const QString cfgDir = QFileInfo(cfgPath).absolutePath();
    if (QDir(cfgDir).exists()) {
        m_themeWatcher.addPath(cfgDir);
    }
    if (QFileInfo::exists(cfgPath)) {
        m_themeWatcher.addPath(cfgPath);
    }
    m_themeDebounce.setSingleShot(true);
    m_themeDebounce.setInterval(80);
    connect(&m_themeDebounce, &QTimer::timeout, this, &PreviewerController::reloadTheme);
    connect(&m_themeWatcher, &QFileSystemWatcher::fileChanged, this, [this](const QString &) {
        m_themeDebounce.start();
    });
    connect(&m_themeWatcher, &QFileSystemWatcher::directoryChanged, this, [this](const QString &) {
        m_themeDebounce.start();
    });

    m_idleExitTimer.setSingleShot(true);
    m_idleExitTimer.setInterval(180000); // 3 minutes idle exit when hidden in service mode
    connect(&m_idleExitTimer, &QTimer::timeout, this, [this]() {
        if (m_serviceMode && !m_windowVisible && (!m_fallbackProc || m_fallbackProc->state() == QProcess::NotRunning)) {
            QCoreApplication::quit();
        }
    });

    reloadTheme();
}

PreviewerController::~PreviewerController() {
    closeSushiFallback();
    if (m_ffprobeProc) {
        m_ffprobeProc->kill();
        m_ffprobeProc->waitForFinished(300);
    }
}

bool PreviewerController::isAnyPreviewVisible() const {
    return m_windowVisible || (m_fallbackProc && m_fallbackProc->state() != QProcess::NotRunning);
}

bool PreviewerController::registerDBusService() {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        return false;
    }
    if (!bus.registerObject(kDbusObjectPath, this, QDBusConnection::ExportAdaptors)) {
        return false;
    }
    if (!bus.registerService(kDbusServiceName)) {
        return false;
    }
    return true;
}

void PreviewerController::setWindow(QWindow *window) {
    m_window = window;
    if (m_window) {
        connect(m_window, &QWindow::visibleChanged, this, [this](bool vis) {
            if (m_windowVisible != vis) {
                m_windowVisible = vis;
                Q_EMIT windowVisibleChanged();
                emitDbusPropertyChanged(QStringLiteral("Visible"), vis);
            }
            if (!vis && m_serviceMode) {
                m_idleExitTimer.start();
            } else {
                m_idleExitTimer.stop();
            }
        });
    }
}

QUrl PreviewerController::normalizeUri(const QString &uriOrPath) {
    QUrl url(uriOrPath);
    if (url.scheme().isEmpty()) {
        const QFileInfo fi(uriOrPath);
        return QUrl::fromLocalFile(fi.absoluteFilePath());
    }
    return url;
}

bool PreviewerController::isVideoUrl(const QUrl &url) {
    static const QSet<QString> kVideoExts = {
        QStringLiteral("mp4"), QStringLiteral("mkv"), QStringLiteral("mov"),
        QStringLiteral("webm"), QStringLiteral("avi"), QStringLiteral("m4v"),
        QStringLiteral("flv"), QStringLiteral("ts"), QStringLiteral("mts"),
        QStringLiteral("m2ts"), QStringLiteral("wmv"), QStringLiteral("ogv"),
        QStringLiteral("3gp"), QStringLiteral("3g2"), QStringLiteral("mpg"),
        QStringLiteral("mpeg"), QStringLiteral("vob"), QStringLiteral("divx"),
        QStringLiteral("asf"), QStringLiteral("rmvb")
    };

    const QString path = url.isLocalFile() ? url.toLocalFile() : url.path();
    const QString ext = QFileInfo(path).suffix().toLower();
    if (kVideoExts.contains(ext)) {
        return true;
    }

    QMimeDatabase db;
    const QMimeType mime = url.isLocalFile()
        ? db.mimeTypeForFile(path, QMimeDatabase::MatchDefault)
        : db.mimeTypeForFile(path, QMimeDatabase::MatchExtension);
    return mime.name().startsWith(QStringLiteral("video/"));
}

void PreviewerController::handleShowFile(const QString &uri,
                                         const QString &windowHandle,
                                         bool closeIfAlreadyShown,
                                         const QString &activationToken) {
    m_idleExitTimer.stop();

    const QUrl url = normalizeUri(uri);
    const QString normalized = url.toString();

    if (m_parentHandle != windowHandle) {
        m_parentHandle = windowHandle;
        emitDbusPropertyChanged(QStringLiteral("ParentHandle"), m_parentHandle);
    }

    if (!isVideoUrl(url)) {
        // Close our video preview if visible, then toggle/open Sushi fallback for non-video files.
        if (m_windowVisible) {
            closePreview();
        }
        if (closeIfAlreadyShown && m_fallbackProc
            && m_fallbackProc->state() != QProcess::NotRunning
            && m_fallbackUri == normalized) {
            closeSushiFallback();
            return;
        }
        launchSushiFallback(normalized, windowHandle, activationToken);
        return;
    }

    closeSushiFallback();

    if (closeIfAlreadyShown && m_windowVisible && m_sourceUrl == normalized) {
        closePreview();
        return;
    }

    m_fps = 0.0;
    m_codec.clear();
    m_probedWidth = 0;
    m_probedHeight = 0;

    m_sourceUrl = normalized;
    const QString localPath = url.isLocalFile() ? url.toLocalFile() : url.path();
    m_fileName = QFileInfo(localPath).fileName();
    if (m_fileName.isEmpty()) {
        m_fileName = url.fileName();
    }
    m_mediaSubtitle = QStringLiteral("Loading video…");
    Q_EMIT mediaSubtitleChanged();
    Q_EMIT mediaChanged();

    const QSize initialSize = computeWindowSize(1600, 900);
    m_targetWidth = initialSize.width();
    m_targetHeight = initialSize.height();
    Q_EMIT targetSizeChanged();

    if (m_window) {
        if (!m_windowVisible) {
            centerWindowOnActiveScreen(initialSize);
            m_window->show();
        }
        m_window->raise();
        m_window->requestActivate();
        applyRoundedBlur(m_window->width(), m_window->height(), 18,
                         m_window->visibility() == QWindow::FullScreen);
    }

    if (!m_windowVisible) {
        m_windowVisible = true;
        Q_EMIT windowVisibleChanged();
        emitDbusPropertyChanged(QStringLiteral("Visible"), true);
    }

    if (url.isLocalFile() && QFileInfo::exists(localPath)) {
        startFfprobe(localPath);
    }

    Q_EMIT playRequested();
}

void PreviewerController::handleClose() {
    closeSushiFallback();
    closePreview();
}

void PreviewerController::closePreview() {
    Q_EMIT stopRequested();
    if (m_ffprobeProc && m_ffprobeProc->state() != QProcess::NotRunning) {
        m_ffprobeProc->kill();
    }

    if (m_window && m_window->isVisible()) {
        if (m_window->visibility() == QWindow::FullScreen) {
            m_window->showNormal();
        }
        m_window->hide();
    }

    if (m_windowVisible) {
        m_windowVisible = false;
        Q_EMIT windowVisibleChanged();
        emitDbusPropertyChanged(QStringLiteral("Visible"), false);
    }

    m_sourceUrl.clear();
    Q_EMIT mediaChanged();

    if (!m_serviceMode) {
        QCoreApplication::quit();
    } else {
        m_idleExitTimer.start();
    }
}

void PreviewerController::openWithDefault() {
    if (m_sourceUrl.isEmpty()) {
        return;
    }
    const QUrl target(m_sourceUrl);
    closePreview();
    QDesktopServices::openUrl(target);
}

void PreviewerController::applyRoundedBlur(int width, int height, int radius, bool fullscreen) {
    if (!m_window || width <= 0 || height <= 0) {
        return;
    }
    if (fullscreen || radius <= 0) {
        KWindowEffects::enableBlurBehind(m_window, false);
        return;
    }
    QPainterPath path;
    path.addRoundedRect(QRectF(0, 0, width, height), radius, radius);
    const QRegion region(path.toFillPolygon().toPolygon());
    KWindowEffects::enableBlurBehind(m_window, true, region);
}

void PreviewerController::updateAspectSize(int videoWidth, int videoHeight) {
    if (videoWidth <= 0 || videoHeight <= 0 || !m_window) {
        return;
    }
    if (m_window->visibility() == QWindow::FullScreen) {
        return;
    }
    const QSize target = computeWindowSize(videoWidth, videoHeight);
    if (std::abs(target.width() - m_targetWidth) <= 2 &&
        std::abs(target.height() - m_targetHeight) <= 2) {
        return;
    }
    m_targetWidth = target.width();
    m_targetHeight = target.height();
    Q_EMIT targetSizeChanged();
    centerWindowOnActiveScreen(target);
}

void PreviewerController::emitSelection(int direction) {
    if (m_adaptor) {
        Q_EMIT m_adaptor->SelectionEvent(static_cast<quint16>(direction));
    }
}

void PreviewerController::formatMediaInfo(qint64 durationMs, int videoWidth, int videoHeight) {
    const int w = m_probedWidth > 0 ? m_probedWidth : videoWidth;
    const int h = m_probedHeight > 0 ? m_probedHeight : videoHeight;
    QStringList parts;
    const QString res = formatResolutionBadge(w, h);
    if (!res.isEmpty()) {
        parts << res;
    }
    if (m_fps > 1.0) {
        const double rounded = std::round(m_fps);
        if (std::abs(m_fps - rounded) < 0.08) {
            parts << QStringLiteral("%1 fps").arg(static_cast<int>(rounded));
        } else {
            parts << QStringLiteral("%1 fps").arg(m_fps, 0, 'f', 2);
        }
    }
    if (!m_codec.isEmpty()) {
        parts << m_codec;
    }
    if (parts.isEmpty() && durationMs > 0) {
        const qint64 secs = durationMs / 1000;
        parts << QStringLiteral("%1:%2").arg(secs / 60).arg(secs % 60, 2, 10, QLatin1Char('0'));
    }
    const QString next = parts.join(QStringLiteral(" · "));
    if (next != m_mediaSubtitle) {
        m_mediaSubtitle = next;
        Q_EMIT mediaSubtitleChanged();
    }
}

QSize PreviewerController::computeWindowSize(int videoWidth, int videoHeight) const {
    const QScreen *screen = nullptr;
    if (m_window && m_window->screen()) {
        screen = m_window->screen();
    }
    if (!screen) {
        screen = QGuiApplication::screenAt(QCursor::pos());
    }
    if (!screen) {
        screen = QGuiApplication::primaryScreen();
    }
    const QRect avail = screen ? screen->availableGeometry() : QRect(0, 0, 1920, 1080);

    const int maxW = std::max(640, static_cast<int>(avail.width() * 0.72));
    const int maxH = std::max(420, static_cast<int>(avail.height() * 0.78));
    const int minW = 540;
    const int minH = 340;

    const double vw = std::max(1, videoWidth);
    const double vh = std::max(1, videoHeight);
    double scale = std::min(static_cast<double>(maxW) / vw, static_cast<double>(maxH) / vh);
    if (vw < minW && vh < minH) {
        scale = std::min(static_cast<double>(maxW) / vw,
                         std::max(static_cast<double>(minW) / vw, static_cast<double>(minH) / vh));
    }

    int outW = std::clamp(static_cast<int>(std::round(vw * scale)), minW, maxW);
    int outH = std::clamp(static_cast<int>(std::round(vh * scale)), minH, maxH);
    return QSize(outW, outH);
}

void PreviewerController::centerWindowOnActiveScreen(const QSize &sz) {
    if (!m_window) {
        return;
    }
    const QScreen *screen = QGuiApplication::screenAt(QCursor::pos());
    if (!screen) {
        screen = m_window->screen() ? m_window->screen() : QGuiApplication::primaryScreen();
    }
    const QRect avail = screen ? screen->availableGeometry() : QRect(0, 0, 1920, 1080);
    const int x = avail.x() + (avail.width() - sz.width()) / 2;
    const int y = avail.y() + (avail.height() - sz.height()) / 2;
    m_window->setGeometry(x, y, sz.width(), sz.height());
}

void PreviewerController::reloadTheme() {
    const QString cfgPath = kdeGlobalsPath();
    if (QFileInfo::exists(cfgPath) && !m_themeWatcher.files().contains(cfgPath)) {
        m_themeWatcher.addPath(cfgPath);
    }

    bool nextDark = true;
    QColor nextAccent(QStringLiteral("#0a84ff"));

    if (QFileInfo::exists(cfgPath)) {
        QSettings settings(cfgPath, QSettings::IniFormat);
        const QString scheme = settings.value(QStringLiteral("General/ColorScheme")).toString().trimmed();
        if (!scheme.isEmpty()) {
            const QString low = scheme.toLower();
            if (low.contains(QStringLiteral("light"))) {
                nextDark = false;
            } else if (low.contains(QStringLiteral("dark"))) {
                nextDark = true;
            }
        } else {
            const QStringList bg = settings.value(QStringLiteral("Colors:Window/BackgroundNormal")).toStringList();
            if (bg.size() >= 3) {
                const double lum = (0.2126 * bg[0].toInt() + 0.7152 * bg[1].toInt() + 0.0722 * bg[2].toInt()) / 255.0;
                nextDark = lum <= 0.5;
            }
        }

        nextAccent = QColor(nextDark ? QStringLiteral("#0a84ff") : QStringLiteral("#007aff"));
        for (const QString &key : {QStringLiteral("Colors:Selection/BackgroundNormal"),
                                   QStringLiteral("General/AccentColor")}) {
            const QStringList parts = settings.value(key).toStringList();
            if (parts.size() >= 3) {
                bool okR = false, okG = false, okB = false;
                const int r = parts[0].trimmed().toInt(&okR);
                const int g = parts[1].trimmed().toInt(&okG);
                const int b = parts[2].trimmed().toInt(&okB);
                if (okR && okG && okB && r >= 0 && r <= 255 && g >= 0 && g <= 255 && b >= 0 && b <= 255) {
                    nextAccent = QColor(r, g, b);
                    break;
                }
            }
        }
    }

    if (nextDark != m_darkMode || nextAccent != m_accentColor) {
        m_darkMode = nextDark;
        m_accentColor = nextAccent;
        Q_EMIT themeChanged();
    }
}

void PreviewerController::startFfprobe(const QString &localPath) {
    if (m_ffprobeProc) {
        QProcess *old = m_ffprobeProc;
        m_ffprobeProc = nullptr;
        old->disconnect(this);
        old->kill();
        old->deleteLater();
    }
    const QString bin = QStandardPaths::findExecutable(QStringLiteral("ffprobe"));
    if (bin.isEmpty()) {
        return;
    }
    m_ffprobeProc = new QProcess(this);
    connect(m_ffprobeProc, &QProcess::finished, this, &PreviewerController::onFfprobeFinished);
    m_ffprobeProc->start(bin, {
        QStringLiteral("-v"), QStringLiteral("quiet"),
        QStringLiteral("-print_format"), QStringLiteral("json"),
        QStringLiteral("-select_streams"), QStringLiteral("v:0"),
        QStringLiteral("-show_entries"), QStringLiteral("stream=width,height,codec_name,avg_frame_rate"),
        localPath
    });
}

void PreviewerController::onFfprobeFinished(int exitCode, QProcess::ExitStatus status) {
    if (!m_ffprobeProc) {
        return;
    }
    const QByteArray raw = m_ffprobeProc->readAllStandardOutput();
    m_ffprobeProc->deleteLater();
    m_ffprobeProc = nullptr;

    if (status != QProcess::NormalExit || exitCode != 0 || raw.isEmpty()) {
        return;
    }
    const QJsonDocument doc = QJsonDocument::fromJson(raw);
    const QJsonArray streams = doc.object().value(QStringLiteral("streams")).toArray();
    if (streams.isEmpty()) {
        return;
    }
    const QJsonObject st = streams.first().toObject();
    m_probedWidth = st.value(QStringLiteral("width")).toInt();
    m_probedHeight = st.value(QStringLiteral("height")).toInt();
    m_codec = st.value(QStringLiteral("codec_name")).toString().toUpper();
    const QString rateStr = st.value(QStringLiteral("avg_frame_rate")).toString();
    const QStringList frac = rateStr.split(QLatin1Char('/'));
    if (frac.size() == 2) {
        const double num = frac[0].toDouble();
        const double den = frac[1].toDouble();
        if (den > 0.0) {
            m_fps = num / den;
        }
    }
    if (m_probedWidth > 0 && m_probedHeight > 0) {
        updateAspectSize(m_probedWidth, m_probedHeight);
        formatMediaInfo(0, m_probedWidth, m_probedHeight);
    }
}

void PreviewerController::launchSushiFallback(const QString &uri,
                                              const QString &windowHandle,
                                              const QString &activationToken) {
    closeSushiFallback();
    const QString gjs = QStandardPaths::findExecutable(QStringLiteral("gjs"));
    if (gjs.isEmpty()) {
        return;
    }
    m_fallbackUri = uri;
    m_fallbackProc = new QProcess(this);
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(QStringLiteral("QL_URI"), uri);
    env.insert(QStringLiteral("QL_HANDLE"), windowHandle);
    env.insert(QStringLiteral("QL_TOKEN"), activationToken);
    m_fallbackProc->setProcessEnvironment(env);
    connect(m_fallbackProc, &QProcess::finished, this, &PreviewerController::onFallbackFinished);
    m_fallbackProc->start(gjs, {QStringLiteral("-c"), QString::fromUtf8(kSushiFallbackScript)});
}

void PreviewerController::closeSushiFallback() {
    m_fallbackUri.clear();
    if (m_fallbackProc) {
        QProcess *proc = m_fallbackProc;
        m_fallbackProc = nullptr;
        proc->disconnect(this);
        if (proc->state() != QProcess::NotRunning) {
            proc->terminate();
            if (!proc->waitForFinished(400)) {
                proc->kill();
                proc->waitForFinished(200);
            }
        }
        proc->deleteLater();
    }
}

void PreviewerController::onFallbackFinished(int, QProcess::ExitStatus) {
    m_fallbackUri.clear();
    if (m_fallbackProc) {
        m_fallbackProc->deleteLater();
        m_fallbackProc = nullptr;
    }
    if (m_serviceMode && !m_windowVisible) {
        m_idleExitTimer.start();
    }
}

void PreviewerController::emitDbusPropertyChanged(const QString &name, const QVariant &value) {
    if (!m_serviceMode) {
        return;
    }
    QDBusMessage msg = QDBusMessage::createSignal(
        kDbusObjectPath,
        QStringLiteral("org.freedesktop.DBus.Properties"),
        QStringLiteral("PropertiesChanged"));
    QVariantMap changed;
    changed.insert(name, value);
    msg << kDbusInterface << changed << QStringList{};
    QDBusConnection::sessionBus().send(msg);
}
