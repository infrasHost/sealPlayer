import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import FluentUI

// Per-series intro / outro configuration (mirrors the reference
// SkipIntroOutroSettings): enable intro skip with start/end seconds, enable
// outro skip with a duration from the end, "use current position" helpers and
// the skip mode (button vs. 5 s auto countdown). Persisted only when the
// explicit "保存" button is pressed; merely closing the panel (Esc / overlay /
// X) never writes, so browsing it cannot freeze server IntroStart/CreditsStart
// markers into the local ini, and "清除本剧设置" cannot be undone on close.
Item {
    id: root

    property var player
    property bool open: false
    // True only while the slide-out animation is running.
    property bool closing: false

    readonly property var skip: session.skip

    // Working copy, loaded when the panel opens.
    property bool skipIntro: false
    property int introStart: 0
    property int introEnd: 90
    property bool skipOutro: false
    property int outroDuration: 90
    property int mode: 1

    // True after "清除本剧设置" in this panel session. The working copy is
    // re-seeded from server markers afterwards, so we must not write those
    // values back (not even on an explicit 保存) until the panel is reopened.
    property bool cleared: false

    // Destructive-action confirmation (P3-10) plus a snapshot that lets the
    // clear be undone while the panel is still open.
    property bool confirmClear: false
    property bool undoAvailable: false
    property bool undoSkipIntro: false
    property int undoIntroStart: 0
    property int undoIntroEnd: 90
    property bool undoSkipOutro: false
    property int undoOutroDuration: 90
    property int undoMode: 1

    DesignTokens { id: tokens }

    anchors.fill: parent
    // Explicit visibility: deriving it from panel.x made closed panels
    // flash for ~220 ms on startup / resize, when the x Behaviour
    // animates from a stale position. `closing` keeps the slide-out
    // painted; the slide animation itself is unchanged.
    visible: open || closing
    Timer {
        id: closeTimer
        interval: tokens.panelSlideDuration
        onTriggered: root.closing = false
    }
    z: 45

    onOpenChanged: {
        root.closing = !open
        if (open) closeTimer.stop()
        else closeTimer.restart()
        if (open) {
            cleared = false
            confirmClear = false
            undoAvailable = false
            load()
        }
        // Closing (open -> false) is always a cancel: never persist. The only
        // write happens in the explicit "保存" button handler below. This is
        // what keeps server markers live and makes "清除本剧设置" stick.
    }

    function load() {
        if (!skip) return
        if (skip.hasManualConfig) {
            skipIntro = skip.manualSkipIntro
            introStart = skip.manualIntroStart
            introEnd = skip.manualIntroEnd
            skipOutro = skip.manualSkipOutro
            outroDuration = skip.manualOutroDuration
            mode = skip.manualMode
        } else {
            // Seed from server markers when present.
            skipIntro = skip.introStart >= 0
            introStart = skip.introStart >= 0 ? Math.round(skip.introStart) : 0
            introEnd = skip.introEnd >= 0 ? Math.round(skip.introEnd) : 90
            skipOutro = false
            outroDuration = 90
            mode = 1
        }
    }

    function fmt(t) {
        t = Math.max(0, Math.round(t))
        var m = Math.floor(t / 60), s = t % 60
        return m + ":" + (s < 10 ? "0" : "") + s
    }

    function confirmClearConfig() {
        // Snapshot the manual config before wiping it, so "撤销" can restore it.
        undoSkipIntro = skipIntro
        undoIntroStart = introStart
        undoIntroEnd = introEnd
        undoSkipOutro = skipOutro
        undoOutroDuration = outroDuration
        undoMode = mode
        if (root.skip) root.skip.clearManualConfig()
        cleared = true
        confirmClear = false
        undoAvailable = true
        load()
    }

    function undoClear() {
        if (root.skip)
            root.skip.saveManualConfig(
                undoSkipIntro, undoIntroStart, undoIntroEnd,
                undoSkipOutro, undoOutroDuration, undoMode)
        skipIntro = undoSkipIntro
        introStart = undoIntroStart
        introEnd = undoIntroEnd
        skipOutro = undoSkipOutro
        outroDuration = undoOutroDuration
        mode = undoMode
        cleared = false
        undoAvailable = false
    }

    Rectangle {
        anchors.fill: parent
        color: tokens.scrimColor
        opacity: root.open ? 0.4 : 0
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        MouseArea {
            anchors.fill: parent
            enabled: root.open
            onClicked: root.open = false
        }
    }

    Rectangle {
        id: panel
        width: Math.min(380, root.width * 0.9)
        height: parent.height
        anchors.top: parent.top
        x: root.open ? parent.width - width : parent.width
        // Player is intentionally always dark; see docs/protocol.md.
        color: tokens.panelColor
        Behavior on x {
            NumberAnimation { duration: tokens.panelSlideDuration; easing.type: Easing.OutCubic }
        }
        MouseArea { anchors.fill: parent }
        Rectangle { width: 1; height: parent.height; color: FluTheme.dividerColor }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 16

            RowLayout {
                Layout.fillWidth: true
                FluText {
                    textFormat: Text.PlainText
                    text: qsTr("跳过片头片尾")
                    font: tokens.title
                    Layout.fillWidth: true
                }
                IconButton {
                    iconSource: FluentIcons.ChromeClose
                    iconSize: 14
                    tip: qsTr("关闭")
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    onClicked: root.open = false
                }
            }

            FluText {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: session.seriesName !== "" ? session.seriesName : session.mediaTitle
                color: FluTheme.fontSecondaryColor
                elide: Text.ElideRight
            }

            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: content.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: FluScrollBar {}

                ColumnLayout {
                    id: content
                    width: parent.width
                    spacing: 18

                    // --- Intro ------------------------------------------------
                    RowLayout {
                        Layout.fillWidth: true
                        FluText { textFormat: Text.PlainText; text: qsTr("跳过片头"); font: tokens.bodyStrong; Layout.fillWidth: true }
                        FluToggleSwitch {
                            checked: root.skipIntro
                            onClicked: root.skipIntro = checked
                        }
                    }
                    RangeRow {
                        visible: root.skipIntro
                        label: qsTr("片头开始")
                        value: root.introStart
                        onChanged: (v) => root.introStart = v
                        onUseCurrent: root.introStart = Math.min(600, Math.round(root.player.position))
                    }
                    RangeRow {
                        visible: root.skipIntro
                        label: qsTr("片头结束")
                        value: root.introEnd
                        onChanged: (v) => root.introEnd = v
                        onUseCurrent: root.introEnd = Math.min(600, Math.round(root.player.position))
                    }

                    FluDivider { Layout.fillWidth: true }

                    // --- Outro ------------------------------------------------
                    RowLayout {
                        Layout.fillWidth: true
                        FluText { textFormat: Text.PlainText; text: qsTr("跳过片尾"); font: tokens.bodyStrong; Layout.fillWidth: true }
                        FluToggleSwitch {
                            checked: root.skipOutro
                            onClicked: root.skipOutro = checked
                        }
                    }
                    RangeRow {
                        visible: root.skipOutro
                        label: qsTr("片尾时长（从结尾算起）")
                        value: root.outroDuration
                        onChanged: (v) => root.outroDuration = v
                        onUseCurrent: root.outroDuration = Math.min(
                            600, Math.round(root.player.duration - root.player.position))
                    }

                    FluDivider { Layout.fillWidth: true }

                    // --- Mode -------------------------------------------------
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        FluText { textFormat: Text.PlainText; text: qsTr("跳过方式"); font: tokens.bodyStrong }
                        FluComboBox {
                            Layout.fillWidth: true
                            model: [qsTr("显示跳过按钮"), qsTr("自动跳过（5 秒倒计时）")]
                            currentIndex: root.mode === 2 ? 1 : 0
                            onActivated: (index) => root.mode = index === 1 ? 2 : 1
                        }
                    }

                    // --- Clear (with confirmation + undo) / save ---------------
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        // Inline confirmation bar before the destructive wipe.
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            visible: root.confirmClear
                            FluText {
                                textFormat: Text.PlainText
                                text: qsTr("确定清除？")
                                Layout.fillWidth: true
                                color: FluTheme.fontPrimaryColor
                            }
                            FluButton {
                                text: qsTr("取消")
                                onClicked: root.confirmClear = false
                            }
                            FluFilledButton {
                                text: qsTr("确定")
                                onClicked: root.confirmClearConfig()
                            }
                        }

                        // Undo hint offered right after a clear.
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            visible: root.undoAvailable
                            FluText {
                                textFormat: Text.PlainText
                                text: qsTr("已清除本剧设置")
                                Layout.fillWidth: true
                                color: FluTheme.fontSecondaryColor
                                font: tokens.caption
                            }
                            FluButton {
                                text: qsTr("撤销")
                                onClicked: root.undoClear()
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 8
                            FluButton {
                                text: qsTr("清除本剧设置")
                                visible: root.skip && root.skip.hasManualConfig
                                         && !root.confirmClear
                                onClicked: root.confirmClear = true
                            }
                            Item { Layout.fillWidth: true }
                            FluFilledButton {
                                text: qsTr("保存")
                                onClicked: {
                                    // The sole write path. After a clear the
                                    // re-seeded server values must not be frozen
                                    // back into the ini.
                                    if (root.skip && !root.cleared) {
                                        root.skip.saveManualConfig(
                                            root.skipIntro, root.introStart, root.introEnd,
                                            root.skipOutro, root.outroDuration, root.mode)
                                    }
                                    root.open = false
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Slider (0–600 s) + readout + "use current position".
    component RangeRow: ColumnLayout {
        property string label: ""
        property int value: 0
        signal changed(int value)
        signal useCurrent()

        Layout.fillWidth: true
        spacing: 4
        RowLayout {
            Layout.fillWidth: true
            FluText { textFormat: Text.PlainText; text: label; Layout.fillWidth: true }
            FluText { textFormat: Text.PlainText; text: root.fmt(value); color: FluTheme.fontSecondaryColor }
            FluTextButton {
                text: qsTr("用当前位置")
                onClicked: useCurrent()
            }
        }
        FluSlider {
            Layout.fillWidth: true
            from: 0
            to: 600
            stepSize: 1
            tooltipEnabled: false
            value: parent.value
            onMoved: parent.changed(Math.round(value))
        }
    }
}
