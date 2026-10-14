#include "mpvvideoitem.hpp"

#include <mpvcontroller.h>

#include <QtGlobal>

#include <algorithm>
#include <cmath>

MpvVideoItem::MpvVideoItem(QQuickItem *parent)
    : MpvAbstractItem(parent)
{
    connect(this, &MpvAbstractItem::ready, this, &MpvVideoItem::handleReady);
    connect(mpvController(), &MpvController::fileStarted,
            this, &MpvVideoItem::handleFileStarted);
    connect(mpvController(), &MpvController::fileLoaded,
            this, &MpvVideoItem::handleFileLoaded);
    connect(mpvController(), &MpvController::propertyChanged,
            this, &MpvVideoItem::handlePropertyChanged);
    connect(mpvController(), &MpvController::endFile,
            this, &MpvVideoItem::handleEndFile);
}

QString MpvVideoItem::source() const { return m_source; }

void MpvVideoItem::setSource(const QString &source)
{
    const QString normalized = source.trimmed();
    if (m_source == normalized)
        return;

    m_source = normalized;
    Q_EMIT sourceChanged();

    if (m_backendReady && !m_source.isEmpty())
        loadCurrentSource();
}

bool MpvVideoItem::backendReady() const { return m_backendReady; }
bool MpvVideoItem::active() const { return m_active; }
bool MpvVideoItem::loading() const { return m_loading; }
bool MpvVideoItem::playing() const { return m_playing; }
double MpvVideoItem::position() const { return m_position; }
double MpvVideoItem::duration() const { return m_duration; }
QString MpvVideoItem::title() const { return m_title; }
QString MpvVideoItem::errorString() const { return m_errorString; }
double MpvVideoItem::volume() const { return m_volume; }
double MpvVideoItem::videoAspect() const { return m_videoAspect; }

bool MpvVideoItem::cropToFill() const { return m_cropToFill; }

void MpvVideoItem::setCropToFill(bool cropToFill)
{
    if (m_cropToFill == cropToFill)
        return;
    m_cropToFill = cropToFill;
    if (m_backendReady) {
        // Keep the source aspect ratio at all times; panscan=1 crops only the
        // overflow needed to fill the render item instead of stretching video.
        setProperty(QStringLiteral("keepaspect"), true);
        setProperty(QStringLiteral("panscan"), m_cropToFill ? 1.0 : 0.0);
    }
    Q_EMIT cropToFillChanged();
}

void MpvVideoItem::setVolume(double volume)
{
    if (!std::isfinite(volume))
        return;
    const double normalized = std::clamp(volume, 0.0, 1.0);
    if (!qFuzzyCompare(normalized + 1.0, m_volume + 1.0)) {
        m_volume = normalized;
        Q_EMIT volumeChanged();
    }
    if (m_backendReady)
        setProperty(QStringLiteral("volume"), normalized * 100.0);
}
int MpvVideoItem::playlistIndex() const { return m_playlistIndex; }
int MpvVideoItem::playlistCount() const { return m_playlistCount; }

void MpvVideoItem::load(const QString &source)
{
    loadAt(source, 0.0);
}

void MpvVideoItem::loadAt(const QString &source, double seconds)
{
    const QString normalized = source.trimmed();
    if (normalized.isEmpty())
        return;

    if (m_source != normalized) {
        m_source = normalized;
        Q_EMIT sourceChanged();
    }

    if (m_backendReady)
        loadCurrentSource(seconds, true);
}

QStringList MpvVideoItem::normalizedSources(const QStringList &sources)
{
    QStringList result;
    result.reserve(std::min<qsizetype>(sources.size(), 64));
    for (const QString &source : sources) {
        const QString normalized = source.trimmed();
        if (!normalized.isEmpty())
            result.push_back(normalized);
        if (result.size() >= 64)
            break;
    }
    return result;
}

