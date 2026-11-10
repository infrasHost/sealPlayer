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
    // True only while the slide-out animation is running.
    property bool closing: false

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
    z: 40

    onOpenChanged: {
        root.closing = !open
        if (open) closeTimer.stop()
        else closeTimer.restart()
        if (open) list.positionViewAtIndex(
                           Math.max(0, session.playlist.currentIndex),
                           ListView.Center)
    }

    // Keyboard activation of a row (Enter / Space / Accessible press).
    function activateRow(i) {
        if (i < 0 || i >= session.playlist.count) return
        session.playPlaylistIndex(i)
        root.open = false
    }

    // Main.qml calls this when the panel opens so the ListView, not the
    // always-focused shortcuts Item, receives the arrow keys.
    function focusResults() {
        list.forceActiveFocus()
    }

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
                    textFormat: Text.PlainText
                    text: qsTr("剧集")
                    font: tokens.title
                    color: "white"
                    Layout.fillWidth: true
                }
                FluText {
                    textFormat: Text.PlainText
                    text: (session.playlist.currentIndex + 1) + " / "
                          + session.playlist.count
                    color: Qt.rgba(1, 1, 1, 0.6)
                    font: tokens.caption
                }
                IconButton {
                    id: closeButton
                    iconSource: FluentIcons.ChromeClose
                    iconSize: 14
                    tip: qsTr("关闭")
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    KeyNavigation.tab: list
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

                // Single tab stop for the whole list; arrow keys move the
                // current item, Enter / Space activate it.
                focus: root.open
                activeFocusOnTab: true
                onCurrentIndexChanged:
                    positionViewAtIndex(currentIndex, ListView.Contain)
                Keys.onUpPressed:
                    list.currentIndex = Math.max(0, list.currentIndex - 1)
                Keys.onDownPressed:
                    list.currentIndex = Math.min(list.count - 1, list.currentIndex + 1)
                Keys.onReturnPressed: root.activateRow(list.currentIndex)
                Keys.onSpacePressed: root.activateRow(list.currentIndex)
                Accessible.role: Accessible.List
                Accessible.name: qsTr("剧集列表")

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
                    // 2px accent focus ring (same treatment as ControlBar's
                    // keyboard buttons), only while the list itself is focused.
                    border.width: (list.activeFocus && ListView.isCurrentItem) ? 2 : 0
                    border.color: FluTheme.primaryColor

                    Accessible.role: Accessible.ListItem
                    Accessible.name: (isCurrent ? qsTr("正在播放") + " · " : "") + title
                    Accessible.description: runtime
                    Accessible.onPressAction: root.activateRow(row.index)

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
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                text: row.title
                                font: tokens.bodyStrong
                                color: row.isCurrent ? FluTheme.primaryColor : "white"
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                            // A textual "now playing" marker so the current row
                            // is not identified by colour alone (P2-5).
                            FluText {
                                textFormat: Text.PlainText
                                text: (row.isCurrent ? qsTr("正在播放") + " · " : "") + row.runtime
                                font: tokens.caption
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
                            list.currentIndex = row.index
                            list.forceActiveFocus()
                            root.activateRow(row.index)
                        }
                    }
                }
            }
        }
    }
}
