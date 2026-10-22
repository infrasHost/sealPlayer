#pragma once

#include <QObject>
#include <QString>
#include <QStringList>

#include "playback_contract.h"

namespace seal {

class MpvPlayer;

/// Live subtitle appearance for the QML settings panel: every property maps
/// to one mpv `sub-*` option and applies immediately. `save()` reports the
/// current style to the shell (docs/protocol.md `settings-changed`) so it is
/// persisted for the next playback.
class SubtitleStyleController : public QObject {
    Q_OBJECT
    Q_PROPERTY(int fontSize READ fontSize WRITE setFontSize NOTIFY changed)
    Q_PROPERTY(int borderSize READ borderSize WRITE setBorderSize NOTIFY changed)
    Q_PROPERTY(QString font READ font WRITE setFont NOTIFY changed)
    Q_PROPERTY(int position READ position WRITE setPosition NOTIFY changed)
    Q_PROPERTY(int shadowOffset READ shadowOffset WRITE setShadowOffset NOTIFY changed)
    Q_PROPERTY(double scale READ scale WRITE setScale NOTIFY changed)
    Q_PROPERTY(bool bold READ bold WRITE setBold NOTIFY changed)
    Q_PROPERTY(QString assOverride READ assOverride WRITE setAssOverride NOTIFY changed)
    Q_PROPERTY(int secondaryPosition READ secondaryPosition WRITE setSecondaryPosition NOTIFY changed)
    Q_PROPERTY(QString secondaryAssOverride READ secondaryAssOverride WRITE setSecondaryAssOverride NOTIFY changed)
    // Session-only (not persisted): sync offsets in seconds.
    Q_PROPERTY(double delay READ delay WRITE setDelay NOTIFY changed)
    Q_PROPERTY(double secondaryDelay READ secondaryDelay WRITE setSecondaryDelay NOTIFY changed)
    // Whether anything differs from what the shell sent (drives "save").
    Q_PROPERTY(bool dirty READ dirty NOTIFY changed)

public:
    SubtitleStyleController(MpvPlayer* player, SubtitleStyle initial,
                            QObject* parent = nullptr);

    int fontSize() const { return m_style.fontSize; }
    int borderSize() const { return m_style.borderSize; }
    QString font() const { return m_style.font; }
    int position() const { return m_style.position; }
    int shadowOffset() const { return m_style.shadowOffset; }
    double scale() const { return m_style.scale; }
    bool bold() const { return m_style.bold; }
    QString assOverride() const { return m_style.assOverride; }
    int secondaryPosition() const { return m_style.secondaryPosition; }
    QString secondaryAssOverride() const { return m_style.secondaryAssOverride; }
    double delay() const { return m_delay; }
    double secondaryDelay() const { return m_secondaryDelay; }
    bool dirty() const;

    void setFontSize(int value);
    void setBorderSize(int value);
    void setFont(const QString& value);
    void setPosition(int value);
    void setShadowOffset(int value);
    void setScale(double value);
    void setBold(bool value);
    void setAssOverride(const QString& value);
    void setSecondaryPosition(int value);
    void setSecondaryAssOverride(const QString& value);
    void setDelay(double seconds);
    void setSecondaryDelay(double seconds);

    /// Register font files from [directory] with Qt so they appear in
    /// [availableFonts] alongside system fonts (mpv gets the same directory
    /// via `sub-fonts-dir`). Returns how many files were loaded.
    Q_INVOKABLE int loadFontDirectory(const QString& directory);

    /// Installed font families (for the font picker).
    Q_INVOKABLE QStringList availableFonts() const;
    /// Restore the shell-provided style (discarding in-player edits).
    Q_INVOKABLE void revert();
    /// Restore built-in defaults.
    Q_INVOKABLE void resetDefaults();
    /// Persist via the shell: emits `settings-changed` on stdout.
    Q_INVOKABLE void save();

    const SubtitleStyle& style() const { return m_style; }

signals:
    void changed();
    /// Raised by save(); PlaybackSession writes the stdout event.
    void saveRequested(const QJsonObject& options);

private:
    void apply(const QString& option, const QVariant& value);
    void applyAll();

    MpvPlayer* m_player;
    SubtitleStyle m_style;
    SubtitleStyle m_initial;
    double m_delay = 0.0;
    double m_secondaryDelay = 0.0;
};

} // namespace seal
