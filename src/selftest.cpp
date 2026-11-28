#include "selftest.h"

#include "jellyfinclient.h"

#include <QCoreApplication>
#include <QJSEngine>
#include <QTextStream>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

int runSelfTest(const QString &serverUrl, const QString &username, const QString &password,
                const QString &itemId)
{
    QTextStream out(stdout);
    QTextStream err(stderr);

    QJSEngine engine;
    JellyfinClient client;
    client.setEngine(&engine);

    QTimer::singleShot(60000, qApp, []() {
        QTextStream(stderr) << "SELFTEST TIMEOUT\n";
        QCoreApplication::exit(2);
    });

    QObject::connect(&client, &JellyfinClient::loginFailed, [&err](const QString &message) {
        err << "LOGIN FAILED: " << message << "\n";
        QCoreApplication::exit(1);
    });

    QObject::connect(&client, &JellyfinClient::loginSucceeded, [&]() {
        out << "LOGIN OK user=" << client.username()
            << " server=" << client.serverName()
            << " version=" << client.serverVersion() << "\n";
        out.flush();

        client.requestJson(QStringLiteral("GET"),
                           QStringLiteral("/Users/%1/Views").arg(client.userId()),
                           QVariantMap(), QByteArray(),
                           [&](const QString &error, const QVariant &data) {
            if (!error.isEmpty()) {
                err << "VIEWS FAILED: " << error << "\n";
                QCoreApplication::exit(1);
                return;
            }
            const QVariantList items = data.toMap().value(QStringLiteral("Items")).toList();
            out << "VIEWS " << items.size() << "\n";
            QString libraryId;
            QString libraryType;
            for (const QVariant &variant : items) {
                const QVariantMap map = variant.toMap();
                const QString type = map.value(QStringLiteral("CollectionType")).toString();
                out << "  " << map.value(QStringLiteral("Name")).toString()
                    << " [" << type << "]\n";
                if (libraryId.isEmpty() || type == QStringLiteral("movies")) {
                    libraryId = map.value(QStringLiteral("Id")).toString();
                    libraryType = type;
                }
            }
            if (libraryId.isEmpty()) {
                err << "NO LIBRARIES\n";
                QCoreApplication::exit(1);
                return;
            }

            QVariantMap query;
            query.insert(QStringLiteral("ParentId"), libraryId);
            query.insert(QStringLiteral("Recursive"), true);
            query.insert(QStringLiteral("Limit"), 3);
            query.insert(QStringLiteral("Fields"), QStringLiteral("PrimaryImageAspectRatio,ProductionYear"));
            if (libraryType == QStringLiteral("movies"))
                query.insert(QStringLiteral("IncludeItemTypes"), QStringLiteral("Movie"));
            else if (libraryType == QStringLiteral("tvshows"))
                query.insert(QStringLiteral("IncludeItemTypes"), QStringLiteral("Series"));

            client.requestJson(QStringLiteral("GET"),
                               QStringLiteral("/Users/%1/Items").arg(client.userId()),
                               query, QByteArray(),
                               [&](const QString &error2, const QVariant &data2) {
                if (!error2.isEmpty()) {
                    err << "ITEMS FAILED: " << error2 << "\n";
                    QCoreApplication::exit(1);
                    return;
                }
                const QVariantMap map = data2.toMap();
                const QVariantList items2 = map.value(QStringLiteral("Items")).toList();
                out << "ITEMS total=" << map.value(QStringLiteral("TotalRecordCount")).toInt() << "\n";
                for (const QVariant &variant : items2) {
                    const QVariantMap item = variant.toMap();
                    out << "  " << item.value(QStringLiteral("Name")).toString()
                        << " (" << item.value(QStringLiteral("ProductionYear")).toInt() << ")\n";
                }
                if (!items2.isEmpty() || !itemId.isEmpty()) {
                    const QVariantMap first = items2.isEmpty() ? QVariantMap() : items2.first().toMap();
                    const QString id = itemId.isEmpty() ? first.value(QStringLiteral("Id")).toString() : itemId;
                    const QString tag = first.value(QStringLiteral("ImageTags")).toMap()
                                            .value(QStringLiteral("Primary")).toString();
                    out << "IMAGE " << client.imageUrl(id, QStringLiteral("Primary"), 320, tag) << "\n";
                    out << "VIDEO " << client.videoUrl(id, QString()) << "\n";
                    out << "AUDIO " << client.audioUrl(id, QString()) << "\n";

                    // Same flow as the player: ask the server how to play.
                    client.requestPlaybackInfo(id, -1, -1, 0, false,
                                               [&](const QString &pbError, const QVariantMap &info) {
                        if (!pbError.isEmpty()) {
                            err << "PLAYBACKINFO FAILED: " << pbError << "\n";
                            QCoreApplication::exit(1);
                            return;
                        }
                        const QString relative = info.value(QStringLiteral("TranscodingUrl")).toString();
                        out << "PLAYBACKINFO sid=" << info.value(QStringLiteral("PlaySessionId")).toString()
                            << " directPlay=" << info.value(QStringLiteral("SupportsDirectPlay")).toBool()
                            << " directStream=" << info.value(QStringLiteral("SupportsDirectStream")).toBool()
                            << " transcoding=" << info.value(QStringLiteral("SupportsTranscoding")).toBool()
                            << " method=" << (relative.isEmpty() || info.value(QStringLiteral("SupportsDirectPlay")).toBool()
                                                ? QStringLiteral("DirectPlay") : QStringLiteral("HLS"))
                            << "\n";
                        if (!relative.isEmpty())
                            out << "HLSURL " << client.absoluteUrl(relative).left(120) << "...\n";
                        out << "SELFTEST PASSED\n";
                        out.flush();
                        QCoreApplication::exit(0);
                    });
                    return;
                }
                out << "SELFTEST PASSED\n";
                out.flush();
                QCoreApplication::exit(0);
            });
        });
    });

    client.login(serverUrl, username, password);
    return QCoreApplication::exec();
}