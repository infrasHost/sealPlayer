import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import FluentUI

// Right-side slide-in settings overlay. Groups playback + track controls that
// don't belong on the always-visible bottom bar: speed, subtitle appearance,
// and audio / subtitle track selection.
//
// Bound to the `player` (MpvPlayer) and `tracks` (TrackController) from Main.qml.
Item {
    id: root

    property var player
    property var tracks

    // Whether the panel is shown. Drives the slide + scrim fade.
    property bool open: false
    // True only while the slide-out animation is running.
    property bool closing: false

    // Open the subtitle appearance panel (handled by Main.qml).
    signal subtitleStyleRequested()
    // Open the online subtitle search for the main / secondary subtitle.
    signal onlineSubtitleRequested(bool primary)

    FileDialog {
        id: subtitleFileDialog
        property bool secondary: false
        title: qsTr("选择字幕文件")
        nameFilters: [qsTr("字幕文件 (*.srt *.ass *.ssa *.sub *.vtt *.sup *.idx)"), qsTr("所有文件 (*)")]
        onAccepted: if (root.tracks) root.tracks.addLocalSubtitle(selectedFile, secondary)
    }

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

    onOpenChanged: {
        root.closing = !open
        if (open) closeTimer.stop()
        else closeTimer.restart()
    }
    z: 40

    // Dim + click-catch scrim.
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

    // The panel itself, docked to the right and slid off-screen when closed.
    Rectangle {
        id: panel
        width: Math.min(360, root.width * 0.9)
        height: parent.height
        anchors.top: parent.top
        x: root.open ? parent.width - width : parent.width
        // Player is intentionally always dark; see docs/protocol.md.
        color: tokens.panelColor

        Behavior on x {
            NumberAnimation { duration: tokens.panelSlideDuration; easing.type: Easing.OutCubic }
        }

        // Swallow clicks so they don't reach the scrim.
        MouseArea { anchors.fill: parent }

        // Left edge divider line.
        Rectangle {
            width: 1
            height: parent.height
            color: FluTheme.dividerColor
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 18

            // Header.
            RowLayout {
                Layout.fillWidth: true
                FluText {
                    textFormat: Text.PlainText
                    text: qsTr("播放设置")
                    font: tokens.title
                    Layout.fillWidth: true
                }
                IconButton {
                    iconSource: FluentIcons.ChromeClose
                    iconSize: 14
                    tip: qsTr("关闭")
                    width: 32
                    height: 32
                    onClicked: root.open = false
                }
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
                    spacing: 20

                    // --- Playback speed ------------------------------------
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        FluText {
                            textFormat: Text.PlainText
                            text: qsTr("播放速度")
                            font: tokens.bodyStrong
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 8
                            Repeater {
                                model: [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
                                delegate: Rectangle {
                                    required property real modelData
                                    property bool active: root.player
                                        && Math.abs(root.player.speed - modelData) < 0.01
                                    width: 56
                                    height: 32
                                    radius: tokens.radiusChip
                                    color: active ? FluTheme.primaryColor
                                                  : FluTheme.itemNormalColor
                                    border.width: active ? 0 : 1
                                    border.color: FluTheme.dividerColor
                                    FluText {
                                        textFormat: Text.PlainText
                                        anchors.centerIn: parent
                                        text: modelData.toFixed(2) + "x"
                                        color: parent.active ? "white"
                                                             : FluTheme.fontPrimaryColor
                                        font: tokens.caption
                                    }
                                    // A check mark in addition to colour / border,
                                    // so the active speed is not conveyed by
                                    // colour alone (P2-5).
                                    FluIcon {
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: 2
                                        iconSource: FluentIcons.CheckMark
                                        iconSize: 10
                                        iconColor: "white"
                                        visible: parent.active
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.player.setSpeed(parent.modelData)
                                    }
                                }
                            }
                        }
                    }

                    FluDivider { Layout.fillWidth: true }

                    // --- Video dynamic range -------------------------------
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        visible: session !== null
                                  && session.videoDisplayKind !== "Unknown"
                        FluText {
                            textFormat: Text.PlainText
                            text: qsTr("视频动态范围")
                            font: tokens.bodyStrong
                        }
                        FluText {
                            textFormat: Text.PlainText
                            text: session !== null ? session.videoDisplayKind : ""
                            font: tokens.body
                        }
                    }

                    FluDivider { Layout.fillWidth: true }

                    // --- Version (MediaSource) ------------------------------
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        visible: session.sources.length > 1
                        FluText {
                            textFormat: Text.PlainText
                            text: qsTr("版本")
                            font: tokens.bodyStrong
                        }
                        Repeater {
                            model: session.sources
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                property bool rowSelected:
                                    modelData.id === session.currentSourceId

                                Layout.fillWidth: true
                                implicitHeight: col.implicitHeight + 14
                                radius: tokens.radiusChip
                                enabled: !session.switching
                                color: sourceMouse.containsMouse
                                    ? FluTheme.itemHoverColor : "transparent"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10
                                    FluIcon {
                                        iconSource: FluentIcons.AcceptMedium
                                        iconSize: 14
                                        opacity: rowSelected ? 1 : 0
                                        Layout.preferredWidth: 16
                                    }
                                    ColumnLayout {
                                        id: col
                                        Layout.fillWidth: true
                                        spacing: 2
                                        FluText {
                                            textFormat: Text.PlainText
                                            Layout.fillWidth: true
                                            text: modelData.title
                                            elide: Text.ElideRight
                                            color: rowSelected ? FluTheme.primaryColor
                                                               : FluTheme.fontPrimaryColor
                                        }
                                        FluText {
                                            textFormat: Text.PlainText
                                            Layout.fillWidth: true
                                            text: modelData.detail
                                            visible: text !== ""
                                            elide: Text.ElideRight
                                            font: tokens.caption
                                            color: FluTheme.fontSecondaryColor
                                        }
                                    }
                                }
                                MouseArea {
                                    id: sourceMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        session.switchSource(index)
                                        root.open = false
                                    }
                                }
                            }
                        }
                    }

                    FluDivider {
                        Layout.fillWidth: true
                        visible: session.sources.length > 1
                    }

                    // --- Audio track ---------------------------------------
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        visible: root.tracks && root.tracks.audioTracks.count > 0
                        FluText {
                            textFormat: Text.PlainText
                            text: qsTr("音轨")
                            font: tokens.bodyStrong
                        }
                        Repeater {
                            model: root.tracks ? root.tracks.audioTracks : null
                            delegate: TrackRow {
                                required property int index
                                required property string label
                                required property bool selected
                                Layout.fillWidth: true
                                rowLabel: label
                                rowSelected: selected
                                onPicked: root.tracks.selectAudioRow(index)
                            }
                        }
                    }

                    FluDivider {
                        Layout.fillWidth: true
                        visible: root.tracks && root.tracks.audioTracks.count > 0
                    }

                    // --- Subtitle track ------------------------------------
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        FluText {
                            textFormat: Text.PlainText
                            text: qsTr("字幕")
                            font: tokens.bodyStrong
                        }
                        Repeater {
                            model: root.tracks ? root.tracks.subtitleTracks : null
                            delegate: TrackRow {
                                required property int index
                                required property string label
                                required property bool selected
                                Layout.fillWidth: true
                                rowLabel: label
                                rowSelected: selected
                                onPicked: root.tracks.selectSubtitleRow(index)
                            }
                        }
                    }

                    FluDivider { Layout.fillWidth: true }

                    // --- Secondary subtitle track -------------------------
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        visible: root.tracks
                            && root.tracks.secondarySubtitleTracks.count > 1
                        FluText {
                            textFormat: Text.PlainText
                            text: qsTr("次字幕")
                            font: tokens.bodyStrong
                        }
                        Repeater {
                            model: root.tracks
                                ? root.tracks.secondarySubtitleTracks : null
                            delegate: TrackRow {
                                required property int index
                                required property string label
                                required property bool selected
                                Layout.fillWidth: true
                                rowLabel: label
                                rowSelected: selected
                                onPicked:
                                    root.tracks.selectSecondarySubtitleRow(index)
                            }
                        }
                    }

                    FluDivider {
                        Layout.fillWidth: true
                        visible: root.tracks
                            && root.tracks.secondarySubtitleTracks.count > 1
                    }

                    // --- Subtitle files & appearance ------------------------
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        FluText {
                            textFormat: Text.PlainText
                            text: qsTr("字幕")
                            font: tokens.bodyStrong
                            visible: !(root.tracks && root.tracks.audioTracks.count > 0)
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 8
                            FluButton {
                                text: qsTr("添加字幕文件…")
                                onClicked: { subtitleFileDialog.secondary = false; subtitleFileDialog.open() }
                            }
                            FluButton {
                                text: qsTr("添加次字幕文件…")
                                onClicked: { subtitleFileDialog.secondary = true; subtitleFileDialog.open() }
                            }
                            FluButton {
                                text: qsTr("在线搜索字幕…")
                                onClicked: { root.open = false; root.onlineSubtitleRequested(true) }
                            }
                            FluButton {
                                text: qsTr("在线搜索次字幕…")
                                onClicked: { root.open = false; root.onlineSubtitleRequested(false) }
                            }
                            FluButton {
                                text: qsTr("字幕样式…")
                                onClicked: {
                                    root.open = false
                                    root.subtitleStyleRequested()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // A selectable track row (checkmark + label) used for audio + subtitle lists.
    component TrackRow: Rectangle {
        property string rowLabel: ""
        property bool rowSelected: false
        signal picked()

        implicitHeight: 38
        radius: tokens.radiusChip
        color: mouse.containsMouse ? FluTheme.itemHoverColor : "transparent"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 10
            FluIcon {
                iconSource: FluentIcons.AcceptMedium
                iconSize: 14
                opacity: rowSelected ? 1 : 0
                Layout.preferredWidth: 16
            }
            FluText {
                textFormat: Text.PlainText
                text: rowLabel
                Layout.fillWidth: true
                elide: Text.ElideRight
                color: rowSelected ? FluTheme.primaryColor
                                   : FluTheme.fontPrimaryColor
            }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: picked()
        }
    }
}
