#pragma once

#include <mpvabstractitem.h>

#include <QString>
#include <QStringList>
#include <QVariant>
#include <QtQml/qqmlregistration.h>

class MpvVideoItem : public MpvAbstractItem
{
    Q_OBJECT
    QML_NAMED_ELEMENT(MpvVideoItem)

    Q_PROPERTY(QString source READ source WRITE setSource NOTIFY sourceChanged)
    Q_PROPERTY(bool backendReady READ backendReady NOTIFY backendReadyChanged)
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    Q_PROPERTY(bool playing READ playing NOTIFY playingChanged)
    Q_PROPERTY(double position READ position NOTIFY positionChanged)
    Q_PROPERTY(double duration READ duration NOTIFY durationChanged)
    Q_PROPERTY(QString title READ title NOTIFY titleChanged)
    Q_PROPERTY(QString errorString READ errorString NOTIFY errorStringChanged)
    Q_PROPERTY(double volume READ volume WRITE setVolume NOTIFY volumeChanged)
    Q_PROPERTY(double videoAspect READ videoAspect NOTIFY videoAspectChanged)
    Q_PROPERTY(bool cropToFill READ cropToFill WRITE setCropToFill NOTIFY cropToFillChanged)
    Q_PROPERTY(int playlistIndex READ playlistIndex NOTIFY playlistIndexChanged)
    Q_PROPERTY(int playlistCount READ playlistCount NOTIFY playlistCountChanged)

public:
    explicit MpvVideoItem(QQuickItem *parent = nullptr);

    QString source() const;
    void setSource(const QString &source);

    bool backendReady() const;
    bool active() const;
    bool loading() const;
    bool playing() const;
    double position() const;
    double duration() const;
    QString title() const;
    QString errorString() const;
    double volume() const;
    void setVolume(double volume);
    double videoAspect() const;
    bool cropToFill() const;
    void setCropToFill(bool cropToFill);
    int playlistIndex() const;
    int playlistCount() const;

    Q_INVOKABLE void load(const QString &source);
    Q_INVOKABLE void loadAt(const QString &source, double seconds);
    Q_INVOKABLE void loadPlaylist(const QStringList &sources, int startIndex = 0,
                                  double startSeconds = 0.0, bool autoplay = true);
    Q_INVOKABLE void appendSource(const QString &source);
    Q_INVOKABLE void playPlaylistIndex(int index);
    Q_INVOKABLE void removePlaylistIndex(int index);
    Q_INVOKABLE void movePlaylistIndex(int from, int to);
    Q_INVOKABLE void playlistNext();
    Q_INVOKABLE void playlistPrevious();
    Q_INVOKABLE void play();
    Q_INVOKABLE void pause();
    Q_INVOKABLE void togglePause();
    Q_INVOKABLE void seek(double seconds);
    Q_INVOKABLE void stop();

Q_SIGNALS:
    void sourceChanged();
    void backendReadyChanged();
    void activeChanged();
    void loadingChanged();
    void playingChanged();
    void positionChanged();
    void durationChanged();
    void titleChanged();
    void errorStringChanged();
    void volumeChanged();
    void videoAspectChanged();
    void cropToFillChanged();
    void playlistIndexChanged();
    void playlistCountChanged();
    void mediaLoaded();
    void loadFailed(const QString &message);

private Q_SLOTS:
    void handleReady();
    void handleFileStarted();
    void handleFileLoaded();
    void handlePropertyChanged(const QString &property, const QVariant &value);
    void handleEndFile(const QString &reason);

private:
    void loadCurrentSource(double startSeconds = 0.0, bool autoplay = true);
    void setActiveState(bool value);
    void setLoadingState(bool value);
    void setError(const QString &value);
    static QStringList normalizedSources(const QStringList &sources);

    QString m_source;
    QString m_title;
    QString m_errorString;
    bool m_backendReady{false};
    bool m_rendererReady{false};
    bool m_rendererSuspended{false};
    bool m_active{false};
    bool m_loading{false};
    bool m_playing{false};
    bool m_pauseAfterLoad{false};
    double m_position{0.0};
    double m_duration{0.0};
    double m_volume{1.0};
    double m_videoAspect{16.0 / 9.0};
    bool m_cropToFill{false};
    double m_pendingSeek{-1.0};
    int m_pendingSeekIndex{-1};
    int m_playlistIndex{-1};
    int m_playlistCount{0};
};