void MpvVideoItem::loadPlaylist(const QStringList &sources, int startIndex,
                                double startSeconds, bool autoplay)
{
    if (!m_backendReady)
        return;

    const QStringList bounded = normalizedSources(sources);
    if (bounded.isEmpty())
        return;

    const int maxIndex = static_cast<int>(bounded.size()) - 1;
    const int index = std::clamp(startIndex, 0, maxIndex);
    const double seekTarget = std::isfinite(startSeconds) ? std::max(0.0, startSeconds) : 0.0;

    m_source = bounded.at(index);
    Q_EMIT sourceChanged();
    m_pendingSeek = seekTarget;
    m_pendingSeekIndex = index;
    m_pauseAfterLoad = !autoplay;
    setError(QString());
    setLoadingState(true);

    // Make the requested playback state explicit. mpv preserves pause across
    // loadfile, so a new Play-in-Stage request must not inherit an earlier pause.
    setProperty(QStringLiteral("pause"), !autoplay);

    command({QStringLiteral("loadfile"), bounded.at(0), QStringLiteral("replace")});
    for (int i = 1; i < bounded.size(); ++i)
        command({QStringLiteral("loadfile"), bounded.at(i), QStringLiteral("append")});
    if (index != 0)
        command({QStringLiteral("playlist-play-index"), QString::number(index)});
}

void MpvVideoItem::appendSource(const QString &source)
{
    if (!m_backendReady)
        return;
    const QString normalized = source.trimmed();
    if (!normalized.isEmpty())
        command({QStringLiteral("loadfile"), normalized, QStringLiteral("append")});
}

void MpvVideoItem::playPlaylistIndex(int index)
{
    if (!m_backendReady || index < 0 || (m_playlistCount > 0 && index >= m_playlistCount))
        return;
    command({QStringLiteral("playlist-play-index"), QString::number(index)});
}

void MpvVideoItem::removePlaylistIndex(int index)
{
    if (!m_backendReady || index < 0 || index >= m_playlistCount)
        return;
    command({QStringLiteral("playlist-remove"), QString::number(index)});
}

void MpvVideoItem::movePlaylistIndex(int from, int to)
{
    if (!m_backendReady || from < 0 || to < 0 || from >= m_playlistCount
        || to >= m_playlistCount || from == to)
        return;

    // mpv's destination refers to the target entry before removal. Moving a
    // lower index downward therefore needs the slot after the intended target.
    const int destination = from < to ? std::min(to + 1, m_playlistCount) : to;
    command({QStringLiteral("playlist-move"), QString::number(from), QString::number(destination)});
}

void MpvVideoItem::playlistNext()
{
    if (m_backendReady)
        command({QStringLiteral("playlist-next"), QStringLiteral("weak")});
}

void MpvVideoItem::playlistPrevious()
{
    if (m_backendReady)
        command({QStringLiteral("playlist-prev"), QStringLiteral("weak")});
}

void MpvVideoItem::play()
{
    if (m_backendReady)
        setProperty(QStringLiteral("pause"), false);
}

void MpvVideoItem::pause()
{
    if (m_backendReady)
        setProperty(QStringLiteral("pause"), true);
}

void MpvVideoItem::togglePause()
{
    if (m_backendReady)
        setProperty(QStringLiteral("pause"), m_playing);
}

void MpvVideoItem::seek(double seconds)
{
    if (!m_backendReady || !std::isfinite(seconds))
        return;

    const double target = m_duration > 0.0
        ? std::clamp(seconds, 0.0, m_duration)
        : std::max(0.0, seconds);
    setProperty(QStringLiteral("time-pos"), target);
}

void MpvVideoItem::stop()
{
    if (!m_backendReady)
        return;

    m_pendingSeek = -1.0;
    m_pendingSeekIndex = -1;
    m_pauseAfterLoad = false;
    command({QStringLiteral("stop")});
    setLoadingState(false);
    setActiveState(false);

    if (m_playing) {
        m_playing = false;
        Q_EMIT playingChanged();
    }
    if (m_position != 0.0) {
        m_position = 0.0;
        Q_EMIT positionChanged();
    }
    if (m_duration != 0.0) {
        m_duration = 0.0;
        Q_EMIT durationChanged();
    }
    if (m_playlistIndex != -1) {
        m_playlistIndex = -1;
        Q_EMIT playlistIndexChanged();
    }
    if (m_playlistCount != 0) {
        m_playlistCount = 0;
        Q_EMIT playlistCountChanged();
    }
}

