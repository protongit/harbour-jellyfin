#ifndef JELLYFINCLIENT_H
#define JELLYFINCLIENT_H

#include <QJSValue>
#include <QJSEngine>
#include <QNetworkAccessManager>
#include <QObject>
#include <QString>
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
    Q_PROPERTY(QString version READ version CONSTANT)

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
    Q_INVOKABLE QString audioUrl(const QString &itemId, const QString &mediaSourceId) const;

    Q_INVOKABLE void reportStart(const QString &itemId, const QString &mediaSourceId, qint64 positionTicks);
    Q_INVOKABLE void reportProgress(const QString &itemId, const QString &mediaSourceId, qint64 positionTicks, bool paused);
    Q_INVOKABLE void reportStopped(const QString &itemId, const QString &mediaSourceId, qint64 positionTicks);

    // Keep the display on while playing (mce D-Bus, no extra QML imports).
    Q_INVOKABLE void setDisplayBlanking(bool prevent);

    // C++-level request used by the selftest and by get().
    void requestJson(const QString &method, const QString &path, const QVariantMap &query,
                     const QByteArray &body, std::function<void(const QString &, const QVariant &)> done);

signals:
    void sessionChanged();
    void serverInfoChanged();
    void busyChanged();
    void transcodeChanged();
    void loginSucceeded();
    void loginFailed(const QString &message);

private:
    void setBusy(bool value);
    QByteArray authHeader() const;
    void callCallback(const QJSValue &callback, const QString &error, const QVariant &data);
    void report(const QString &path, const QString &itemId, const QString &mediaSourceId,
                qint64 positionTicks, bool paused);

    QNetworkAccessManager *m_nam;
    QJSEngine *m_engine = nullptr;
    QString m_serverUrl;
    QString m_username;
    QString m_userId;
    QString m_token;
    QString m_deviceId;
    QString m_serverName;
    QString m_serverVersion;
    bool m_busy = false;
    bool m_transcode = false;
};

#endif // JELLYFINCLIENT_H