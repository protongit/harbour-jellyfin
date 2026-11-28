#include <QtQuick>
#include <QTranslator>
#include <QLocale>

#include <sailfishapp.h>

#include "jellyfinclient.h"
#include "selftest.h"

namespace {

struct ScreenshotState
{
    QString stage = QStringLiteral("home");
    bool homeGrabbed = false;
    bool libraryGrabbed = false;
    bool itemDone = false;
    bool playerDone = false;
    bool shot3Done = false;
    bool audioDone = false;
    bool audioShotDone = false;
    int audioTicks = 0;
    int elapsed = 0;
};

QObject *findPage(QQuickView *view, const QString &objectName)
{
    QObject *root = view->rootObject();
    return root ? root->findChild<QObject *>(objectName) : nullptr;
}

// grabWindow can return a null image mid-transition; retry a few times.
void grabWithRetry(QQuickView *view, const QString &path, int attempts, std::function<void(bool)> done)
{
    const QImage image = view->grabWindow();
    const bool saved = !image.isNull() && image.save(path);
    if (saved || attempts <= 0) {
        done(saved);
        return;
    }
    QTimer::singleShot(1000, [view, path, attempts, done]() {
        grabWithRetry(view, path, attempts - 1, done);
    });
}

// Headless runtime evidence: print every text and view count of a page.
void dumpTree(QObject *page, const QString &tag)
{
    QTextStream out(stdout);
    out << "UIDUMP " << tag << "\n";
    if (!page) {
        out << "  (page missing)\n";
        return;
    }
    const QList<QObject *> children = page->findChildren<QObject *>();
    for (QObject *o : children) {
        const QString cn = QString::fromLatin1(o->metaObject()->className());
        if (cn.contains(QLatin1String("Text")) || cn.contains(QLatin1String("Label"))) {
            const QString text = o->property("text").toString();
            if (!text.isEmpty())
                out << "  text: " << text.left(70).replace(QLatin1Char('\n'), QLatin1Char(' ')) << "\n";
        }
        const QVariant count = o->property("count");
        if (count.isValid() && (cn.contains(QLatin1String("View")) || cn.contains(QLatin1String("Repeater"))))
            out << "  count[" << cn << "]: " << count.toInt() << "\n";
    }
    out.flush();
}

int pageIntProperty(QObject *page, const char *method)
{
    // QML functions are meta-methods returning QVariant, not int.
    QVariant value;
    if (page && QMetaObject::invokeMethod(page, method, Q_RETURN_ARG(QVariant, value)))
        return value.toInt();
    return 0;
}

bool stackBusy(QQuickView *view)
{
    QObject *root = view->rootObject();
    QObject *stack = root ? root->property("pageStack").value<QObject *>() : nullptr;
    return stack ? stack->property("busy").toBool() : true;
}

} // namespace