void MpvVideoItem::handleReady()
{
    // MpvQt emits ready() whenever its private renderer-ready flag changes, but
    // the signal carries no value. Its first edge is ready=true, so mirroring
    // each edge here lets Collective distinguish renderer loss from recreation.
    m_rendererReady = !m_rendererReady;

    if (m_backendReady) {
        if (!m_rendererReady) {
            m_rendererSuspended = true;
            return;
        }

        if (m_rendererSuspended) {
            // MpvQt frees mpv_render_context when its QQuickFramebufferObject
            // renderer is destroyed. libmpv then force-disables video while the
            // audio/core timeline keeps running. Re-select the current/default
            // video track after the new render context exists; do not reload the
            // URL or seek, so playback resumes on the current audio timestamp.
            m_rendererSuspended = false;
            setProperty(QStringLiteral("vid"), QStringLiteral("auto"));
            requestUpdateFromRenderer();
        }
        return;
    }

    if (!m_rendererReady)
        return;

    setProperty(QStringLiteral("hwdec"), QStringLiteral("auto-safe"));
    setProperty(QStringLiteral("osc"), false);
    setProperty(QStringLiteral("input-default-bindings"), false);
    setProperty(QStringLiteral("keep-open"), true);
    setProperty(QStringLiteral("keepaspect"), true);
    setProperty(QStringLiteral("panscan"), m_cropToFill ? 1.0 : 0.0);

    observeProperty(QStringLiteral("pause"), MPV_FORMAT_FLAG, 101);
    observeProperty(QStringLiteral("time-pos"), MPV_FORMAT_DOUBLE, 102);
    observeProperty(QStringLiteral("duration"), MPV_FORMAT_DOUBLE, 103);
    observeProperty(QStringLiteral("media-title"), MPV_FORMAT_STRING, 104);
    observeProperty(QStringLiteral("playlist-pos"), MPV_FORMAT_INT64, 105);
    observeProperty(QStringLiteral("playlist-count"), MPV_FORMAT_INT64, 106);
    observeProperty(QStringLiteral("idle-active"), MPV_FORMAT_FLAG, 107);
    observeProperty(QStringLiteral("volume"), MPV_FORMAT_DOUBLE, 108);
    observeProperty(QStringLiteral("video-params/aspect"), MPV_FORMAT_DOUBLE, 109);

    m_backendReady = true;
    Q_EMIT backendReadyChanged();

    if (!m_source.isEmpty())
        loadCurrentSource();
}

void MpvVideoItem::handleFileStarted()
{
    setError(QString());
    setLoadingState(true);
    setActiveState(true);
}

void MpvVideoItem::handleFileLoaded()
{
    setLoadingState(false);
    setActiveState(true);

    const QVariant currentIndexValue = getProperty(QStringLiteral("playlist-pos"));
    const int currentIndex = currentIndexValue.isValid() ? currentIndexValue.toInt() : m_playlistIndex;
    if (m_pendingSeek >= 0.0 && (m_pendingSeekIndex < 0 || currentIndex == m_pendingSeekIndex)) {
        setProperty(QStringLiteral("time-pos"), m_pendingSeek);
        m_pendingSeek = -1.0;
        m_pendingSeekIndex = -1;
    }
    if (m_pauseAfterLoad) {
        setProperty(QStringLiteral("pause"), true);
        m_pauseAfterLoad = false;
    }

    // MPV_EVENT_END_FILE fires between playlist entries. `pause` may remain
    // unchanged across that transition, so no property-change event is
    // guaranteed to restore our derived playing state for the next entry.
    const QVariant pauseValue = getProperty(QStringLiteral("pause"));
    const bool nextPlaying = pauseValue.isValid() && !pauseValue.toBool();
    if (nextPlaying != m_playing) {
        m_playing = nextPlaying;
        Q_EMIT playingChanged();
    }

    Q_EMIT mediaLoaded();
}

