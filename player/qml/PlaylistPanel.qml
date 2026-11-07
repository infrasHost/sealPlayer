import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import FluentUI

// Right-side slide-in episode list (mirrors the reference player's
// PlaylistSheet): thumbnail, "S1E2 · title", runtime, watched tick / progress
// bar, and the playing row highlighted. Tapping a row switches to that
// episode via session.playPlaylistIndex().
Item {
    id: root

    // Uses the `session` (PlaybackSession) context property directly.
    property bool open: false

    DesignTokens { id: tokens }

    anchors.fill: parent
    visible: open || panel.x < parent.width
    z: 40

    onOpenChanged: if (open) list.positionViewAtIndex(
                           Math.max(0, session.playlist.currentIndex),
                           ListView.Center)

    Rectangle {
        anchors.fill: parent
        color: tokens.scrimColor
        opacity: root.open ? 0.3 : 0
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        MouseArea {
            anchors.fill: parent
            enabled: root.open
            onClicked: root.open = false
        }
    }

    Rectangle {
        id: panel
        width: Math.min(400, root.width * 0.9)
        height: parent.height
        anchors.top: parent.top
        x: root.open ? parent.width - width : parent.width
        // Player is intentionally always dark; see docs/protocol.md.
        color: tokens.panelColor

        Behavior on x {
            NumberAnimation { duration: tokens.panelSlideDuration; easing.type: Easing.OutCubic }
        }

        MouseArea { anchors.fill: parent }

        Rectangle {
            width: 1
            height: parent.height
            color: FluTheme.dividerColor
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                FluText {
                    text: qsTr("剧集")
                    font: FluTextStyle.Title
                    color: "white"
                    Layout.fillWidth: true
                }
                FluText {
                    text: (session.playlist.currentIndex + 1) + " / "
                          + session.playlist.count
                    color: Qt.rgba(1, 1, 1, 0.6)
                    font: FluTextStyle.Caption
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

            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                model: session.playlist
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: FluScrollBar {}

                delegate: Rectangle {
                    id: row
                    required property int index
                    required property string title
                    required property string runtime
                    required property string imageUrl
                    required property bool played
                    required property real playedPercent
                    required property bool isCurrent

                    width: list.width
                    height: 84
                    radius: tokens.radiusCard
                    color: rowMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10)
                         : (isCurrent ? Qt.rgba(1, 1, 1, 0.06) : "transparent")

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 10

                        // Thumbnail with watched tick + progress strip.
                        Rectangle {
                            Layout.preferredWidth: 128
                            Layout.preferredHeight: 72
                            radius: tokens.radiusChip
                            color: Qt.rgba(1, 1, 1, 0.08)
                            clip: true

                            Image {
                                anchors.fill: parent
                                source: row.imageUrl
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                visible: status === Image.Ready
                            }
                            FluIcon {
                                anchors.centerIn: parent
                                iconSource: FluentIcons.Video
                                iconSize: 22
                                iconColor: Qt.rgba(1, 1, 1, 0.35)
                                visible: row.imageUrl === ""
                            }
                            FluIcon {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 4
                                iconSource: FluentIcons.CheckMark
                                iconSize: 14
                                iconColor: FluTheme.primaryColor
                                visible: row.played
                            }
                            Rectangle {
                                anchors.left: parent.left
                                anchors.bottom: parent.bottom
                                height: 3
                                width: parent.width * Math.min(1, row.playedPercent / 100)
                                color: FluTheme.primaryColor
                                visible: row.playedPercent > 0 && !row.played
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            FluText {
                                Layout.fillWidth: true
                                text: row.title
                                font: FluTextStyle.BodyStrong
                                color: row.isCurrent ? FluTheme.primaryColor : "white"
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                            // A textual "now playing" marker so the current row
                            // is not identified by colour alone (P2-5).
                            FluText {
                                text: (row.isCurrent ? qsTr("正在播放") + " · " : "") + row.runtime
                                font: FluTextStyle.Caption
                                color: row.isCurrent ? FluTheme.primaryColor
                                                     : Qt.rgba(1, 1, 1, 0.6)
                                visible: text !== ""
                            }
                        }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            session.playPlaylistIndex(row.index)
                            root.open = false
                        }
                    }
                }
            }
        }
    }
}
