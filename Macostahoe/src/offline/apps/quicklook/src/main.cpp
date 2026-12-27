#include "previewerservice.h"

#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QTimer>
#include <QUrl>

namespace {

QString resolveQmlPath() {
    const QString appDir = QCoreApplication::applicationDirPath();
    const QStringList candidates = {
        QDir(appDir).filePath(QStringLiteral("qml/Main.qml")),
        QDir(appDir).filePath(QStringLiteral("../share/mac-tahoe-liquid-kde/apps/quicklook/qml/Main.qml")),
        QDir::homePath() + QStringLiteral("/.local/share/mac-tahoe-liquid-kde/apps/quicklook/qml/Main.qml"),
    };
    for (const QString &path : candidates) {
        if (QFileInfo::exists(path)) {
            return QFileInfo(path).absoluteFilePath();
        }
    }
    return candidates.last();
}

} // namespace

int main(int argc, char *argv[]) {
    qputenv("QT_QUICK_CONTROLS_STYLE", "Basic");
    QQuickWindow::setDefaultAlphaBuffer(true);

    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("mac-tahoe-quicklook"));
    app.setOrganizationName(QStringLiteral("MacTahoeLiquidKDE"));
    app.setDesktopFileName(QStringLiteral("org.gnome.NautilusPreviewer"));
    app.setQuitOnLastWindowClosed(false);

    QCommandLineParser parser;
    parser.setApplicationDescription(QStringLiteral("macOS Tahoe Liquid Glass Quick Look Video Previewer"));
    parser.addHelpOption();
    QCommandLineOption serviceOpt(QStringLiteral("service"),
                                  QStringLiteral("Run as org.gnome.NautilusPreviewer D-Bus service."));
    parser.addOption(serviceOpt);
    parser.addPositionalArgument(QStringLiteral("file"), QStringLiteral("File or URI to preview."), QStringLiteral("[file]"));
    parser.process(app);

    const bool serviceMode = parser.isSet(serviceOpt);
    const QStringList args = parser.positionalArguments();

    if (!serviceMode && !args.isEmpty()) {
        QDBusConnection bus = QDBusConnection::sessionBus();
        if (bus.isConnected() && bus.interface()->isServiceRegistered(QStringLiteral("org.gnome.NautilusPreviewer"))) {
            QUrl url(args.first());
            if (url.scheme().isEmpty()) {
                url = QUrl::fromLocalFile(QFileInfo(args.first()).absoluteFilePath());
            }
            QDBusMessage msg = QDBusMessage::createMethodCall(
                QStringLiteral("org.gnome.NautilusPreviewer"),
                QStringLiteral("/org/gnome/NautilusPreviewer"),
                QStringLiteral("org.gnome.NautilusPreviewer2"),
                QStringLiteral("ShowFile"));
            msg << url.toString() << QString() << false << qEnvironmentVariable("XDG_ACTIVATION_TOKEN");
            bus.call(msg, QDBus::Block, 2000);
            return 0;
        }
    }

    PreviewerController controller(serviceMode);
    if (serviceMode && !controller.registerDBusService()) {
        return 1;
    }

    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("controller"), &controller);
    engine.load(QUrl::fromLocalFile(resolveQmlPath()));
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }

    auto *win = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst());
    if (!win) {
        return 1;
    }
    controller.setWindow(win);

    if (!args.isEmpty()) {
        const QString target = args.first();
        QTimer::singleShot(0, &controller, [&controller, target]() {
            controller.handleShowFile(target, QString(), false, QString());
        });
    }

    return app.exec();
}
