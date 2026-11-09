#include "mpv_player.h"
#include "playback_contract.h"
#include "playback_session.h"
#include "startup_data.h"
#include "track_controller.h"

#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlError>
#include <QQuickWindow>

#include <QCommandLineParser>
#include <QCoreApplication>
#include <QDebug>
#include <QDir>
#include <QFont>
#include <QFontDatabase>
#include <QTextStream>
#include <QLocale>
#include <QTranslator>
#include <QUrl>

#include <QWKQuick/qwkquickglobal.h>

#ifdef Q_OS_WIN
#include <windows.h>
#endif

using namespace seal;

namespace {

// Primary bundled font family. Must stay in sync with
// app/lib/ui/seal_fonts.dart (SealFont.primary) and player/qml/DesignTokens.qml;
// a mismatch anywhere silently falls back to the system font.
constexpr auto kMiSansFamily = "MiSans VF";

struct BundledFont {
    const char* file;
    const char* family;
};

// Stable file names written by tool/prepare_fonts.py (staged to <exe>/fonts/),
// paired with the exact families from the font name tables. Note the
// Traditional Chinese family uses a lower-case 's': "Misans TC VF".
constexpr BundledFont kBundledFonts[] = {
    {"MiSansVF.ttf", kMiSansFamily},
    {"MiSansLatinVF.ttf", "MiSans Latin VF"},
    {"MiSansTCVF.ttf", "Misans TC VF"},
};

// Register the three bundled variable fonts from <exe>/fonts/ and verify that
// DirectWrite exposes their families. Failures are diagnostic-only (never
// fatal) so the player keeps its system-font fallback. Returns true when all
// three fonts were accepted by QFontDatabase.
bool registerBundledFonts() {
    const QString fontsDir =
        QDir(QCoreApplication::applicationDirPath())
            .filePath(QStringLiteral("fonts"));
    int loaded = 0;
    int expected = 0;
    for (const BundledFont& font : kBundledFonts) {
        ++expected;
        const QString path =
            QDir(fontsDir).filePath(QString::fromUtf8(font.file));
        if (QFontDatabase::addApplicationFont(path) < 0) {
            qWarning() << "sealPlayer-player: failed to register bundled font"
                       << path << "(falling back to system fonts)";
        } else {
            ++loaded;
        }
    }

    // addApplicationFont() reports success for the file, not for a specific
    // family; a backend/named-instance mismatch would leave the family absent.
    const QStringList families = QFontDatabase::families();
    for (const BundledFont& font : kBundledFonts) {
        if (!families.contains(QString::fromUtf8(font.family))) {
            qWarning() << "sealPlayer-player: bundled font family not found"
                       << font.family;
        }
    }
    return loaded == expected;
}

// Single entry point: opt-out -> register/verify -> set the default font.
// Must run before engine.load() so QML sees the families on first read.
void configureBundledFonts() {
    // SEALPLAYER_USE_BUNDLED_FONTS=0 is the one-switch rollback (e.g. font
    // licence revoked or validation failed): skip registration and the default
    // font change, falling back entirely to system fonts. Enabled by default.
    if (qEnvironmentVariableIsSet("SEALPLAYER_USE_BUNDLED_FONTS") &&
        qEnvironmentVariable("SEALPLAYER_USE_BUNDLED_FONTS") ==
            QByteArrayLiteral("0")) {
        return;
    }
    if (!registerBundledFonts()) {
        qWarning() << "sealPlayer-player: not all bundled MiSans VF fonts "
                      "loaded; Qt will fall back to system fonts";
    }
    // A Qt 6 Window/Item has no font property, and a QML Text without an
    // explicit family inherits QGuiApplication::font(). This is what gives
    // DanmakuItem.qml (which only sets pixelSize/bold) the bundled face.
    // FluentUI's own controls are re-pointed from QML in Main.qml: that plugin
    // is loaded dynamically and cannot be linked into this executable.
    QGuiApplication::setFont(QFont(QString::fromUtf8(kMiSansFamily)));
}

#ifdef Q_OS_WIN
// Keep Windows.UI.dll mapped for the life of the process.
//
// The qwindows platform plugin caches the WinRT activation factory of
// Windows.UI.ViewManagement.UISettings (used by QWindowsTheme) and releases it
// in ~QGuiApplicationPrivate. If Windows.UI.dll has been unloaded before that
// (it was seen in the module list as unloaded together with
// twinapi.appcore.dll; what unloads it is not known), the Release() call jumps
// into unmapped memory: an access violation at qwindows.dll+0x3fce on exit,
// and a non-zero exit code that the shell reports as a playback failure.
// Pinning the module makes every later FreeLibrary on it a no-op.
void pinWindowsUiModule() {
    if (!LoadLibraryExW(L"Windows.UI.dll", nullptr,
                        LOAD_LIBRARY_SEARCH_SYSTEM32)) {
        qWarning("could not load Windows.UI.dll to pin it (error %lu)",
                 GetLastError());
        return;
    }
    HMODULE pinned = nullptr;
    if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_PIN, L"Windows.UI.dll",
                            &pinned)) {
        qWarning("could not pin Windows.UI.dll (error %lu)", GetLastError());
    }
}
#endif

