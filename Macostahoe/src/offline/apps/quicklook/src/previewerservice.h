#pragma once

#include <QColor>
#include <QDBusAbstractAdaptor>
#include <QFileSystemWatcher>
#include <QObject>
#include <QProcess>
#include <QSize>
#include <QTimer>
#include <QUrl>
#include <QWindow>

class PreviewerController;

class NautilusPreviewer2Adaptor : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.gnome.NautilusPreviewer2")
    Q_PROPERTY(QString ParentHandle READ parentHandle)
    Q_PROPERTY(bool Visible READ visible)

public:
    explicit NautilusPreviewer2Adaptor(PreviewerController *parent);

    QString parentHandle() const;
    bool visible() const;

public Q_SLOTS:
    void ShowFile(const QString &uri,
                  const QString &windowHandle,
                  bool closeIfAlreadyShown,
                  const QString &activationToken);
    void Close();

Q_SIGNALS:
    void SelectionEvent(quint16 direction);

private:
    PreviewerController *m_controller;
};

class PreviewerController : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool windowVisible READ windowVisible NOTIFY windowVisibleChanged)
    Q_PROPERTY(QString sourceUrl READ sourceUrl NOTIFY mediaChanged)
    Q_PROPERTY(QString fileName READ fileName NOTIFY mediaChanged)
    Q_PROPERTY(QString mediaSubtitle READ mediaSubtitle NOTIFY mediaSubtitleChanged)
    Q_PROPERTY(bool darkMode READ darkMode NOTIFY themeChanged)
    Q_PROPERTY(QColor accentColor READ accentColor NOTIFY themeChanged)
    Q_PROPERTY(int targetWidth READ targetWidth NOTIFY targetSizeChanged)
    Q_PROPERTY(int targetHeight READ targetHeight NOTIFY targetSizeChanged)
    Q_PROPERTY(bool serviceMode READ serviceMode CONSTANT)

public:
    explicit PreviewerController(bool serviceMode, QObject *parent = nullptr);
    ~PreviewerController() override;

    bool registerDBusService();
    bool windowVisible() const { return m_windowVisible; }
    bool isAnyPreviewVisible() const;
    QString sourceUrl() const { return m_sourceUrl; }
    QString fileName() const { return m_fileName; }
    QString mediaSubtitle() const { return m_mediaSubtitle; }
    bool darkMode() const { return m_darkMode; }
    QColor accentColor() const { return m_accentColor; }
    int targetWidth() const { return m_targetWidth; }
    int targetHeight() const { return m_targetHeight; }
    bool serviceMode() const { return m_serviceMode; }
    QString parentHandle() const { return m_parentHandle; }

    void setWindow(QWindow *window);
    void handleShowFile(const QString &uri,
                        const QString &windowHandle,
                        bool closeIfAlreadyShown,
                        const QString &activationToken);
    void handleClose();

    Q_INVOKABLE void closePreview();
    Q_INVOKABLE void openWithDefault();
    Q_INVOKABLE void applyRoundedBlur(int width, int height, int radius, bool fullscreen);
    Q_INVOKABLE void updateAspectSize(int videoWidth, int videoHeight);
    Q_INVOKABLE void emitSelection(int direction);
    Q_INVOKABLE void formatMediaInfo(qint64 durationMs, int videoWidth, int videoHeight);

Q_SIGNALS:
    void windowVisibleChanged();
    void mediaChanged();
    void mediaSubtitleChanged();
    void themeChanged();
    void targetSizeChanged();
    void playRequested();
    void stopRequested();

private Q_SLOTS:
    void reloadTheme();
    void onFfprobeFinished(int exitCode, QProcess::ExitStatus status);
    void onFallbackFinished(int exitCode, QProcess::ExitStatus status);

private:
    static bool isVideoUrl(const QUrl &url);
    static QUrl normalizeUri(const QString &uriOrPath);
    QSize computeWindowSize(int videoWidth, int videoHeight) const;
    void centerWindowOnActiveScreen(const QSize &sz);
    void launchSushiFallback(const QString &uri,
                             const QString &windowHandle,
                             const QString &activationToken);
    void closeSushiFallback();
    void startFfprobe(const QString &localPath);
    void emitDbusPropertyChanged(const QString &name, const QVariant &value);

    bool m_serviceMode = false;
    bool m_windowVisible = false;
    QString m_sourceUrl;
    QString m_fileName;
    QString m_mediaSubtitle;
    QString m_parentHandle;
    bool m_darkMode = true;
    QColor m_accentColor = QColor("#0a84ff");
    int m_targetWidth = 960;
    int m_targetHeight = 540;
    double m_fps = 0.0;
    QString m_codec;
    int m_probedWidth = 0;
    int m_probedHeight = 0;

    QWindow *m_window = nullptr;
    NautilusPreviewer2Adaptor *m_adaptor = nullptr;
    QFileSystemWatcher m_themeWatcher;
    QTimer m_themeDebounce;
    QTimer m_idleExitTimer;
    QProcess *m_ffprobeProc = nullptr;
    QProcess *m_fallbackProc = nullptr;
    QString m_fallbackUri;
};
