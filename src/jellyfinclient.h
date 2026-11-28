#ifndef JELLYFINCLIENT_H
#define JELLYFINCLIENT_H

#include <QJSValue>
#include <QJSEngine>
#include <QMediaPlayer>
#include <QNetworkAccessManager>
#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantMap>

#include <functional>

// Thin asynchronous client for the Jellyfin REST API.
// All network activity happens on the main thread (Sailfish requirement).
class JellyfinClient : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString serverUrl READ serverUrl NOTIFY sessionChanged)
    Q_PROPERTY(QString username READ username NOTIFY sessionChanged)
    Q_PROPERTY(QString userId READ userId NOTIFY sessionChanged)
    Q_PROPERTY(QString serverName READ serverName NOTIFY serverInfoChanged)
    Q_PROPERTY(QString serverVersion READ serverVersion NOTIFY serverInfoChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY sessionChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(bool transcode READ transcode WRITE setTranscode NOTIFY transcodeChanged)
    Q_PROPERTY(bool autoAdvance READ autoAdvance WRITE setAutoAdvance NOTIFY autoAdvanceChanged)
    Q_PROPERTY(bool directPlay READ directPlay WRITE setDirectPlay NOTIFY directPlayChanged)
    Q_PROPERTY(bool preferHls READ preferHls WRITE setPreferHls NOTIFY preferHlsChanged)
    Q_PROPERTY(QString version READ version CONSTANT)

    // Global audio session: keeps playing across pages and while covered.
    Q_PROPERTY(QString audioItemId READ audioItemId NOTIFY audioMetaChanged)
    Q_PROPERTY(QString audioTitle READ audioTitle NOTIFY audioMetaChanged)
    Q_PROPERTY(QString audioArtist READ audioArtist NOTIFY audioMetaChanged)
    Q_PROPERTY(QString audioAlbumId READ audioAlbumId NOTIFY audioMetaChanged)
    Q_PROPERTY(bool audioActive READ audioActive NOTIFY audioMetaChanged)
    Q_PROPERTY(int audioState READ audioState NOTIFY audioStateChanged)
    Q_PROPERTY(qint64 audioPosition READ audioPosition NOTIFY audioPositionChanged)
    Q_PROPERTY(qint64 audioDuration READ audioDuration NOTIFY audioDurationChanged)
    Q_PROPERTY(QVariantList audioQueue READ audioQueue NOTIFY audioQueueChanged)
    Q_PROPERTY(int audioQueueIndex READ audioQueueIndex NOTIFY audioQueueChanged)

    // Video session bridge: the player page owns the media pipeline; these
    // properties let the cover show/control it while the app is covered.
    Q_PROPERTY(QString videoTitle READ videoTitle NOTIFY videoSessionChanged)
    Q_PROPERTY(QString videoArtUrl READ videoArtUrl NOTIFY videoSessionChanged)
    Q_PROPERTY(bool videoActive READ videoActive NOTIFY videoSessionChanged)
    Q_PROPERTY(int videoState READ videoState NOTIFY videoSessionChanged)
    Q_PROPERTY(qint64 videoPosition READ videoPosition NOTIFY videoSessionChanged)
    Q_PROPERTY(qint64 videoDuration READ videoDuration NOTIFY videoSessionChanged)
    Q_PROPERTY(bool videoHasNext READ videoHasNext NOTIFY videoSessionChanged)
    Q_PROPERTY(bool videoHasPrevious READ videoHasPrevious NOTIFY videoSessionChanged)

public:
    explicit JellyfinClient(QObject *parent = nullptr);

    QString serverUrl() const { return m_serverUrl; }
    QString username() const { return m_username; }
    QString userId() const { return m_userId; }
    QString serverName() const { return m_serverName; }
    QString serverVersion() const { return m_serverVersion; }
    bool ready() const { return !m_token.isEmpty() && !m_userId.isEmpty(); }
    bool busy() const { return m_busy; }
    bool transcode() const { return m_transcode; }
    void setTranscode(bool value);
    bool autoAdvance() const { return m_autoAdvance; }
    void setAutoAdvance(bool value);
    bool directPlay() const { return m_directPlay; }
    void setDirectPlay(bool value);
    bool preferHls() const { return m_preferHls; }
    void setPreferHls(bool value);
    QString version() const;

    void setEngine(QJSEngine *engine) { m_engine = engine; }

    Q_INVOKABLE void login(const QString &serverUrl, const QString &username, const QString &password);
    Q_INVOKABLE void logout();
    Q_INVOKABLE void restoreSession();

    // Generic GET against the API; callback(errorOrNull, parsedJson).
    Q_INVOKABLE void get(const QString &path, const QVariantMap &query, const QJSValue &callback);
    Q_INVOKABLE void setPlayed(const QString &itemId, bool played, const QJSValue &callback);

    Q_INVOKABLE QString imageUrl(const QString &itemId, const QString &imageType, int maxWidth, const QString &tag) const;
    Q_INVOKABLE QString videoUrl(const QString &itemId, const QString &mediaSourceId) const;
    Q_INVOKABLE QString videoUrl(const QString &itemId, const QString &mediaSourceId,
                                 int audioStreamIndex, qint64 startTimeTicks) const;
    Q_INVOKABLE QString videoUrlStatic(const QString &itemId, const QString &mediaSourceId) const;
    Q_INVOKABLE QString audioUrl(const QString &itemId, const QString &mediaSourceId) const;
    Q_INVOKABLE void getText(const QString &path, const QJSValue &callback);
    Q_INVOKABLE void getPlaybackInfo(const QString &itemId, int audioStreamIndex,
                                     int subtitleStreamIndex, qint64 startTimeTicks,
                                     bool forceTranscode, const QJSValue &callback);
    Q_INVOKABLE void setPlaybackContext(const QString &playSessionId, const QString &playMethod);
    Q_INVOKABLE QString absoluteUrl(const QString &url) const;

    Q_INVOKABLE void reportStart(const QString &itemId, const QString &mediaSourceId, qint64 positionTicks);
    Q_INVOKABLE void reportProgress(const QString &itemId, const QString &mediaSourceId, qint64 positionTicks, bool paused);
    Q_INVOKABLE void reportStopped(const QString &itemId, const QString &mediaSourceId, qint64 positionTicks);

    // Keep the display on while playing (mce D-Bus, no extra QML imports).
    Q_INVOKABLE void setDisplayBlanking(bool prevent);

    // Global audio session controls.
    Q_INVOKABLE void playAudio(const QString &itemId, const QString &mediaSourceId,
                               const QString &title, const QString &artist,
                               const QString &albumId, qint64 positionTicks);
    Q_INVOKABLE void toggleAudio();
    Q_INVOKABLE void stopAudio();
    Q_INVOKABLE void seekAudio(qint64 positionMs);
    Q_INVOKABLE void playAudioQueue(const QVariantList &items, int index);
    Q_INVOKABLE void playAudioQueueAt(const QVariantList &items, int index, qint64 positionTicks);
    Q_INVOKABLE void nextAudio();
    Q_INVOKABLE void previousAudio();

    QVariantList audioQueue() const { return m_audioQueue; }
    int audioQueueIndex() const { return m_audioQueueIndex; }

    QString videoTitle() const { return m_videoTitle; }
    QString videoArtUrl() const { return m_videoArtUrl; }
    bool videoActive() const { return m_videoActive; }
    int videoState() const { return m_videoState; }
    qint64 videoPosition() const { return m_videoPosition; }
    qint64 videoDuration() const { return m_videoDuration; }
    bool videoHasNext() const { return m_videoHasNext; }
    bool videoHasPrevious() const { return m_videoHasPrevious; }

    Q_INVOKABLE void updateVideoSession(const QString &title, const QString &artUrl,
                                        bool active, int state,
                                        qint64 position, qint64 duration,
                                        bool hasNext, bool hasPrevious);
    Q_INVOKABLE void requestVideoToggle() { emit videoToggleRequested(); }
    Q_INVOKABLE void requestVideoNext() { emit videoNextRequested(); }
    Q_INVOKABLE void requestVideoPrevious() { emit videoPreviousRequested(); }
    Q_INVOKABLE void requestVideoStop() { emit videoStopRequested(); }

    QString audioItemId() const { return m_audioItemId; }
    QString audioTitle() const { return m_audioTitle; }
    QString audioArtist() const { return m_audioArtist; }
    QString audioAlbumId() const { return m_audioAlbumId; }
    bool audioActive() const { return !m_audioItemId.isEmpty(); }
    int audioState() const;
    qint64 audioPosition() const;
    qint64 audioDuration() const;
    QString audioErrorText() const { return m_audioErrorText; }

    // C++-level request used by the selftest and by get().
    void requestJson(const QString &method, const QString &path, const QVariantMap &query,
                     const QByteArray &body, std::function<void(const QString &, const QVariant &)> done);
    void requestPlaybackInfo(const QString &itemId, int audioStreamIndex,
                             int subtitleStreamIndex, qint64 startTimeTicks,
                             bool forceTranscode,
                             std::function<void(const QString &, const QVariantMap &)> done);

signals:
    void sessionChanged();
    void serverInfoChanged();
    void busyChanged();
    void transcodeChanged();
    void autoAdvanceChanged();
    void directPlayChanged();
    void preferHlsChanged();
    void loginSucceeded();
    void loginFailed(const QString &message);
    void audioMetaChanged();
    void audioStateChanged();
    void audioPositionChanged();
    void audioDurationChanged();
    void audioQueueChanged();
    void audioError(const QString &message);
    void videoSessionChanged();
    void videoToggleRequested();
    void videoNextRequested();
    void videoPreviousRequested();
    void videoStopRequested();

private:
    void setBusy(bool value);
    QByteArray authHeader() const;
    void callCallback(const QJSValue &callback, const QString &error, const QVariant &data);
    void report(const QString &path, const QString &itemId, const QString &mediaSourceId,
                qint64 positionTicks, bool paused);

    QNetworkAccessManager *m_nam;
    QJSEngine *m_engine = nullptr;
    QMediaPlayer *m_audio;
    QTimer *m_audioProgressTimer;
    QString m_audioItemId;
    QString m_audioMediaSourceId;
    QString m_audioTitle;
    QString m_audioArtist;
    QString m_audioAlbumId;
    qint64 m_audioStartTicks = 0;
    bool m_audioReported = false;
    QString m_audioErrorText;
    QString m_playSessionId;
    QString m_playMethod = QStringLiteral("DirectPlay");
    QVariantList m_audioQueue;
    int m_audioQueueIndex = -1;
    QString m_videoTitle;
    QString m_videoArtUrl;
    bool m_videoActive = false;
    int m_videoState = 0;
    qint64 m_videoPosition = 0;
    qint64 m_videoDuration = 0;
    bool m_videoHasNext = false;
    bool m_videoHasPrevious = false;

    QVariantMap normalizeAudioItem(const QVariantMap &raw) const;
    void playQueueIndex(int index, qint64 positionTicks = 0);
    QString m_serverUrl;
    QString m_username;
    QString m_userId;
    QString m_token;
    QString m_deviceId;
    QString m_serverName;
    QString m_serverVersion;
    bool m_busy = false;
    bool m_transcode = false;
    bool m_autoAdvance = true;
    bool m_directPlay = false;
    bool m_preferHls = false;
};

#endif // JELLYFINCLIENT_H