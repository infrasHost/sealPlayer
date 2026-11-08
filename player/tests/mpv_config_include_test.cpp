/// Proves that a user mpv.conf can be handed to the mpv core as a whole
/// file (reference: 自定义 mpv.conf).
///
/// mpv only parses config files while the core initializes, so the file is
/// injected with the `include` option right before `mpv_initialize()`. The
/// test creates a real mpv core, includes a file that sets `volume`, and
/// reads the property back: a parsed file shows up in the core's state.
#include <QtTest>

#include <QFile>
#include <QTemporaryDir>
#include <QTextStream>

#include <mpv/client.h>

class MpvConfigIncludeTest : public QObject {
    Q_OBJECT

private slots:
    void theUserConfigIsIncludedBeforeInit();
    void anUnknownOptionInTheUserConfigDoesNotBreakInit();
    void aMissingConfigFileIsIgnored();
    void anEmptyHeaderListClearsTheRequestHeaders();
    void networkResilienceOptionsApplyBeforeInit();
};

namespace {

// Creates a config file with the given content, returns its path.
QString writeConfig(const QTemporaryDir& dir, const QString& name,
                     const QString& content) {
    const QString path = dir.filePath(name);
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return QString();
    }
    QTextStream stream(&file);
    stream << content;
    stream.flush();
    file.close();
    return path;
}

// Creates a headless mpv core (no window, no terminal output).
mpv_handle* createHeadlessCore() {
    mpv_handle* mpv = mpv_create();
    if (!mpv) {
        return nullptr;
    }
    mpv_set_option_string(mpv, "vo", "null");
    mpv_request_log_messages(mpv, "no");
    return mpv;
}

} // namespace

void MpvConfigIncludeTest::theUserConfigIsIncludedBeforeInit() {
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    const QString path = writeConfig(dir, QStringLiteral("mpv.conf"),
                                     QStringLiteral("volume=42\n"));
    QVERIFY(!path.isEmpty());

    mpv_handle* mpv = createHeadlessCore();
    QVERIFY(mpv);
    QCOMPARE(mpv_set_option_string(mpv, "include", path.toUtf8().constData()),
             0);
    QCOMPARE(mpv_initialize(mpv), 0);

    double volume = 0;
    QCOMPARE(mpv_get_property(mpv, "volume", MPV_FORMAT_DOUBLE, &volume), 0);
    QCOMPARE(volume, 42.0);

    mpv_terminate_destroy(mpv);
}

void MpvConfigIncludeTest::anUnknownOptionInTheUserConfigDoesNotBreakInit() {
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    const QString path =
        writeConfig(dir, QStringLiteral("mpv.conf"),
                    QStringLiteral("this-option-does-not-exist=1\nvolume=43\n"));
    QVERIFY(!path.isEmpty());

    mpv_handle* mpv = createHeadlessCore();
    QVERIFY(mpv);
    QCOMPARE(mpv_set_option_string(mpv, "include", path.toUtf8().constData()),
             0);
    QCOMPARE(mpv_initialize(mpv), 0);

    double volume = 0;
    QCOMPARE(mpv_get_property(mpv, "volume", MPV_FORMAT_DOUBLE, &volume), 0);
    QCOMPARE(volume, 43.0);

    mpv_terminate_destroy(mpv);
}

void MpvConfigIncludeTest::aMissingConfigFileIsIgnored() {
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    const QString path = dir.filePath(QStringLiteral("missing.conf"));

    mpv_handle* mpv = createHeadlessCore();
    QVERIFY(mpv);
    // A missing file is not an error for mpv: it simply has nothing to read.
    mpv_set_option_string(mpv, "include", path.toUtf8().constData());
    QCOMPARE(mpv_initialize(mpv), 0);
    mpv_terminate_destroy(mpv);
}

void MpvConfigIncludeTest::anEmptyHeaderListClearsTheRequestHeaders() {
    mpv_handle* mpv = createHeadlessCore();
    QVERIFY(mpv);
    QCOMPARE(
        mpv_set_option_string(mpv, "http-header-fields",
                              "X-Emby-Token: secret"),
        0);
    QCOMPARE(mpv_initialize(mpv), 0);

    mpv_node node;
    QCOMPARE(mpv_get_property(mpv, "http-header-fields", MPV_FORMAT_NODE,
                              &node),
             0);
    QCOMPARE(node.format, static_cast<mpv_format>(MPV_FORMAT_NODE_ARRAY));
    QCOMPARE(node.u.list->num, 1);

    // Clearing the list must leave no header behind: a direct link to a
    // third-party host must not carry the Emby token. An empty string would
    // leave one empty entry behind, so the list is set as an empty array.
    mpv_node emptyList = {};
    emptyList.format = MPV_FORMAT_NODE_ARRAY;
    mpv_node_list empty = {};
    empty.num = 0;
    empty.values = nullptr;
    emptyList.u.list = &empty;
    QCOMPARE(mpv_set_option(mpv, "http-header-fields", MPV_FORMAT_NODE,
                            &emptyList),
             0);
    QCOMPARE(mpv_get_property(mpv, "http-header-fields", MPV_FORMAT_NODE,
                              &node),
             0);
    QCOMPARE(node.format, static_cast<mpv_format>(MPV_FORMAT_NODE_ARRAY));
    QCOMPARE(node.u.list->num, 0);

    mpv_terminate_destroy(mpv);
}

void MpvConfigIncludeTest::networkResilienceOptionsApplyBeforeInit() {
    // The reference player sets these before mpv_initialize(); make sure our
    // headless core accepts them at that point and keeps the value.
    mpv_handle* mpv = createHeadlessCore();
    QVERIFY(mpv);
    QCOMPARE(mpv_set_option_string(mpv, "network-timeout", "30"), 0);
    // reconnect* belongs to the stream/protocol layer. demuxer-lavf-o is
    // accepted as an option string too, but mpv logs "Could not set AVOption
    // reconnect='1'" when the stream is opened and silently ignores it.
    QCOMPARE(mpv_set_option_string(
                 mpv, "stream-lavf-o",
                 "reconnect=1,reconnect_streamed=1,"
                 "reconnect_on_network_error=1,reconnect_delay_max=31"),
             0);
    QCOMPARE(mpv_initialize(mpv), 0);

    int64_t timeout = 0;
    QCOMPARE(mpv_get_property(mpv, "network-timeout", MPV_FORMAT_INT64,
                              &timeout),
             0);
    QCOMPARE(timeout, 30);
    mpv_terminate_destroy(mpv);
}

QTEST_MAIN(MpvConfigIncludeTest)
#include "mpv_config_include_test.moc"
