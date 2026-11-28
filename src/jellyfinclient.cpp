#include "jellyfinclient.h"

#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusPendingCall>
#include <QBuffer>
#include <QCoreApplication>
#include <QMediaContent>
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
const QString kClientVersion = QStringLiteral("0.6.3");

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
    , m_audio(new QMediaPlayer(this, QMediaPlayer::StreamPlayback))
    , m_audioProgressTimer(new QTimer(this))
{
    QSettings settings(settingsPath(), QSettings::IniFormat);
    m_deviceId = settings.value(QStringLiteral("deviceId")).toString();
    if (m_deviceId.isEmpty()) {
        m_deviceId = QUuid::createUuid().toString();
        settings.setValue(QStringLiteral("deviceId"), m_deviceId);
    }
    m_transcode = settings.value(QStringLiteral("transcode"), false).toBool();
    m_autoAdvance = settings.value(QStringLiteral("autoAdvance"), true).toBool();
    m_directPlay = settings.value(QStringLiteral("directPlay"), false).toBool();
    m_preferHls = settings.value(QStringLiteral("preferHls"), false).toBool();

    m_audio->setNotifyInterval(1000);
    m_audioProgressTimer->setInterval(10000);
    connect(m_audioProgressTimer, &QTimer::timeout, this, [this]() {
        if (audioActive())
            reportProgress(m_audioItemId, m_audioMediaSourceId,
                           m_audio->position() * 10000,
                           m_audio->state() == QMediaPlayer::PausedState);
    });
    connect(m_audio, &QMediaPlayer::stateChanged, this, [this](QMediaPlayer::State state) {
        if (state == QMediaPlayer::PlayingState) {
            m_audioProgressTimer->start();
            if (!m_audioReported && audioActive()) {
                m_audioReported = true;
                reportStart(m_audioItemId, m_audioMediaSourceId, m_audio->position() * 10000);
            }
        } else {
            m_audioProgressTimer->stop();
        }
        emit audioStateChanged();
    });
    connect(m_audio, &QMediaPlayer::positionChanged, this, [this]() {
        emit audioPositionChanged();
    });
    connect(m_audio, &QMediaPlayer::durationChanged, this, [this]() {
        emit audioDurationChanged();
    });
    connect(m_audio, &QMediaPlayer::mediaStatusChanged, this, [this](QMediaPlayer::MediaStatus status) {
        if (status == QMediaPlayer::LoadedMedia && m_audioStartTicks > 0) {
            m_audio->setPosition(m_audioStartTicks / 10000);
            m_audioStartTicks = 0;
        }
        if (status == QMediaPlayer::EndOfMedia && audioActive()) {
            reportStopped(m_audioItemId, m_audioMediaSourceId, m_audio->duration() * 10000);
            m_audioReported = false;
            if (m_autoAdvance && m_audioQueueIndex + 1 < m_audioQueue.size())
                nextAudio();
        }
    });
    connect(m_audio, static_cast<void (QMediaPlayer::*)(QMediaPlayer::Error)>(&QMediaPlayer::error),
            this, [this](QMediaPlayer::Error) {
        m_audioErrorText = m_audio->errorString();
        emit audioError(m_audioErrorText);
    });
    connect(qApp, &QCoreApplication::aboutToQuit, this, [this]() {
        if (audioActive())
            stopAudio();
    });
}

int JellyfinClient::audioState() const
{
    switch (m_audio->state()) {
    case QMediaPlayer::PlayingState: return 1;
    case QMediaPlayer::PausedState: return 2;
    default: return 0;
    }
}

qint64 JellyfinClient::audioPosition() const
{
    return m_audio->position();
}

qint64 JellyfinClient::audioDuration() const
{
    return m_audio->duration();
}

