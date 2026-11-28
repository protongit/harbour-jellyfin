#include "jellyfinclient.h"

#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusPendingCall>
#include <QBuffer>
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>
#include <QUrlQuery>
#include <QUuid>

namespace {

const QString kClientName = QStringLiteral("Jellyfin for Sailfish");
const QString kClientVersion = QStringLiteral("0.2.0");

// Sailjail whitelists the AppDataLocation directory, not Qt's default
// ~/.config/<org>/<app>.conf, so always use an explicit path inside it.
QString settingsPath()
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    QDir().mkpath(dir);
    return dir + QStringLiteral("/settings.ini");
}

} // namespace

JellyfinClient::JellyfinClient(QObject *parent)
    : QObject(parent)
    , m_nam(new QNetworkAccessManager(this))
{
    QSettings settings(settingsPath(), QSettings::IniFormat);
    m_deviceId = settings.value(QStringLiteral("deviceId")).toString();
    if (m_deviceId.isEmpty()) {
        m_deviceId = QUuid::createUuid().toString();
        settings.setValue(QStringLiteral("deviceId"), m_deviceId);
    }
    m_transcode = settings.value(QStringLiteral("transcode"), false).toBool();
}

QString JellyfinClient::version() const
{
    return kClientVersion;
}

void JellyfinClient::setTranscode(bool value)
{
    if (m_transcode == value)
        return;
    m_transcode = value;
    QSettings settings(settingsPath(), QSettings::IniFormat);
    settings.setValue(QStringLiteral("transcode"), m_transcode);
    emit transcodeChanged();
}

void JellyfinClient::setBusy(bool value)
{
    if (m_busy == value)
        return;
    m_busy = value;
    emit busyChanged();
}

QByteArray JellyfinClient::authHeader() const
{
    QString header = QStringLiteral("MediaBrowser Client=\"%1\", Device=\"Sailfish OS\", DeviceId=\"%2\", Version=\"%3\"")
                         .arg(kClientName, m_deviceId, kClientVersion);
    if (!m_token.isEmpty())
        header += QStringLiteral(", Token=\"%1\"").arg(m_token);
    return header.toUtf8();
}

void JellyfinClient::requestJson(const QString &method, const QString &path, const QVariantMap &query,
                                 const QByteArray &body, std::function<void(const QString &, const QVariant &)> done)
{
    QUrl url(m_serverUrl + path);
    QUrlQuery urlQuery;
    for (auto it = query.constBegin(); it != query.constEnd(); ++it)
        urlQuery.addQueryItem(it.key(), it.value().toString());
    if (!m_token.isEmpty())
        urlQuery.addQueryItem(QStringLiteral("api_key"), m_token);
    url.setQuery(urlQuery);

    QNetworkRequest request;
    request.setUrl(url);
    request.setRawHeader(QByteArrayLiteral("Authorization"), authHeader());
    request.setRawHeader(QByteArrayLiteral("Accept"), QByteArrayLiteral("application/json"));
    if (!body.isEmpty())
        request.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));

    // Qt 5.6 sendCustomRequest takes a QIODevice*, not a QByteArray.
    QBuffer *buffer = nullptr;
    if (!body.isEmpty()) {
        buffer = new QBuffer;
        buffer->setData(body);
        buffer->open(QIODevice::ReadOnly);
    }
    QNetworkReply *reply = m_nam->sendCustomRequest(request, method.toUtf8(), buffer);
    if (buffer)
        buffer->setParent(reply);
    QTimer::singleShot(30000, reply, SLOT(abort()));

    connect(reply, &QNetworkReply::finished, this, [reply, done]() {
        reply->deleteLater();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QByteArray raw = reply->readAll();
        QString error;
        QVariant data;
        if (reply->error() != QNetworkReply::NoError) {
            error = reply->errorString();
            if (status > 0)
                error = QStringLiteral("HTTP %1: %2").arg(status).arg(error);
            const QString text = QString::fromUtf8(raw).trimmed();
            if (!text.isEmpty() && !text.startsWith(QLatin1Char('<')))
                error += QStringLiteral(" - %1").arg(text.left(200));
        } else {
            QJsonParseError parseError;
            const QJsonDocument doc = QJsonDocument::fromJson(raw, &parseError);
            if (parseError.error != QJsonParseError::NoError) {
                if (!raw.trimmed().isEmpty())
                    error = QStringLiteral("Invalid JSON: %1").arg(parseError.errorString());
            } else if (doc.isObject()) {
                data = doc.object().toVariantMap();
            } else if (doc.isArray()) {
                data = doc.array().toVariantList();
            }
        }
        if (done)
            done(error, data);
    });
}

void JellyfinClient::callCallback(const QJSValue &callback, const QString &error, const QVariant &data)
{
    if (!callback.isCallable())
        return;
    QJSValue errorValue = error.isEmpty() ? QJSValue(QJSValue::NullValue) : QJSValue(error);
    QJSValue dataValue = m_engine ? m_engine->toScriptValue(data) : QJSValue();
    QJSValue cb = callback;
    cb.call(QJSValueList() << errorValue << dataValue);
}

