#include "subtitle_style_controller.h"

#include "mpv_player.h"

#include <QDir>
#include <QDirIterator>
#include <QFontDatabase>
#include <QJsonObject>

namespace seal {

SubtitleStyleController::SubtitleStyleController(MpvPlayer* player,
                                                 SubtitleStyle initial,
                                                 QObject* parent)
    : QObject(parent),
      m_player(player),
      m_style(initial),
      m_initial(std::move(initial)) {}

bool SubtitleStyleController::dirty() const {
    return m_style.toOptions() != m_initial.toOptions();
}

void SubtitleStyleController::apply(const QString& option,
                                    const QVariant& value) {
    if (m_player != nullptr) m_player->setMpvProperty(option, value);
}

void SubtitleStyleController::applyAll() {
    for (const MpvOption& option : m_style.toMpvOptions()) {
        apply(option.name, option.value);
    }
    // sub-font is skipped by toMpvOptions when empty; clear explicitly so a
    // revert back to "default font" takes effect.
    if (m_style.font.isEmpty()) apply(QStringLiteral("sub-font"), QString());
    emit changed();
}

void SubtitleStyleController::setFontSize(int value) {
    value = qBound(20, value, 100);
    if (m_style.fontSize == value) return;
    m_style.fontSize = value;
    apply(QStringLiteral("sub-font-size"), value);
    emit changed();
}

void SubtitleStyleController::setBorderSize(int value) {
    value = qBound(0, value, 12);
    if (m_style.borderSize == value) return;
    m_style.borderSize = value;
    apply(QStringLiteral("sub-border-size"), value);
    emit changed();
}

void SubtitleStyleController::setFont(const QString& value) {
    if (m_style.font == value) return;
    m_style.font = value;
    apply(QStringLiteral("sub-font"), value);
    emit changed();
}

void SubtitleStyleController::setPosition(int value) {
    value = qBound(0, value, 150);
    if (m_style.position == value) return;
    m_style.position = value;
    apply(QStringLiteral("sub-pos"), value);
    emit changed();
}

void SubtitleStyleController::setShadowOffset(int value) {
    value = qBound(0, value, 20);
    if (m_style.shadowOffset == value) return;
    m_style.shadowOffset = value;
    apply(QStringLiteral("sub-shadow-offset"), value);
    emit changed();
}

void SubtitleStyleController::setScale(double value) {
    value = qBound(0.1, value, 3.0);
    if (qFuzzyCompare(m_style.scale, value)) return;
    m_style.scale = value;
    apply(QStringLiteral("sub-scale"), value);
    emit changed();
}

void SubtitleStyleController::setBold(bool value) {
    if (m_style.bold == value) return;
    m_style.bold = value;
    apply(QStringLiteral("sub-bold"),
          value ? QStringLiteral("yes") : QStringLiteral("no"));
    emit changed();
}

void SubtitleStyleController::setAssOverride(const QString& value) {
    const QString normalized = normalizeAssOverride(value);
    if (normalized.isEmpty() || m_style.assOverride == normalized) return;
    m_style.assOverride = normalized;
    apply(QStringLiteral("sub-ass-override"), normalized);
    emit changed();
}

void SubtitleStyleController::setSecondaryPosition(int value) {
    value = qBound(0, value, 150);
    if (m_style.secondaryPosition == value) return;
    m_style.secondaryPosition = value;
    apply(QStringLiteral("secondary-sub-pos"), value);
    emit changed();
}

void SubtitleStyleController::setSecondaryAssOverride(const QString& value) {
    const QString normalized = normalizeAssOverride(value);
    if (normalized.isEmpty() || m_style.secondaryAssOverride == normalized) {
        return;
    }
    m_style.secondaryAssOverride = normalized;
    apply(QStringLiteral("secondary-sub-ass-override"), normalized);
    emit changed();
}

void SubtitleStyleController::setDelay(double seconds) {
    if (qFuzzyCompare(m_delay, seconds)) return;
    m_delay = seconds;
    apply(QStringLiteral("sub-delay"), seconds);
    emit changed();
}

void SubtitleStyleController::setSecondaryDelay(double seconds) {
    if (qFuzzyCompare(m_secondaryDelay, seconds)) return;
    m_secondaryDelay = seconds;
    apply(QStringLiteral("secondary-sub-delay"), seconds);
    emit changed();
}

int SubtitleStyleController::loadFontDirectory(const QString& directory) {
    if (directory.trimmed().isEmpty() || !QDir(directory).exists()) return 0;
    int loaded = 0;
    QDirIterator it(directory,
                    {QStringLiteral("*.ttf"), QStringLiteral("*.otf"),
                     QStringLiteral("*.ttc")},
                    QDir::Files);
    while (it.hasNext()) {
        if (QFontDatabase::addApplicationFont(it.next()) >= 0) ++loaded;
    }
    if (loaded > 0) emit changed();
    return loaded;
}

QStringList SubtitleStyleController::availableFonts() const {
    QStringList families = QFontDatabase::families();
    families.removeIf([](const QString& f) { return f.startsWith(QLatin1Char('@')); });
    return families;
}

void SubtitleStyleController::revert() {
    m_style = m_initial;
    applyAll();
}

void SubtitleStyleController::resetDefaults() {
    m_style = SubtitleStyle{};
    applyAll();
}

void SubtitleStyleController::save() {
    m_initial = m_style;
    emit saveRequested(m_style.toOptions());
    emit changed();
}

} // namespace seal