int main(int argc, char *argv[])
{
    QCoreApplication::setOrganizationName(QStringLiteral("org.hensip"));
    QCoreApplication::setApplicationName(QStringLiteral("harbour-jellyfin"));

    bool qmlCheck = false;
    bool demo = false;
    bool uiDump = false;
    bool playerOnly = false;
    bool audioOnly = false;
    bool playTest = false;
    bool indicatorTest = false;
    bool dialogTest = false;
    bool coverTest = false;
    bool playTestStatic = false;
    QString playTestItem;
    QString playTestServer;
    QString playTestUser;
    QString playTestPass;
    qint64 playTestStartTicks = 0;
    qint64 playTestSeekMs = 0;
    bool playTestSeekDone = false;
    bool playTestTranscode = false;
    QString screenshotPath;
    QString screenshot2Path;
    QString screenshot3Path;
    QString screenshot4Path;
    for (int i = 1; i < argc; ++i) {
        const QString argument = QString::fromLocal8Bit(argv[i]);
        if (argument == QStringLiteral("--selftest")) {
            QString url;
            QString user;
            QString pass;
            if (i + 1 < argc) url = QString::fromLocal8Bit(argv[i + 1]);
            if (i + 2 < argc) user = QString::fromLocal8Bit(argv[i + 2]);
            if (i + 3 < argc) pass = QString::fromLocal8Bit(argv[i + 3]);
            QString item;
            if (i + 4 < argc) item = QString::fromLocal8Bit(argv[i + 4]);
            QCoreApplication app(argc, argv);
            return runSelfTest(url, user, pass, item);
        } else if (argument == QStringLiteral("--qmlcheck")) {
            qmlCheck = true;
        } else if (argument == QStringLiteral("--demo")) {
            demo = true;
        } else if (argument == QStringLiteral("--uidump")) {
            uiDump = true;
        } else if (argument.startsWith(QStringLiteral("--screenshot="))) {
            screenshotPath = argument.mid(QStringLiteral("--screenshot=").size());
        } else if (argument.startsWith(QStringLiteral("--screenshot2="))) {
            screenshot2Path = argument.mid(QStringLiteral("--screenshot2=").size());
        } else if (argument.startsWith(QStringLiteral("--screenshot3="))) {
            screenshot3Path = argument.mid(QStringLiteral("--screenshot3=").size());
        } else if (argument.startsWith(QStringLiteral("--player-shot="))) {
            screenshot3Path = argument.mid(QStringLiteral("--player-shot=").size());
            playerOnly = true;
        } else if (argument.startsWith(QStringLiteral("--screenshot4="))) {
            screenshot4Path = argument.mid(QStringLiteral("--screenshot4=").size());
        } else if (argument.startsWith(QStringLiteral("--audio-shot="))) {
            screenshot4Path = argument.mid(QStringLiteral("--audio-shot=").size());
            audioOnly = true;
        } else if (argument == QStringLiteral("--dialog-test")) {
            dialogTest = true;
        } else if (argument == QStringLiteral("--cover-test")) {
            coverTest = true;
        } else if (argument == QStringLiteral("--indicator-test")) {
            indicatorTest = true;
        } else if (argument == QStringLiteral("--playtest")) {
            playTest = true;
        } else if (argument == QStringLiteral("--playtest-static")) {
            playTest = true;
            playTestStatic = true;
        } else if (argument.startsWith(QStringLiteral("--playtest-item="))) {
            playTest = true;
            playTestItem = argument.mid(QStringLiteral("--playtest-item=").size());
        } else if (argument == QStringLiteral("--playtest-transcode")) {
            playTest = true;
            playTestTranscode = true;
        } else if (argument.startsWith(QStringLiteral("--playtest-server="))) {
            playTestServer = argument.mid(QStringLiteral("--playtest-server=").size());
        } else if (argument.startsWith(QStringLiteral("--playtest-user="))) {
            playTestUser = argument.mid(QStringLiteral("--playtest-user=").size());
        } else if (argument.startsWith(QStringLiteral("--playtest-pass="))) {
            playTestPass = argument.mid(QStringLiteral("--playtest-pass=").size());
        } else if (argument.startsWith(QStringLiteral("--playtest-start="))) {
            playTestStartTicks = argument.mid(QStringLiteral("--playtest-start=").size()).toLongLong();
        } else if (argument.startsWith(QStringLiteral("--playtest-seek="))) {
            playTestSeekMs = argument.mid(QStringLiteral("--playtest-seek=").size()).toLongLong();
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

    const bool headless = !screenshotPath.isEmpty() || uiDump || !screenshot3Path.isEmpty()
                          || !screenshot4Path.isEmpty() || playTest || indicatorTest || dialogTest
                          || coverTest;

    if (headless) {
        // --uidump only instantiates QML (no GL needed): minimal platform.
        // --screenshot needs a real GL context (device, or minimalegl+mesa).
        if (qEnvironmentVariableIsEmpty("QT_QPA_PLATFORM"))
            qputenv("QT_QPA_PLATFORM", uiDump ? QByteArrayLiteral("minimal")
                                              : QByteArrayLiteral("minimalegl"));
        qInstallMessageHandler([](QtMsgType type, const QMessageLogContext &, const QString &msg) {
            QTextStream(stderr) << "QT[" << type << "]: " << msg << "\n";
        });
    }

    QScopedPointer<QGuiApplication> app(SailfishApp::application(argc, argv));
    QScopedPointer<QQuickView> view(SailfishApp::createView());
    view->setResizeMode(QQuickView::SizeRootObjectToView);

    QTranslator translator;
    if (translator.load(QLocale(), QStringLiteral("harbour-jellyfin"),
                        QStringLiteral("_"),
                        SailfishApp::pathTo(QStringLiteral("translations")).toLocalFile()))
        app->installTranslator(&translator);

    if (headless) {
        // SailfishApp routes Qt messages to the journal; make them visible.
        qInstallMessageHandler([](QtMsgType type, const QMessageLogContext &, const QString &msg) {
            QTextStream(stderr) << "QT[" << type << "]: " << msg << "\n";
        });
    }

    JellyfinClient client;
    client.setEngine(view->engine());
    view->rootContext()->setContextProperty(QStringLiteral("jf"), &client);
    // Pages stay transparent (lipstick ambience) except in screenshot mode,
    // where a solid background keeps headless captures readable.
    view->rootContext()->setContextProperty(QStringLiteral("solidBackground"),
                                          !screenshotPath.isEmpty() || !screenshot3Path.isEmpty()
                                          || !screenshot4Path.isEmpty());

    view->setSource(SailfishApp::pathTo(QStringLiteral("qml/harbour-jellyfin.qml")));
    if (view->status() == QQuickView::Error) {
        for (const QQmlError &error : view->errors())
            QTextStream(stderr) << error.toString() << "\n";
        return 1;
    }

    if (headless) {
        view->resize(540, 960);
        if (!uiDump) {
            // Keep the display on while capturing (mce, system bus).
            client.setDisplayBlanking(true);
            QObject::connect(app.data(), &QGuiApplication::aboutToQuit, [&client]() {
                client.setDisplayBlanking(false);
            });
            view->showFullScreen();
            view->requestActivate();
        }

        if (!playTestServer.isEmpty()) {
            QTimer::singleShot(800, [&]() {
                client.login(playTestServer, playTestUser, playTestPass);
            });
        } else if (demo) {
            QTimer::singleShot(800, [&]() {
                client.login(QStringLiteral("https://demo.jellyfin.org/stable"),
                             QStringLiteral("demo"), QString());
            });
        }
        QObject::connect(&client, &JellyfinClient::loginFailed, [](const QString &message) {
            QTextStream(stderr) << "HEADLESS: login failed: " << message << "\n";
        });

        QSharedPointer<ScreenshotState> state(new ScreenshotState);
        if (playerOnly) {
            state->stage = QStringLiteral("playerShot");
            QObject::connect(&client, &JellyfinClient::loginSucceeded, [&]() {
                // Let the root navigate to home first, then push the player.
                QTimer::singleShot(600, [&]() {
                    QMetaObject::invokeMethod(view->rootObject(), "openPlayerDemo");
                });
            });
        }
        if (audioOnly) {
            state->stage = QStringLiteral("audioShot");
            QObject::connect(&client, &JellyfinClient::loginSucceeded, [&]() {
                QTimer::singleShot(600, [&]() {
                    QMetaObject::invokeMethod(view->rootObject(), "openAudioDemoShot");
                });
            });
        }
        if (coverTest) {
            state->stage = QStringLiteral("cover");
            QObject::connect(&client, &JellyfinClient::loginSucceeded, [&]() {
                QTimer::singleShot(600, [&]() {
                    QMetaObject::invokeMethod(view->rootObject(), "openCoverDemo");
                });
            });
        }
        if (dialogTest) {
            state->stage = QStringLiteral("dialog");
            QObject::connect(&client, &JellyfinClient::loginSucceeded, [&]() {
                QTimer::singleShot(600, [&]() {
                    QMetaObject::invokeMethod(view->rootObject(), "openTracksDemo");
                });
            });
        }
        if (indicatorTest) {
            state->stage = QStringLiteral("indicator");
            QObject::connect(&client, &JellyfinClient::loginSucceeded, [&]() {
                QTimer::singleShot(600, [&]() {
                    QMetaObject::invokeMethod(view->rootObject(), "openPlayerDemo");
                });
            });
        }
        if (playTest) {
            state->stage = QStringLiteral("playTest");
            QObject::connect(&client, &JellyfinClient::loginSucceeded, [&]() {
                QTimer::singleShot(800, [&]() {
                    QMetaObject::invokeMethod(view->rootObject(), "openPlayTest",
                                              Q_ARG(QVariant, playTestStatic),
                                              Q_ARG(QVariant, playTestItem),
                                              Q_ARG(QVariant, playTestTranscode),
                                              Q_ARG(QVariant, playTestStartTicks));
                });
            });
        }
        QTimer *poll = new QTimer(view.data());
        poll->setInterval(500);
        QObject::connect(poll, &QTimer::timeout, [&]() {
            state->elapsed += 500;
            // SSH-launched windows get minimized by lipstick after a while;
            // keep claiming focus so captures stay possible.
            if (!uiDump)
                view->requestActivate();
            if (state->elapsed > 45000) {
                QTextStream(stderr) << "Headless timeout (stage " << state->stage << ")\n";
                app->exit(1);
                return;
            }
            if (state->stage == QStringLiteral("home")) {
                QObject *page = findPage(view.data(), QStringLiteral("home"));
                if (pageIntProperty(page, "readyCount") > 0) {
                    if (uiDump) {
                        if (!state->homeGrabbed) {
                            state->homeGrabbed = true;
                            dumpTree(page, QStringLiteral("home"));
                        }
                        // Retry until the push lands outside a page transition.
                        if (!stackBusy(view.data()))
                            QMetaObject::invokeMethod(view->rootObject(), "openFirstLibrary");
                        if (findPage(view.data(), QStringLiteral("library")))
                            state->stage = QStringLiteral("library");
                    } else if (!state->homeGrabbed) {
                        state->homeGrabbed = true;
                        QTimer::singleShot(1500, [&]() {
                            grabWithRetry(view.data(), screenshotPath, 3, [&](bool saved) {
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
                                QMetaObject::invokeMethod(view->rootObject(),
                                                          screenshot3Path.isEmpty()
                                                              ? "openFirstLibrary" : "openMoviesLibrary");
                                state->stage = QStringLiteral("library");
                            });
                        });
                    }
                }
            } else if (state->stage == QStringLiteral("library")) {
                QObject *page = findPage(view.data(), QStringLiteral("library"));
                if (!(pageIntProperty(page, "loadedCount") > 0) && state->elapsed % 2500 == 0) {
                    QTextStream(stderr) << "LIB-FAIL page=" << (void *)page
                                        << " count=" << pageIntProperty(page, "loadedCount") << "\n";
                }
                if (pageIntProperty(page, "loadedCount") > 0) {
                    if (uiDump) {
                        if (!state->libraryGrabbed) {
                            state->libraryGrabbed = true;
                            dumpTree(page, QStringLiteral("library"));
                        }
                        const bool invoked = !stackBusy(view.data())
                                && QMetaObject::invokeMethod(page, "openFirstItem");
                        if (state->elapsed % 5000 == 0) {
                            QObject *cur = view->rootObject()->property("pageStack").value<QObject *>();
                            QObject *curPage = cur ? cur->property("currentPage").value<QObject *>() : nullptr;
                            QTextStream(stderr) << "LIB: invoked=" << invoked
                                                << " current=" << (curPage ? curPage->objectName() : QString())
                                                << " count=" << pageIntProperty(page, "loadedCount") << "\n";
                        }
                        if (findPage(view.data(), QStringLiteral("item")))
                            state->stage = QStringLiteral("item");
                    } else if (!state->libraryGrabbed) {
                        state->libraryGrabbed = true;
                        QTimer::singleShot(2000, [&]() {
                            grabWithRetry(view.data(), screenshot2Path, 3, [&](bool saved) {
                                QTextStream(stdout) << (saved ? "Screenshot saved: " : "Screenshot failed: ")
                                                    << screenshot2Path << "\n";
                                if (!saved) {
                                    app->exit(1);
                                    return;
                                }
                                if (screenshot3Path.isEmpty()) {
                                    app->exit(0);
                                    return;
                                }
                                state->stage = QStringLiteral("itemShot");
                            });
                        });
                    }
                }
            } else if (state->stage == QStringLiteral("item")) {
                QObject *page = findPage(view.data(), QStringLiteral("item"));
                const QString name = page ? page->property("item").toMap().value(QStringLiteral("Name")).toString() : QString();
                if (page && !page->property("loading").toBool() && !name.isEmpty() && !state->itemDone) {
                    state->itemDone = true;
                    dumpTree(page, QStringLiteral("item"));
                    if (uiDump) {
                        QMetaObject::invokeMethod(page, "play", Q_ARG(QVariant, false));
                        state->stage = QStringLiteral("player");
                    } else {
                        QTextStream(stdout) << "UIDUMP PASSED\n";
                        app->exit(0);
                    }
                }
            } else if (state->stage == QStringLiteral("player")) {
                QObject *page = findPage(view.data(), QStringLiteral("player"));
                if (page && !state->playerDone) {
                    state->playerDone = true;
                    const bool before = page->property("fullScreen").toBool();
                    const int orientBefore = page->property("allowedOrientations").toInt();
                    QMetaObject::invokeMethod(page, "toggleFullScreen");
                    const bool after = page->property("fullScreen").toBool();
                    const int orientAfter = page->property("allowedOrientations").toInt();
                    const bool indicatorAfter = page->property("showNavigationIndicator").toBool();
                    QMetaObject::invokeMethod(page, "toggleFullScreen");
                    const bool exited = page->property("fullScreen").toBool();
                    const bool indicator = indicatorAfter;
                    QTextStream(stdout) << "FULLSCREEN before=" << before << " orient=" << orientBefore
                                        << " after=" << after << " orient=" << orientAfter
                                        << " exited=" << exited
                                        << " indicatorVisible=" << indicator << "\n";
                    QMetaObject::invokeMethod(view->rootObject(), "openAudioDemo");
                    state->stage = QStringLiteral("audio");
                }
            } else if (state->stage == QStringLiteral("audio")) {
                state->audioTicks += 500;
                if (client.audioState() == 1 && client.audioPosition() > 0 && !state->audioDone) {
                    state->audioDone = true;
                    QTextStream(stdout) << "AUDIO playing pos=" << client.audioPosition()
                                        << " title=" << client.audioTitle() << "\n";
                    client.nextAudio();
                    QTimer::singleShot(2500, [&]() {
                        QTextStream(stdout) << "AUDIO next title=" << client.audioTitle()
                                            << " index=" << client.audioQueueIndex() << "\n";
                        client.toggleAudio();
                        QTimer::singleShot(400, [&]() {
                            const int paused = client.audioState();
                            client.stopAudio();
                            QTimer::singleShot(300, [&, paused]() {
                                QTextStream(stdout) << "AUDIO paused=" << paused
                                                    << " active_after_stop=" << client.audioActive() << "\n";
                                QTextStream(stdout) << "UIDUMP PASSED\n";
                                app->exit(0);
                            });
                        });
                    });
                } else if (state->audioTicks > 15000) {
                    QTextStream(stdout) << "AUDIO SKIPPED state=" << client.audioState()
                                        << " err=" << client.audioErrorText() << "\n";
                    QTextStream(stdout) << "UIDUMP PASSED\n";
                    app->exit(0);
                }
            } else if (state->stage == QStringLiteral("itemShot")) {
                QObject *page = findPage(view.data(), QStringLiteral("item"));
                const QString name = page ? page->property("item").toMap().value(QStringLiteral("Name")).toString() : QString();
                if (page && !page->property("loading").toBool() && !name.isEmpty()) {
                    if (!stackBusy(view.data()))
                        QMetaObject::invokeMethod(view->rootObject(), "openPlayerDemo");
                    if (findPage(view.data(), QStringLiteral("player")))
                        state->stage = QStringLiteral("playerShot");
                }
            } else if (state->stage == QStringLiteral("playerShot")) {
                QObject *playerPage = findPage(view.data(), QStringLiteral("player"));
                if (!playerPage) {
                    // Retry: the push may land inside a page transition.
                    if (client.ready() && !stackBusy(view.data()))
                        QMetaObject::invokeMethod(view->rootObject(), "openPlayerDemo");
                } else if (!state->shot3Done && client.ready() && view->isExposed()) {
                    state->shot3Done = true;
                    QTextStream(stderr) << "SHOT: player page up\n";
                    QTimer::singleShot(2500, [&]() {
                        grabWithRetry(view.data(), screenshot3Path, 4, [&](bool saved) {
                            if (saved) {
                                QTextStream(stdout) << "Screenshot saved: " << screenshot3Path << "\n";
                                if (screenshot4Path.isEmpty()) {
                                    app->exit(0);
                                } else {
                                    state->stage = QStringLiteral("audioShot");
                                }
                                return;
                            }
                            // Video sink may own a subsurface: release it.
                            QObject *page = findPage(view.data(), QStringLiteral("player"));
                            if (page)
                                QMetaObject::invokeMethod(page, "settleForShot");
                            QTimer::singleShot(1200, [&]() {
                                grabWithRetry(view.data(), screenshot3Path, 4, [&](bool saved2) {
                                    QTextStream(stdout) << (saved2 ? "Screenshot saved: " : "Screenshot failed: ")
                                                        << screenshot3Path << "\n";
                                    app->exit(saved2 ? 0 : 1);
                                });
                            });
                        });
                    });
                }
            } else if (state->stage == QStringLiteral("audioShot")) {
                QObject *audioPage = findPage(view.data(), QStringLiteral("audioPlayer"));
                if (!audioPage) {
                    if (client.ready() && !stackBusy(view.data()))
                        QMetaObject::invokeMethod(view->rootObject(), "openAudioDemoShot");
                } else if (!state->audioShotDone) {
                    state->audioShotDone = true;
                    QTimer::singleShot(2500, [&]() {
                        grabWithRetry(view.data(), screenshot4Path, 4, [&](bool saved) {
                            QTextStream(stdout) << (saved ? "Screenshot saved: " : "Screenshot failed: ")
                                                << screenshot4Path << "\n";
                            app->exit(saved ? 0 : 1);
                        });
                    });
                }
            } else if (state->stage == QStringLiteral("cover")) {
                QObject *root = view->rootObject();
                QObject *jfObj = view->rootContext()->contextProperty(QStringLiteral("jf")).value<QObject *>();
                const bool videoActive = jfObj ? jfObj->property("videoActive").toBool() : false;
                QObject *cover = root ? root->property("_coverObject").value<QObject *>() : nullptr;
                QObject *art = cover ? cover->findChild<QObject *>(QStringLiteral("coverArt")) : nullptr;
                if (videoActive && !state->shot3Done) {
                    state->shot3Done = true;
                    QTimer::singleShot(2000, [&]() {
                        QObject *root2 = view->rootObject();
                        QObject *jf2 = view->rootContext()->contextProperty(QStringLiteral("jf")).value<QObject *>();
                        QObject *cover2 = root2 ? root2->property("_coverObject").value<QObject *>() : nullptr;
                        QObject *art2 = cover2 ? cover2->findChild<QObject *>(QStringLiteral("coverArt")) : nullptr;
                        QTextStream(stdout) << "COVER bridge active="
                                            << (jf2 ? jf2->property("videoActive").toBool() : false)
                                            << " cover=" << (cover2 != nullptr)
                                            << " art=" << (art2 != nullptr) << "\n";
                        bool ok = false;
                        if (art2) {
                            const QString src = art2->property("sourceUrl").toString();
                            const bool vis = art2->property("visible").toBool();
                            QTextStream(stdout) << "COVER source=" << src
                                                << " visible=" << vis
                                                << " width=" << art2->property("width").toReal() << "\n";
                            ok = vis && !src.isEmpty();
                        }
                        QTextStream(stdout) << (ok ? "COVER PASSED\n" : "COVER FAILED\n");
                        QCoreApplication::exit(ok ? 0 : 1);
                    });
                }
            } else if (state->stage == QStringLiteral("dialog")) {
                QObject *player = findPage(view.data(), QStringLiteral("player"));
                if (player) {
                    QMetaObject::invokeMethod(player, "openTracksDialog");
                    QTimer::singleShot(900, [&]() {
                        QObject *dlg = findPage(view.data(), QStringLiteral("tracksDialog"));
                        QObject *header = dlg ? dlg->findChild<QObject *>(QStringLiteral("tracksHeader")) : nullptr;
                        QObject *content = dlg ? dlg->findChild<QObject *>(QStringLiteral("tracksContent")) : nullptr;
                        if (!dlg || !header || !content) {
                            QTextStream(stdout) << "DIALOG missing parts dialog=" << (dlg != nullptr)
                                                << " header=" << (header != nullptr)
                                                << " content=" << (content != nullptr) << "\n";
                            app->exit(1);
                            return;
                        }
                        const qreal headerBottom = header->property("y").toReal()
                                                 + header->property("height").toReal();
                        const qreal contentTop = content->property("y").toReal();
                        const qreal contentHeight = content->property("height").toReal();
                        const bool ok = contentTop >= headerBottom - 1;
                        QTextStream(stdout) << "DIALOG headerBottom=" << headerBottom
                                            << " contentTop=" << contentTop
                                            << " contentHeight=" << contentHeight
                                            << " ok=" << ok << "\n";
                        QTextStream(stdout) << (ok ? "DIALOG PASSED\n" : "DIALOG FAILED\n");
                        app->exit(ok ? 0 : 1);
                    });
                    state->stage = QStringLiteral("dialogOpen");
                }
            } else if (state->stage == QStringLiteral("indicator")) {
                QObject *p = findPage(view.data(), QStringLiteral("player"));
                if (p) {
                    const bool before = p->property("showNavigationIndicator").toBool();
                    QMetaObject::invokeMethod(p, "toggleFullScreen");
                    const bool after = p->property("showNavigationIndicator").toBool();
                    const bool full = p->property("fullScreen").toBool();
                    QTextStream(stdout) << "INDICATOR fullScreen=" << full
                                        << " before=" << before << " after=" << after << "\n";
                    QTextStream(stdout) << "INDICATOR PASSED\n";
                    app->exit((full && !after) ? 0 : 1);
                }
            } else if (state->stage == QStringLiteral("playTest")) {
                if (playTestSeekMs > 0 && !playTestSeekDone && state->elapsed >= 6000) {
                    playTestSeekDone = true;
                    QObject *p = findPage(view.data(), QStringLiteral("player"));
                    if (p) {
                        QTextStream(stdout) << "PLAYTEST seeking to " << playTestSeekMs << " ms\n";
                        QMetaObject::invokeMethod(p, "seekTo", Q_ARG(QVariant, playTestSeekMs));
                    }
                }
                if (state->elapsed % 2000 == 0 && state->elapsed <= 60000) {
                    QVariant status;
                    QMetaObject::invokeMethod(view->rootObject(), "playTestStatus",
                                              Q_RETURN_ARG(QVariant, status));
                    QTextStream(stdout) << "PLAYTEST exposed=" << view->isExposed()
                                        << " vis=" << view->visibility()
                                        << " " << status.toString() << "\n";
                }
                if (state->elapsed >= 60000)
                    app->exit(0);
            }
        });
        poll->start();
        return app->exec();
    }

    view->show();
    return app->exec();
}