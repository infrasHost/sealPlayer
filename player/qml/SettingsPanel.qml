import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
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

    anchors.fill: parent
    visible: open || panel.x < parent.width
    z: 40

    // Dim + click-catch scrim.
    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: root.open ? 0.4 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
        MouseArea {
            anchors.fill: parent
            enabled: root.open
            onClicked: root.open = false
        }
    }

    // Format seconds as a signed one-decimal value (subtitle delay).
    function fmtDelay(s) {
        return (s > 0 ? "+" : "") + s.toFixed(1) + "s";
    }

    // The panel itself, docked to the right and slid off-screen when closed.
    Rectangle {
        id: panel
        width: Math.min(360, root.width * 0.9)
        height: parent.height
        anchors.top: parent.top
        x: root.open ? parent.width - width : parent.width
        color: FluTheme.dark ? Qt.rgba(0.13, 0.13, 0.13, 0.96)
                             : Qt.rgba(0.96, 0.96, 0.96, 0.96)

        Behavior on x {
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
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
                    text: qsTr("播放设置")
                    font: FluTextStyle.Title
                    Layout.fillWidth: true
                }
                IconButton {
                    iconSource: FluentIcons.ChromeClose
                    iconSize: 14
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
                            text: qsTr("播放速度")
                            font: FluTextStyle.BodyStrong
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
                                    radius: 6
                                    color: active ? FluTheme.primaryColor
                                                  : FluTheme.itemNormalColor
                                    border.width: active ? 0 : 1
                                    border.color: FluTheme.dividerColor
                                    FluText {
                                        anchors.centerIn: parent
                                        text: modelData.toFixed(2) + "x"
                                        color: parent.active ? "white"
                                                             : FluTheme.fontPrimaryColor
                                        font: FluTextStyle.Caption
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

                    // --- Audio track ---------------------------------------
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        visible: root.tracks && root.tracks.audioTracks.count > 0
                        FluText {
                            text: qsTr("音轨")
                            font: FluTextStyle.BodyStrong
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
                            text: qsTr("字幕")
                            font: FluTextStyle.BodyStrong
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
                            text: qsTr("次字幕")
                            font: FluTextStyle.BodyStrong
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

                    // --- Subtitle appearance -------------------------------
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        FluText {
                            text: qsTr("字幕大小")
                            font: FluTextStyle.BodyStrong
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            FluSlider {
                                id: subSizeSlider
                                Layout.fillWidth: true
                                from: 20
                                to: 100
                                value: session.subtitleFontSize
                                tooltipEnabled: false
                                onValueChanged:
                                    if (root.player)
                                        root.player.setSubtitleFontSize(Math.round(value))
                            }
                            FluText {
                                text: Math.round(subSizeSlider.value)
                                Layout.preferredWidth: 32
                                horizontalAlignment: Text.AlignRight
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        FluText {
                            text: qsTr("字幕延迟")
                            font: FluTextStyle.BodyStrong
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            FluSlider {
                                id: subDelaySlider
                                Layout.fillWidth: true
                                from: -100
                                to: 100
                                value: 0
                                tooltipEnabled: false
                                onValueChanged:
                                    if (root.player)
                                        root.player.setSubtitleDelay(value / 10.0)
                            }
                            FluText {
                                text: root.fmtDelay(subDelaySlider.value / 10.0)
                                Layout.preferredWidth: 48
                                horizontalAlignment: Text.AlignRight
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
        radius: 6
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