void MpvVideoItem::handlePropertyChanged(const QString &property, const QVariant &value)
{
    if (property == QStringLiteral("pause")) {
        const bool nextPlaying = value.isValid() && !value.toBool();
        if (nextPlaying != m_playing) {
            m_playing = nextPlaying;
            Q_EMIT playingChanged();
        }
        return;
    }

    if (property == QStringLiteral("time-pos")) {
        const double nextPosition = value.isValid() ? std::max(0.0, value.toDouble()) : 0.0;
        if (!qFuzzyCompare(nextPosition + 1.0, m_position + 1.0)) {
            m_position = nextPosition;
            Q_EMIT positionChanged();
        }
        return;
    }

    if (property == QStringLiteral("duration")) {
        const double nextDuration = value.isValid() ? std::max(0.0, value.toDouble()) : 0.0;
        if (!qFuzzyCompare(nextDuration + 1.0, m_duration + 1.0)) {
            m_duration = nextDuration;
            Q_EMIT durationChanged();
        }
        return;
    }

    if (property == QStringLiteral("media-title")) {
        const QString nextTitle = value.isValid() ? value.toString() : QString();
        if (nextTitle != m_title) {
            m_title = nextTitle;
            Q_EMIT titleChanged();
        }
        return;
    }

    if (property == QStringLiteral("playlist-pos")) {
        const int nextIndex = value.isValid() ? value.toInt() : -1;
        if (nextIndex != m_playlistIndex) {
            m_playlistIndex = nextIndex;
            Q_EMIT playlistIndexChanged();
        }
        return;
    }

    if (property == QStringLiteral("playlist-count")) {
        const int nextCount = value.isValid() ? std::max(0, value.toInt()) : 0;
        if (nextCount != m_playlistCount) {
            m_playlistCount = nextCount;
            Q_EMIT playlistCountChanged();
        }
        return;
    }

    if (property == QStringLiteral("volume")) {
        const double nextVolume = value.isValid()
            ? std::clamp(value.toDouble() / 100.0, 0.0, 1.0) : 1.0;
        if (!qFuzzyCompare(nextVolume + 1.0, m_volume + 1.0)) {
            m_volume = nextVolume;
            Q_EMIT volumeChanged();
        }
        return;
    }

    if (property == QStringLiteral("video-params/aspect")) {
        const double nextAspect = value.isValid() ? value.toDouble() : 0.0;
        if (std::isfinite(nextAspect) && nextAspect > 0.1 && nextAspect < 10.0
            && !qFuzzyCompare(nextAspect + 1.0, m_videoAspect + 1.0)) {
            m_videoAspect = nextAspect;
            Q_EMIT videoAspectChanged();
        }
        return;
    }

    if (property == QStringLiteral("idle-active")) {
        setActiveState(!(value.isValid() && value.toBool()));
    }
}

void MpvVideoItem::handleEndFile(const QString &reason)
{
    setLoadingState(false);

    if (m_playing) {
        m_playing = false;
        Q_EMIT playingChanged();
    }

    if (reason.compare(QStringLiteral("error"), Qt::CaseInsensitive) == 0
        || reason.contains(QStringLiteral("error"), Qt::CaseInsensitive)) {
        const QString message = QStringLiteral("mpv could not load this source (%1)").arg(reason);
        setError(message);
        Q_EMIT loadFailed(message);
    }
}

void MpvVideoItem::loadCurrentSource(double startSeconds, bool autoplay)
{
    if (!m_backendReady || m_source.isEmpty())
        return;
    loadPlaylist({m_source}, 0, startSeconds, autoplay);
}

void MpvVideoItem::setActiveState(bool value)
{
    if (m_active == value)
        return;
    m_active = value;
    Q_EMIT activeChanged();
}

void MpvVideoItem::setLoadingState(bool value)
{
    if (m_loading == value)
        return;
    m_loading = value;
    Q_EMIT loadingChanged();
}

void MpvVideoItem::setError(const QString &value)
{
    if (m_errorString == value)
        return;
    m_errorString = value;
    Q_EMIT errorStringChanged();
}