// Print a fatal reason to stderr and return a non-zero exit code.
int fail(const QString& reason) {
    QTextStream(stderr) << "sealPlayer-player: " << reason << '\n';
    return 2;
}

} // namespace

int main(int argc, char* argv[]) {
    // The deployment intentionally ships Qt Quick Controls' Basic style. Pin
    // it explicitly so Windows does not auto-select QtQuick.Controls.Windows
    // and turn an optional native style module into a package dependency.
    qputenv("QT_QUICK_CONTROLS_STYLE", QByteArrayLiteral("Basic"));
#ifdef Q_OS_WIN
    // Windows' default GDI font backend cannot address variable font axes.
    // Use DirectWrite so Qt can select the bundled MiSans VF named instances.
    // This only affects the player child process: it does not change the
    // Flutter host shell, nor mpv subtitles (mpv renders those via libass).
    qputenv("QT_QPA_PLATFORM",
            QByteArrayLiteral("windows:fontengine=directwrite"));
#endif
    // QWindowKit's frameless effects (and a clean rounded window) need an alpha
    // channel on the surface.
    QQuickWindow::setDefaultAlphaBuffer(true);
#ifdef Q_OS_WIN
    pinWindowsUiModule();
#endif

    QGuiApplication app(argc, argv);
    QCoreApplication::setApplicationName(QStringLiteral("sealPlayer-player"));
    QCoreApplication::setApplicationVersion(QStringLiteral("1.0.0"));

    // --- parse CLI ----------------------------------------------------------
    QCommandLineParser parser;
    parser.setApplicationDescription(
        QStringLiteral("sealPlayer external libmpv player process"));
    QCommandLineOption playbackDataOpt(
        QStringLiteral("playbackData"),
        QStringLiteral("Path to the encrypted startup payload file."),
        QStringLiteral("file"));
    QCommandLineOption deviceIdOpt(
        QStringLiteral("deviceId"),
        QStringLiteral("Stable device id (HKDF salt for decryption)."),
        QStringLiteral("id"));
    QCommandLineOption danmakuFileOpt(
        QStringLiteral("danmakuFile"),
        QStringLiteral("Local dandanplay XML file to load on start."),
        QStringLiteral("file"));
    parser.addOption(playbackDataOpt);
    parser.addOption(deviceIdOpt);
    parser.addOption(danmakuFileOpt);
    parser.addHelpOption();
    parser.addVersionOption();
    parser.process(app);

    const QString payloadFile = parser.value(playbackDataOpt);
    const QString deviceId = parser.value(deviceIdOpt);
    if (payloadFile.isEmpty()) {
        return fail(QStringLiteral("--playbackData is required."));
    }
    if (deviceId.isEmpty()) {
        return fail(QStringLiteral("--deviceId is required."));
    }

    // --- decrypt + validate the startup payload -----------------------------
    StartupData startup;
    try {
        startup = loadStartupDataFromFile(payloadFile, deviceId);
    } catch (const std::exception& e) {
        return fail(QString::fromUtf8(e.what()));
    }

    QTranslator translator;
    QString requestedLanguage =
        startup.playbackOptions.value(QStringLiteral("language")).toString();
    if (requestedLanguage.isEmpty() ||
        requestedLanguage == QLatin1String("system")) {
        requestedLanguage = QLocale::system().name();
    }
    const QString translationName = requestedLanguage.startsWith(
                                        QStringLiteral("zh"),
                                        Qt::CaseInsensitive)
                                        ? QStringLiteral("sealplayer_zh_CN.qm")
                                        : QStringLiteral("sealplayer_en_US.qm");
    const QString translationPath =
        QDir(QCoreApplication::applicationDirPath())
            .filePath(QStringLiteral("i18n/%1").arg(translationName));
    if (translator.load(translationPath)) {
        app.installTranslator(&translator);
    }

    // The user's own mpv.conf (reference: 自定义 mpv.conf) has to be handed
    // to mpv before the player object exists: mpv only parses config files
    // while it initializes.
    const QString configFile = mpvConfigIncludePath(startup.playbackOptions);
    if (!configFile.isEmpty()) {
        QTextStream(stderr) << "sealPlayer-player: including user mpv.conf: "
                             << configFile << '\n';
        MpvPlayer::setPendingConfigFile(configFile);
    }

    // --- build the playback session (resolves the stream URL) ---------------
    auto* session = new PlaybackSession(startup, &app);
    if (!session->isValid()) {
        return fail(session->errorMessage());
    }
    // The QML-created MpvPlayer must use the very same single stdout writer,
    // including for property-change events mpv queues during construction.
    // Install it before the QML engine instantiates Main.qml.
    MpvPlayer::setPendingShellReporter(session->reporter());
    // The scene-graph API must be chosen before the first window exists.
    // Compatibility mode: the mpv render API draws through OpenGL inside the
    // scene. Native mode: Qt's Direct3D 11 backend, whose alpha swap chains
    // compose correctly above mpv's own flip-model swap chain (an OpenGL
    // child window cannot be transparent over it).
    const bool nativeVideo = usesNativeVideoOutput(startup.playbackOptions);
    QQuickWindow::setGraphicsApi(nativeVideo
                                     ? QSGRendererInterface::Direct3D11
                                     : QSGRendererInterface::OpenGL);
    MpvPlayer::setPendingNativeVideo(nativeVideo);
    if (!parser.value(danmakuFileOpt).isEmpty()) {
        session->setDanmakuFile(parser.value(danmakuFileOpt));
    }

    // --- bundled MiSans VF fonts -------------------------------------------
    // Register before the QML engine is created so QML sees the families on
    // first read. SEALPLAYER_USE_BUNDLED_FONTS=0 disables all of it.
    configureBundledFonts();

    // --- QML engine ---------------------------------------------------------
    // MpvPlayer is a QQuickFramebufferObject and must be instantiated inside
    // the QML scene graph to render, so Main.qml creates it and calls
    // session.attachPlayer(player) from Component.onCompleted.
    QQmlApplicationEngine engine;
    QObject::connect(
        &engine, &QQmlEngine::warnings, &app,
        [](const QList<QQmlError>& warnings) {
            QTextStream stream(stderr);
            for (const QQmlError& warning : warnings) {
                stream << "sealPlayer-player QML: " << warning.toString()
                       << '\n';
            }
            stream.flush();
        });

    // FluentUI and the Qt deployment modules are staged under <app>/qml.
    // Add that directory explicitly; adding only <app> makes the engine look
    // for <app>/FluentUI and fails once the player is moved into a package.
    const QString appDir = QCoreApplication::applicationDirPath();
    engine.addImportPath(QDir(appDir).filePath(QStringLiteral("qml")));
    engine.addImportPath(appDir);

    // Register QWindowKit's QML types (WindowAgent) under the QWindowKit URI so
    // Main.qml can drive the frameless window.
    QWK::registerTypes(&engine);

    engine.rootContext()->setContextProperty(QStringLiteral("session"),
                                             session);

    const QUrl qmlUrl(QStringLiteral("qrc:/qt/qml/SealPlayer/qml/Main.qml"));
    QObject::connect(
        &engine, &QQmlApplicationEngine::objectCreationFailed, &app,
        []() { QCoreApplication::exit(3); }, Qt::QueuedConnection);
    engine.load(qmlUrl);
    if (engine.rootObjects().isEmpty()) {
        return fail(QStringLiteral("failed to load QML root."));
    }

    return app.exec();
}