void JellyfinClient::get(const QString &path, const QVariantMap &query, const QJSValue &callback)
{
    QJSValue cb = callback;
    requestJson(QStringLiteral("GET"), path, query, QByteArray(),
                [this, cb](const QString &error, const QVariant &data) {
        callCallback(cb, error, data);
    });
}

void JellyfinClient::setPlayed(const QString &itemId, bool played, const QJSValue &callback)
{
    QJSValue cb = callback;
    const QString method = played ? QStringLiteral("POST") : QStringLiteral("DELETE");
    requestJson(method, QStringLiteral("/Users/%1/PlayedItems/%2").arg(m_userId, itemId), QVariantMap(), QByteArray(),
                [this, cb](const QString &error, const QVariant &data) {
        callCallback(cb, error, data);
    });
}

void JellyfinClient::login(const QString &serverUrl, const QString &username, const QString &password)
{
    QString url = serverUrl.trimmed();
    while (url.endsWith(QLatin1Char('/')))
        url.chop(1);
    if (!url.startsWith(QStringLiteral("http://")) && !url.startsWith(QStringLiteral("https://")))
        url.prepend(QStringLiteral("http://"));
    m_serverUrl = url;
    setBusy(true);

    // Public info first (validates the server and gives us its name),
    // then authenticate. A failing public-info call is not fatal.
    requestJson(QStringLiteral("GET"), QStringLiteral("/System/Info/Public"), QVariantMap(), QByteArray(),
                [this, username, password](const QString &, const QVariant &info) {
        if (info.isValid()) {
            const QVariantMap map = info.toMap();
            m_serverName = map.value(QStringLiteral("ServerName")).toString();
            m_serverVersion = map.value(QStringLiteral("Version")).toString();
            emit serverInfoChanged();
        }
        QJsonObject body;
        body.insert(QStringLiteral("Username"), username);
        body.insert(QStringLiteral("Pw"), password);
        requestJson(QStringLiteral("POST"), QStringLiteral("/Users/AuthenticateByName"), QVariantMap(),
                    QJsonDocument(body).toJson(QJsonDocument::Compact),
                    [this, username](const QString &error, const QVariant &data) {
            setBusy(false);
            if (!error.isEmpty()) {
                emit loginFailed(error);
                return;
            }
            const QVariantMap map = data.toMap();
            const QString token = map.value(QStringLiteral("AccessToken")).toString();
            const QVariantMap user = map.value(QStringLiteral("User")).toMap();
            if (token.isEmpty() || user.isEmpty()) {
                emit loginFailed(QStringLiteral("Unexpected server response"));
                return;
            }
            m_token = token;
            m_userId = user.value(QStringLiteral("Id")).toString();
            const QString name = user.value(QStringLiteral("Name")).toString();
            m_username = name.isEmpty() ? username : name;

            QSettings settings(settingsPath(), QSettings::IniFormat);
            settings.setValue(QStringLiteral("serverUrl"), m_serverUrl);
            settings.setValue(QStringLiteral("userId"), m_userId);
            settings.setValue(QStringLiteral("username"), m_username);
            settings.setValue(QStringLiteral("token"), m_token);
            settings.sync();

            emit sessionChanged();
            emit loginSucceeded();
        });
    });
}

void JellyfinClient::logout()
{
    m_token.clear();
    m_userId.clear();
    m_username.clear();
    m_serverName.clear();
    m_serverVersion.clear();
    QSettings settings(settingsPath(), QSettings::IniFormat);
    settings.remove(QStringLiteral("serverUrl"));
    settings.remove(QStringLiteral("userId"));
    settings.remove(QStringLiteral("username"));
    settings.remove(QStringLiteral("token"));
    settings.sync();
    m_serverUrl.clear();
    emit sessionChanged();
    emit serverInfoChanged();
}

void JellyfinClient::restoreSession()
{
    QSettings settings(settingsPath(), QSettings::IniFormat);
    m_serverUrl = settings.value(QStringLiteral("serverUrl")).toString();
    m_userId = settings.value(QStringLiteral("userId")).toString();
    m_username = settings.value(QStringLiteral("username")).toString();
    m_token = settings.value(QStringLiteral("token")).toString();
    emit sessionChanged();

    if (!ready())
        return;

    requestJson(QStringLiteral("GET"), QStringLiteral("/System/Info/Public"), QVariantMap(), QByteArray(),
                [this](const QString &, const QVariant &info) {
        if (info.isValid()) {
            const QVariantMap map = info.toMap();
            m_serverName = map.value(QStringLiteral("ServerName")).toString();
            m_serverVersion = map.value(QStringLiteral("Version")).toString();
            emit serverInfoChanged();
        }
    });

    // Validate the stored token; only drop the session on auth errors,
    // never on transient network failures.
    requestJson(QStringLiteral("GET"), QStringLiteral("/Users/%1").arg(m_userId), QVariantMap(), QByteArray(),
                [this](const QString &error, const QVariant &) {
        if (error.startsWith(QStringLiteral("HTTP 401")) || error.startsWith(QStringLiteral("HTTP 403")))
            logout();
    });
}

