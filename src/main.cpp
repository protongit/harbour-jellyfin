#include <QtQuick>

#include <sailfishapp.h>

#include "jellyfinclient.h"
#include "selftest.h"

namespace {

struct ScreenshotState
{
    QString stage = QStringLiteral("home");
    bool homeGrabbed = false;
    bool libraryGrabbed = false;
    int elapsed = 0;
};

QObject *findPage(QQuickView *view, const QString &objectName)
{
    QObject *root = view->rootObject();
    return root ? root->findChild<QObject *>(objectName) : nullptr;
}

int pageIntProperty(QObject *page, const char *method)
{
    int value = 0;
    if (page)
        QMetaObject::invokeMethod(page, method, Q_RETURN_ARG(int, value));
    return value;
}

} // namespace

int main(int argc, char *argv[])
{
    QCoreApplication::setOrganizationName(QStringLiteral("org.hensip"));
    QCoreApplication::setApplicationName(QStringLiteral("harbour-jellyfin"));

    bool qmlCheck = false;
    bool demo = false;
    QString screenshotPath;
    QString screenshot2Path;
    for (int i = 1; i < argc; ++i) {
        const QString argument = QString::fromLocal8Bit(argv[i]);
        if (argument == QStringLiteral("--selftest")) {
            QString url;
            QString user;
            QString pass;
            if (i + 1 < argc) url = QString::fromLocal8Bit(argv[i + 1]);
            if (i + 2 < argc) user = QString::fromLocal8Bit(argv[i + 2]);
            if (i + 3 < argc) pass = QString::fromLocal8Bit(argv[i + 3]);
            QCoreApplication app(argc, argv);
            return runSelfTest(url, user, pass);
        } else if (argument == QStringLiteral("--qmlcheck")) {
            qmlCheck = true;
        } else if (argument == QStringLiteral("--demo")) {
            demo = true;
        } else if (argument.startsWith(QStringLiteral("--screenshot="))) {
            screenshotPath = argument.mid(QStringLiteral("--screenshot=").size());
        } else if (argument.startsWith(QStringLiteral("--screenshot2="))) {
            screenshot2Path = argument.mid(QStringLiteral("--screenshot2=").size());
        }
    }

    if (qmlCheck) {
        QCoreApplication app(argc, argv);
        QQmlEngine engine;
        JellyfinClient client;
        engine.rootContext()->setContextProperty(QStringLiteral("jf"), &client);

        QString base = QCoreApplication::applicationDirPath() + QStringLiteral("/qml");
        if (!QDir(base).exists())
            base = SailfishApp::pathTo(QStringLiteral("qml")).toLocalFile();

        QStringList files;
        files << QStringLiteral("harbour-jellyfin.qml")
              << QStringLiteral("cover/CoverPage.qml");
        const QStringList dirs = { QStringLiteral("pages"), QStringLiteral("components") };
        for (const QString &dirName : dirs) {
            QDir dir(base + QLatin1Char('/') + dirName);
            const QStringList entries = dir.entryList(QStringList() << QStringLiteral("*.qml"), QDir::Files);
            for (const QString &entry : entries)
                files << dirName + QLatin1Char('/') + entry;
        }

        bool ok = true;
        for (const QString &file : files) {
            QQmlComponent component(&engine, QUrl::fromLocalFile(base + QLatin1Char('/') + file));
            if (component.isError()) {
                ok = false;
                for (const QQmlError &error : component.errors())
                    QTextStream(stderr) << file << ": " << error.toString() << "\n";
            } else {
                QTextStream(stdout) << "OK " << file << "\n";
            }
        }
        QTextStream(stdout) << (ok ? "QML CHECK PASSED\n" : "QML CHECK FAILED\n");
        return ok ? 0 : 1;
    }

    if (!screenshotPath.isEmpty() && qEnvironmentVariableIsEmpty("QT_QPA_PLATFORM"))
        qputenv("QT_QPA_PLATFORM", QByteArrayLiteral("offscreen"));

    QScopedPointer<QGuiApplication> app(SailfishApp::application(argc, argv));
    QScopedPointer<QQuickView> view(SailfishApp::createView());
    view->setResizeMode(QQuickView::SizeRootObjectToView);

    JellyfinClient client;
    client.setEngine(view->engine());
    view->rootContext()->setContextProperty(QStringLiteral("jf"), &client);

    view->setSource(SailfishApp::pathTo(QStringLiteral("qml/harbour-jellyfin.qml")));
    if (view->status() == QQuickView::Error) {
        for (const QQmlError &error : view->errors())
            QTextStream(stderr) << error.toString() << "\n";
        return 1;
    }

    if (!screenshotPath.isEmpty()) {
        view->resize(540, 960);
        view->showFullScreen();
        view->requestActivate();

        if (demo) {
            QTimer::singleShot(800, [&client]() {
                client.login(QStringLiteral("https://demo.jellyfin.org/stable"),
                             QStringLiteral("demo"), QString());
            });
        }

        QSharedPointer<ScreenshotState> state(new ScreenshotState);
        QTimer *poll = new QTimer(view.data());
        poll->setInterval(500);
        QObject::connect(poll, &QTimer::timeout, [&]() {
            state->elapsed += 500;
            if (state->elapsed > 45000) {
                QTextStream(stderr) << "Screenshot timeout (stage " << state->stage << ")\n";
                app->exit(1);
                return;
            }
            if (state->stage == QStringLiteral("home")) {
                QObject *page = findPage(view.data(), QStringLiteral("home"));
                if (pageIntProperty(page, "readyCount") > 0 && !state->homeGrabbed) {
                    state->homeGrabbed = true;
                    QTimer::singleShot(1500, [&]() {
                        const QImage image = view->grabWindow();
                        const bool saved = !image.isNull() && image.save(screenshotPath);
                        QTextStream(stdout) << (saved ? "Screenshot saved: " : "Screenshot failed: ")
                                            << screenshotPath << "\n";
                        if (!saved) {
                            app->exit(1);
                            return;
                        }
                        if (screenshot2Path.isEmpty()) {
                            app->exit(0);
                            return;
                        }
                        QMetaObject::invokeMethod(view->rootObject(), "openFirstLibrary");
                        state->stage = QStringLiteral("library");
                    });
                }
            } else if (state->stage == QStringLiteral("library")) {
                QObject *page = findPage(view.data(), QStringLiteral("library"));
                if (pageIntProperty(page, "loadedCount") > 0 && !state->libraryGrabbed) {
                    state->libraryGrabbed = true;
                    QTimer::singleShot(2000, [&]() {
                        const QImage image = view->grabWindow();
                        const bool saved = !image.isNull() && image.save(screenshot2Path);
                        QTextStream(stdout) << (saved ? "Screenshot saved: " : "Screenshot failed: ")
                                            << screenshot2Path << "\n";
                        app->exit(saved ? 0 : 1);
                    });
                }
            }
        });
        poll->start();
        return app->exec();
    }

    view->show();
    return app->exec();
}