QVariantMap JellyfinClient::normalizeAudioItem(const QVariantMap &raw) const
{
    QVariantMap n;
    n.insert(QStringLiteral("Id"), raw.value(QStringLiteral("Id")));
    n.insert(QStringLiteral("Name"), raw.value(QStringLiteral("Name")));
    QStringList artists;
    const QVariantList artistList = raw.value(QStringLiteral("Artists")).toList();
    for (const QVariant &a : artistList)
        artists << a.toString();
    n.insert(QStringLiteral("ArtistText"), artists.join(QStringLiteral(", ")));
    n.insert(QStringLiteral("AlbumId"), raw.value(QStringLiteral("AlbumId")));
    const QVariantList sources = raw.value(QStringLiteral("MediaSources")).toList();
    n.insert(QStringLiteral("MediaSourceId"),
             sources.isEmpty() ? QVariant() : sources.first().toMap().value(QStringLiteral("Id")));
    return n;
}

void JellyfinClient::playAudioQueue(const QVariantList &items, int index)
{
    playAudioQueueAt(items, index, 0);
}

void JellyfinClient::playAudioQueueAt(const QVariantList &items, int index, qint64 positionTicks)
{
    if (items.isEmpty())
        return;
    QVariantList queue;
    for (const QVariant &it : items)
        queue.append(normalizeAudioItem(it.toMap()));
    m_audioQueue = queue;
    m_audioQueueIndex = qBound(0, index, queue.size() - 1);
    emit audioQueueChanged();
    playQueueIndex(m_audioQueueIndex, positionTicks);
}

void JellyfinClient::playQueueIndex(int index, qint64 positionTicks)
{
    if (index < 0 || index >= m_audioQueue.size())
        return;
    const QVariantMap n = m_audioQueue.at(index).toMap();
    m_audioQueueIndex = index;
    emit audioQueueChanged();

    const QString itemId = n.value(QStringLiteral("Id")).toString();
    if (itemId.isEmpty())
        return;
    if (audioActive() && m_audioItemId != itemId)
        reportStopped(m_audioItemId, m_audioMediaSourceId, m_audio->position() * 10000);

    m_audioItemId = itemId;
    m_audioMediaSourceId = n.value(QStringLiteral("MediaSourceId")).toString();
    m_audioTitle = n.value(QStringLiteral("Name")).toString();
    m_audioArtist = n.value(QStringLiteral("ArtistText")).toString();
    m_audioAlbumId = n.value(QStringLiteral("AlbumId")).toString();
    m_audioStartTicks = positionTicks;
    m_audioReported = false;
    emit audioMetaChanged();

    m_audio->setMedia(QMediaContent(QUrl(audioUrl(itemId, m_audioMediaSourceId))));
    m_audio->play();
}

void JellyfinClient::playAudio(const QString &itemId, const QString &mediaSourceId,
                               const QString &title, const QString &artist,
                               const QString &albumId, qint64 positionTicks)
{
    if (itemId.isEmpty())
        return;
    QVariantMap raw;
    raw.insert(QStringLiteral("Id"), itemId);
    raw.insert(QStringLiteral("Name"), title);
    raw.insert(QStringLiteral("Artists"), artist.split(QStringLiteral(", ")));
    raw.insert(QStringLiteral("AlbumId"), albumId);
    QVariantMap source;
    source.insert(QStringLiteral("Id"), mediaSourceId);
    raw.insert(QStringLiteral("MediaSources"), QVariantList() << source);
    playAudioQueueAt(QVariantList() << raw, 0, positionTicks);
}

void JellyfinClient::nextAudio()
{
    if (m_audioQueueIndex + 1 < m_audioQueue.size())
        playQueueIndex(m_audioQueueIndex + 1);
}

void JellyfinClient::previousAudio()
{
    if (m_audioQueueIndex > 0)
        playQueueIndex(m_audioQueueIndex - 1);
}

void JellyfinClient::toggleAudio()
{
    if (!audioActive())
        return;
    if (m_audio->state() == QMediaPlayer::PlayingState)
        m_audio->pause();
    else
        m_audio->play();
}