QString JellyfinClient::imageUrl(const QString &itemId, const QString &imageType, int maxWidth, const QString &tag) const
{
    if (m_serverUrl.isEmpty() || itemId.isEmpty())
        return QString();
    QString url = QStringLiteral("%1/Items/%2/Images/%3?maxWidth=%4&quality=90")
                      .arg(m_serverUrl, itemId,
                           imageType.isEmpty() ? QStringLiteral("Primary") : imageType)
                      .arg(maxWidth > 0 ? maxWidth : 480);
    if (!tag.isEmpty())
        url += QStringLiteral("&tag=%1").arg(tag);
    if (!m_token.isEmpty())
        url += QStringLiteral("&api_key=%1").arg(m_token);
    return url;
}

QString JellyfinClient::videoUrl(const QString &itemId, const QString &mediaSourceId) const
{
    if (m_serverUrl.isEmpty() || itemId.isEmpty())
        return QString();
    QString url;
    if (m_transcode) {
        // H.264/AAC in MP4: safest for the device GStreamer pipeline.
        url = QStringLiteral("%1/Videos/%2/stream.mp4?static=false&videoCodec=h264&audioCodec=aac")
                  .arg(m_serverUrl, itemId);
    } else {
        url = QStringLiteral("%1/Videos/%2/stream?static=true").arg(m_serverUrl, itemId);
    }
    if (!mediaSourceId.isEmpty())
        url += QStringLiteral("&mediaSourceId=%1").arg(mediaSourceId);
    if (!m_token.isEmpty())
        url += QStringLiteral("&api_key=%1").arg(m_token);
    return url;
}

QString JellyfinClient::audioUrl(const QString &itemId, const QString &mediaSourceId) const
{
    if (m_serverUrl.isEmpty() || itemId.isEmpty())
        return QString();
    QString url = QStringLiteral("%1/Audio/%2/universal?UserId=%3&MaxStreamingBitrate=320000&Container=mp3,aac,mp4&AudioCodec=aac,mp3")
                      .arg(m_serverUrl, itemId, m_userId);
    if (!mediaSourceId.isEmpty())
        url += QStringLiteral("&MediaSourceId=%1").arg(mediaSourceId);
    if (!m_token.isEmpty())
        url += QStringLiteral("&api_key=%1").arg(m_token);
    return url;
}

void JellyfinClient::report(const QString &path, const QString &itemId, const QString &mediaSourceId,
                            qint64 positionTicks, bool paused)
{
    if (!ready())
        return;
    QJsonObject body;
    body.insert(QStringLiteral("ItemId"), itemId);
    if (!mediaSourceId.isEmpty())
        body.insert(QStringLiteral("MediaSourceId"), mediaSourceId);
    body.insert(QStringLiteral("PositionTicks"), positionTicks);
    body.insert(QStringLiteral("IsPaused"), paused);
    body.insert(QStringLiteral("PlayMethod"), m_transcode ? QStringLiteral("Transcode") : QStringLiteral("DirectPlay"));
    body.insert(QStringLiteral("CanSeek"), true);
    requestJson(QStringLiteral("POST"), path, QVariantMap(),
                QJsonDocument(body).toJson(QJsonDocument::Compact), nullptr);
}

void JellyfinClient::reportStart(const QString &itemId, const QString &mediaSourceId, qint64 positionTicks)
{
    report(QStringLiteral("/Sessions/Playing"), itemId, mediaSourceId, positionTicks, false);
}

void JellyfinClient::reportProgress(const QString &itemId, const QString &mediaSourceId, qint64 positionTicks, bool paused)
{
    report(QStringLiteral("/Sessions/Playing/Progress"), itemId, mediaSourceId, positionTicks, paused);
}

void JellyfinClient::reportStopped(const QString &itemId, const QString &mediaSourceId, qint64 positionTicks)
{
    report(QStringLiteral("/Sessions/Playing/Stopped"), itemId, mediaSourceId, positionTicks, false);
}

void JellyfinClient::setDisplayBlanking(bool prevent)
{
    QDBusInterface mce(QStringLiteral("com.nokia.mce"),
                       QStringLiteral("/com/nokia/mce/request"),
                       QStringLiteral("com.nokia.mce.request"),
                       QDBusConnection::sessionBus(), this);
    mce.asyncCall(prevent ? QStringLiteral("req_display_blanking_pause")
                          : QStringLiteral("req_display_cancel_blanking_pause"));
}