void JellyfinClient::stopAudio()
{
    if (audioActive())
        reportStopped(m_audioItemId, m_audioMediaSourceId, m_audio->position() * 10000);
    m_audioProgressTimer->stop();
    m_audio->stop();
    m_audio->setMedia(QMediaContent());
    m_audioItemId.clear();
    m_audioMediaSourceId.clear();
    m_audioTitle.clear();
    m_audioArtist.clear();
    m_audioAlbumId.clear();
    m_audioReported = false;
    m_audioQueue.clear();
    m_audioQueueIndex = -1;
    emit audioMetaChanged();
    emit audioStateChanged();
    emit audioQueueChanged();
}

void JellyfinClient::seekAudio(qint64 positionMs)
{
    if (audioActive())
        m_audio->setPosition(positionMs);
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

void JellyfinClient::updateVideoSession(const QString &title, const QString &artUrl,
                                        bool active, int state,
                                        qint64 position, qint64 duration,
                                        bool hasNext, bool hasPrevious)
{
    m_videoTitle = title;
    m_videoArtUrl = artUrl;
    m_videoActive = active;
    m_videoState = state;
    m_videoPosition = position;
    m_videoDuration = duration;
    m_videoHasNext = hasNext;
    m_videoHasPrevious = hasPrevious;
    emit videoSessionChanged();
}

void JellyfinClient::setAutoAdvance(bool value)
{
    if (m_autoAdvance == value)
        return;
    m_autoAdvance = value;
    QSettings settings(settingsPath(), QSettings::IniFormat);
    settings.setValue(QStringLiteral("autoAdvance"), m_autoAdvance);
    emit autoAdvanceChanged();
}

void JellyfinClient::setDirectPlay(bool value)
{
    if (m_directPlay == value)
        return;
    m_directPlay = value;
    QSettings settings(settingsPath(), QSettings::IniFormat);
    settings.setValue(QStringLiteral("directPlay"), m_directPlay);
    emit directPlayChanged();
}

void JellyfinClient::setPreferHls(bool value)
{
    if (m_preferHls == value)
        return;
    m_preferHls = value;
    QSettings settings(settingsPath(), QSettings::IniFormat);
    settings.setValue(QStringLiteral("preferHls"), m_preferHls);
    emit preferHlsChanged();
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
    return videoUrl(itemId, mediaSourceId, -1, 0);
}

QString JellyfinClient::videoUrl(const QString &itemId, const QString &mediaSourceId,
                                 int audioStreamIndex, qint64 startTimeTicks) const
{
    if (m_serverUrl.isEmpty() || itemId.isEmpty())
        return QString();
    QString url;
    if (m_transcode) {
        // Full H.264/AAC transcode: safest for unsupported video codecs.
        url = QStringLiteral("%1/Videos/%2/stream.mp4?static=false&videoCodec=h264&audioCodec=aac")
                  .arg(m_serverUrl, itemId);
    } else {
        // Remux: copy the video stream, convert audio to AAC. Fixes silent
        // playback when the source audio codec (AC3/EAC3/...) is unsupported.
        url = QStringLiteral("%1/Videos/%2/stream.mp4?static=false&AllowVideoStreamCopy=true&AllowAudioStreamCopy=false&audioCodec=aac")
                  .arg(m_serverUrl, itemId);
    }
    if (audioStreamIndex >= 0)
        url += QStringLiteral("&AudioStreamIndex=%1").arg(audioStreamIndex);
    if (startTimeTicks > 0)
        url += QStringLiteral("&StartTimeTicks=%1").arg(startTimeTicks);
    if (!mediaSourceId.isEmpty())
        url += QStringLiteral("&mediaSourceId=%1").arg(mediaSourceId);
    if (!m_token.isEmpty())
        url += QStringLiteral("&api_key=%1").arg(m_token);
    return url;
}

void JellyfinClient::setPlaybackContext(const QString &playSessionId, const QString &playMethod)
{
    m_playSessionId = playSessionId;
    m_playMethod = playMethod.isEmpty() ? QStringLiteral("DirectPlay") : playMethod;
}

QString JellyfinClient::absoluteUrl(const QString &url) const
{
    if (url.isEmpty() || url.startsWith(QStringLiteral("http://"))
            || url.startsWith(QStringLiteral("https://")))
        return url;
    return m_serverUrl + url;
}

void JellyfinClient::getPlaybackInfo(const QString &itemId, int audioStreamIndex,
                                     int subtitleStreamIndex, qint64 startTimeTicks,
                                     bool forceTranscode, const QJSValue &callback)
{
    QJSValue cb = callback;
    requestPlaybackInfo(itemId, audioStreamIndex, subtitleStreamIndex, startTimeTicks,
                        forceTranscode,
                        [this, cb](const QString &error, const QVariantMap &out) {
        callCallback(cb, error, out);
    });
}

void JellyfinClient::requestPlaybackInfo(const QString &itemId, int audioStreamIndex,
                                         int subtitleStreamIndex, qint64 startTimeTicks,
                                         bool forceTranscode,
                                         std::function<void(const QString &, const QVariantMap &)> done)
{
    // Device profile modelled on the Jellyfin Android client: direct play for
    // MP4/H.264/AAC, HLS transcode otherwise (GStreamer hlsdemux on Sailfish).
    QJsonObject videoDirect;
    videoDirect.insert(QStringLiteral("Container"), QStringLiteral("mp4,m4v"));
    videoDirect.insert(QStringLiteral("Type"), QStringLiteral("Video"));
    videoDirect.insert(QStringLiteral("VideoCodec"), QStringLiteral("h264"));
    videoDirect.insert(QStringLiteral("AudioCodec"), QStringLiteral("aac,mp3"));

    QJsonObject audioMp3;
    audioMp3.insert(QStringLiteral("Container"), QStringLiteral("mp3"));
    audioMp3.insert(QStringLiteral("Type"), QStringLiteral("Audio"));
    audioMp3.insert(QStringLiteral("AudioCodec"), QStringLiteral("mp3"));
    QJsonObject audioAac;
    audioAac.insert(QStringLiteral("Container"), QStringLiteral("aac"));
    audioAac.insert(QStringLiteral("Type"), QStringLiteral("Audio"));
    audioAac.insert(QStringLiteral("AudioCodec"), QStringLiteral("aac"));
    QJsonObject audioFlac;
    audioFlac.insert(QStringLiteral("Container"), QStringLiteral("flac"));
    audioFlac.insert(QStringLiteral("Type"), QStringLiteral("Audio"));
    audioFlac.insert(QStringLiteral("AudioCodec"), QStringLiteral("flac"));

    QJsonObject hls;
    hls.insert(QStringLiteral("Container"), QStringLiteral("ts"));
    hls.insert(QStringLiteral("Type"), QStringLiteral("Video"));
    hls.insert(QStringLiteral("VideoCodec"), QStringLiteral("h264"));
    hls.insert(QStringLiteral("AudioCodec"), QStringLiteral("aac"));
    hls.insert(QStringLiteral("Protocol"), QStringLiteral("hls"));
    hls.insert(QStringLiteral("Context"), QStringLiteral("Streaming"));
    hls.insert(QStringLiteral("MaxAudioChannels"), QStringLiteral("2"));
    hls.insert(QStringLiteral("MinSegments"), 1);
    hls.insert(QStringLiteral("BreakOnNonKeyFrames"), true);

    QJsonObject httpMp4;
    httpMp4.insert(QStringLiteral("Container"), QStringLiteral("mp4"));
    httpMp4.insert(QStringLiteral("Type"), QStringLiteral("Video"));
    httpMp4.insert(QStringLiteral("VideoCodec"), QStringLiteral("h264"));
    httpMp4.insert(QStringLiteral("AudioCodec"), QStringLiteral("aac"));
    httpMp4.insert(QStringLiteral("Protocol"), QStringLiteral("http"));
    httpMp4.insert(QStringLiteral("Context"), QStringLiteral("Streaming"));
    httpMp4.insert(QStringLiteral("MaxAudioChannels"), QStringLiteral("2"));

    QJsonObject audioTranscode;
    audioTranscode.insert(QStringLiteral("Container"), QStringLiteral("mp3"));
    audioTranscode.insert(QStringLiteral("Type"), QStringLiteral("Audio"));
    audioTranscode.insert(QStringLiteral("AudioCodec"), QStringLiteral("mp3"));
    audioTranscode.insert(QStringLiteral("Protocol"), QStringLiteral("http"));
    audioTranscode.insert(QStringLiteral("Context"), QStringLiteral("Streaming"));
    audioTranscode.insert(QStringLiteral("MaxAudioChannels"), QStringLiteral("2"));

    QJsonObject srt;
    srt.insert(QStringLiteral("Format"), QStringLiteral("srt"));
    srt.insert(QStringLiteral("Method"), QStringLiteral("External"));
    QJsonObject vtt;
    vtt.insert(QStringLiteral("Format"), QStringLiteral("vtt"));
    vtt.insert(QStringLiteral("Method"), QStringLiteral("External"));

    QJsonObject profile;
    profile.insert(QStringLiteral("Name"), QStringLiteral("Sailfish OS"));
    profile.insert(QStringLiteral("MaxStreamingBitrate"), 8000000);
    profile.insert(QStringLiteral("MaxStaticBitrate"), 8000000);
    profile.insert(QStringLiteral("MusicStreamingTranscodingBitrate"), 192000);
    profile.insert(QStringLiteral("DirectPlayProfiles"),
                   QJsonArray() << videoDirect << audioMp3 << audioAac << audioFlac);
    profile.insert(QStringLiteral("TranscodingProfiles"),
                   QJsonArray() << hls << httpMp4 << audioTranscode);
    profile.insert(QStringLiteral("SubtitleProfiles"), QJsonArray() << srt << vtt);

    QJsonObject body;
    body.insert(QStringLiteral("DeviceProfile"), profile);
    body.insert(QStringLiteral("EnableDirectPlay"), !forceTranscode);
    body.insert(QStringLiteral("EnableDirectStream"), !forceTranscode);
    body.insert(QStringLiteral("EnableTranscoding"), true);
    body.insert(QStringLiteral("AllowVideoStreamCopy"), !forceTranscode);
    body.insert(QStringLiteral("AllowAudioStreamCopy"), false);
    body.insert(QStringLiteral("MaxStreamingBitrate"), 8000000);
    if (startTimeTicks > 0)
        body.insert(QStringLiteral("StartTimeTicks"), startTimeTicks);
    if (audioStreamIndex >= 0)
        body.insert(QStringLiteral("AudioStreamIndex"), audioStreamIndex);
    Q_UNUSED(subtitleStreamIndex)

    const QString path = QStringLiteral("/Items/%1/PlaybackInfo").arg(itemId);
    requestJson(QStringLiteral("POST"), path, QVariantMap(),
                QJsonDocument(body).toJson(QJsonDocument::Compact),
                [done](const QString &error, const QVariant &data) {
        QVariantMap out;
        if (error.isEmpty()) {
            const QVariantMap map = data.toMap();
            out.insert(QStringLiteral("PlaySessionId"), map.value(QStringLiteral("PlaySessionId")));
            const QVariantList sources = map.value(QStringLiteral("MediaSources")).toList();
            if (!sources.isEmpty()) {
                const QVariantMap ms = sources.first().toMap();
                out.insert(QStringLiteral("MediaSourceId"), ms.value(QStringLiteral("Id")));
                out.insert(QStringLiteral("SupportsDirectPlay"), ms.value(QStringLiteral("SupportsDirectPlay")));
                out.insert(QStringLiteral("SupportsDirectStream"), ms.value(QStringLiteral("SupportsDirectStream")));
                out.insert(QStringLiteral("SupportsTranscoding"), ms.value(QStringLiteral("SupportsTranscoding")));
                out.insert(QStringLiteral("DirectStreamUrl"), ms.value(QStringLiteral("DirectStreamUrl")));
                out.insert(QStringLiteral("TranscodingUrl"), ms.value(QStringLiteral("TranscodingUrl")));
                out.insert(QStringLiteral("TranscodingSubProtocol"), ms.value(QStringLiteral("TranscodingSubProtocol")));
                out.insert(QStringLiteral("MediaStreams"), ms.value(QStringLiteral("MediaStreams")));
                out.insert(QStringLiteral("Container"), ms.value(QStringLiteral("Container")));
                out.insert(QStringLiteral("RunTimeTicks"), ms.value(QStringLiteral("RunTimeTicks")));
            }
        }
        if (done)
            done(error, out);
    });
}

void JellyfinClient::getText(const QString &path, const QJSValue &callback)
{
    QJSValue cb = callback;
    QUrl url(m_serverUrl + path);
    QUrlQuery urlQuery;
    if (!m_token.isEmpty())
        urlQuery.addQueryItem(QStringLiteral("api_key"), m_token);
    url.setQuery(urlQuery);
    QNetworkRequest request;
    request.setUrl(url);
    request.setRawHeader(QByteArrayLiteral("Authorization"), authHeader());
    QNetworkReply *reply = m_nam->get(request);
    QTimer::singleShot(30000, reply, SLOT(abort()));
    connect(reply, &QNetworkReply::finished, this, [reply, cb, this]() {
        reply->deleteLater();
        QString error;
        if (reply->error() != QNetworkReply::NoError)
            error = reply->errorString();
        const QString text = QString::fromUtf8(reply->readAll());
        if (cb.isCallable()) {
            QJSValue err = error.isEmpty() ? QJSValue(QJSValue::NullValue) : QJSValue(error);
            QJSValue result = m_engine ? m_engine->toScriptValue(text) : QJSValue(text);
            QJSValue c = cb;
            c.call(QJSValueList() << err << result);
        }
    });
}

QString JellyfinClient::videoUrlStatic(const QString &itemId, const QString &mediaSourceId) const
{
    if (m_serverUrl.isEmpty() || itemId.isEmpty())
        return QString();
    QString url = QStringLiteral("%1/Videos/%2/stream?static=true").arg(m_serverUrl, itemId);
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
    // /Audio/universal rejects api_key query auth (header-only), and the
    // GStreamer http source cannot send headers; use /stream endpoints.
    QString url;
    if (m_transcode)
        url = QStringLiteral("%1/Audio/%2/stream.mp3?static=false&audioCodec=mp3").arg(m_serverUrl, itemId);
    else
        url = QStringLiteral("%1/Audio/%2/stream?static=true").arg(m_serverUrl, itemId);
    if (!mediaSourceId.isEmpty())
        url += QStringLiteral("&mediaSourceId=%1").arg(mediaSourceId);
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
    if (!m_playSessionId.isEmpty())
        body.insert(QStringLiteral("PlaySessionId"), m_playSessionId);
    body.insert(QStringLiteral("PositionTicks"), positionTicks);
    body.insert(QStringLiteral("IsPaused"), paused);
    body.insert(QStringLiteral("PlayMethod"), m_playMethod);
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
                       QDBusConnection::systemBus(), this);
    mce.asyncCall(prevent ? QStringLiteral("req_display_blanking_pause")
                          : QStringLiteral("req_display_cancel_blanking_pause"));
}