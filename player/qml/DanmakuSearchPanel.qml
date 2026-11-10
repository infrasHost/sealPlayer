import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import FluentUI

// Danmaku search (mirrors the reference /danmuSearch window): search a series
// on dandanplay, pick the episode, and load its comments. The same panel
// shows the candidates of the "match this file" action.
Item {
    id: root

    property bool open: false
    // True only while the slide-out animation is running.
    property bool closing: false
    // 0 = search, 1 = episodes of a series, 2 = file match candidates.
    property int page: 0
    property string currentAnimeTitle: ""

    readonly property var manager: session ? session.danmaku : null
    readonly property var searchState: manager ? manager.searchState
        : ({ status: 0, results: [], errorMessage: "" })
    readonly property var detailsState: manager ? manager.detailsState
        : ({ status: 0, episodes: [], errorMessage: "" })
    readonly property var matchState: manager ? manager.matchState
        : ({ status: 0, matches: [], errorMessage: "" })
    readonly property int statusIdle: 0
    readonly property int statusLoading: 1
    readonly property int statusSuccess: 2
    readonly property int statusFailure: 3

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
    z: 47

    onOpenChanged: {
        root.closing = !open
        if (open) closeTimer.stop()
        else closeTimer.restart()
        if (open && root.manager) {
            if (root.page === 0 && keywordBox.text.length === 0)
                keywordBox.text = session.danmakuSearchKeyword
            if (root.page === 0)
                root.manager.searchAnime(keywordBox.text)
        }
    }

    function showSearch() {
        root.page = 0
        root.open = true
    }

    function showMatches() {
        root.page = 2
        root.open = true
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
        width: Math.min(520, root.width * 0.92)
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
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                FluText {
                    textFormat: Text.PlainText
                    text: root.page === 0 ? qsTr("搜索弹幕")
                        : (root.page === 1 ? qsTr("选择剧集") : qsTr("匹配结果"))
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

            // --- search box (page 0) -----------------------------------------
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                visible: root.page === 0
                FluTextBox {
                    id: keywordBox
                    Layout.fillWidth: true
                    cleanEnabled: false
                    placeholderText: qsTr("输入剧名或影片名")
                    onTextChanged: debounce.restart()
                    Timer {
                        id: debounce
                        interval: 500
                        repeat: false
                        onTriggered: if (root.manager)
                            root.manager.searchAnime(keywordBox.text)
                    }
                }
            }

            FluText {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                visible: root.manager && !root.manager.credentialsConfigured
                         && root.page !== 2
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                color: FluTheme.fontSecondaryColor
                font: tokens.caption
                text: qsTr("尚未配置弹幕接口凭据，请在「弹幕」设置中填写 AppId 与 AppSecret。")
            }

            // --- result lists --------------------------------------------------
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // loading
                Item {
                    anchors.fill: parent
                    visible: root.page === 0
                             && root.searchState.status === root.statusLoading
                    FluProgressRing { anchors.centerIn: parent }
                }

                // failure
                ColumnLayout {
                    anchors.fill: parent
                    visible: (root.page === 0
                              && root.searchState.status === root.statusFailure)
                             || (root.page === 1
                              && root.detailsState.status === root.statusFailure)
                             || (root.page === 2
                              && root.matchState.status === root.statusFailure)
                    Item { Layout.fillHeight: true }
                    FluIcon {
                        Layout.alignment: Qt.AlignHCenter
                        iconSource: FluentIcons.Error
                        iconSize: 40
                        iconColor: FluTheme.fontSecondaryColor
                    }
                    FluText {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        color: FluTheme.fontSecondaryColor
                        text: {
                            var message = ""
                            if (root.page === 0)
                                message = root.searchState.errorMessage
                            else if (root.page === 1)
                                message = root.detailsState.errorMessage
                            else
                                message = root.matchState.errorMessage
                            return message !== undefined && message !== null
                                   && message.length > 0 ? message : qsTr("加载失败")
                        }
                    }
                    FluButton {
                        Layout.alignment: Qt.AlignHCenter
                        text: qsTr("重试")
                        onClicked: {
                            if (root.page === 0)
                                root.manager.searchAnime(keywordBox.text)
                            else if (root.page === 1)
                                root.manager.loadAnimeDetails(root.detailsState.animeId)
                        }
                    }
                    Item { Layout.fillHeight: true }
                }

                // search results
                ListView {
                    anchors.fill: parent
                    clip: true
                    visible: root.page === 0
                             && root.searchState.status === root.statusSuccess
                    spacing: 4
                    model: root.searchState.results
                    ScrollBar.vertical: FluScrollBar {}
                    delegate: Rectangle {
                        width: ListView.view.width
                        height: 64
                        radius: tokens.radiusChip
                        color: searchRowHover.containsMouse ? Qt.rgba(1, 1, 1, 0.08)
                                                     : "transparent"
                        MouseArea {
                            id: searchRowHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.currentAnimeTitle = modelData.animeTitle
                                root.page = 1
                                root.manager.loadAnimeDetails(modelData.animeId)
                            }
                        }
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 2
                            FluText {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                text: modelData.animeTitle
                                font: tokens.bodyStrong
                                elide: Text.ElideRight
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                FluText {
                                    textFormat: Text.PlainText
                                    text: modelData.typeDescription
                                    font: tokens.caption
                                    color: FluTheme.fontSecondaryColor
                                }
                                FluText {
                                    textFormat: Text.PlainText
                                    text: qsTr("共 %1 集")
                                          .arg(String(modelData.episodeCount !== undefined
                                                     ? modelData.episodeCount : 0))
                                    font: tokens.caption
                                    color: FluTheme.fontSecondaryColor
                                }
                            }
                        }
                    }
                }

                // episodes
                ListView {
                    anchors.fill: parent
                    clip: true
                    visible: root.page === 1
                             && root.detailsState.status === root.statusSuccess
                    spacing: 2
                    model: root.detailsState.episodes
                    ScrollBar.vertical: FluScrollBar {}
                    delegate: Rectangle {
                        width: ListView.view.width
                        height: 40
                        radius: tokens.radiusChip
                        color: episodeRowHover.containsMouse ? Qt.rgba(1, 1, 1, 0.08)
                                                     : "transparent"
                        MouseArea {
                            id: episodeRowHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.manager.loadEpisode(
                                    modelData.episodeId,
                                    root.currentAnimeTitle,
                                    modelData.episodeTitle)
                                root.open = false
                            }
                        }
                        FluText {
                            textFormat: Text.PlainText
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.episodeTitle !== ""
                                  ? modelData.episodeTitle
                                  : modelData.episodeNumber
                            font: tokens.body
                            elide: Text.ElideRight
                        }
                    }
                }

                // match candidates
                ListView {
                    anchors.fill: parent
                    clip: true
                    visible: root.page === 2
                             && root.matchState.status === root.statusSuccess
                    spacing: 4
                    model: root.matchState.matches
                    ScrollBar.vertical: FluScrollBar {}
                    delegate: Rectangle {
                        width: ListView.view.width
                        height: 56
                        radius: tokens.radiusChip
                        color: matchRowHover.containsMouse ? Qt.rgba(1, 1, 1, 0.08)
                                                     : "transparent"
                        MouseArea {
                            id: matchRowHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.manager.loadEpisode(
                                    modelData.episodeId,
                                    modelData.animeTitle,
                                    modelData.episodeTitle)
                                root.open = false
                            }
                        }
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 2
                            FluText {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                text: modelData.animeTitle
                                font: tokens.bodyStrong
                                elide: Text.ElideRight
                            }
                            FluText {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                text: modelData.episodeTitle
                                font: tokens.caption
                                color: FluTheme.fontSecondaryColor
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                // empty
                ColumnLayout {
                    anchors.fill: parent
                    visible: (root.page === 0
                              && root.searchState.status === root.statusSuccess
                              && root.searchState.results.length === 0)
                             || (root.page === 1
                              && root.detailsState.status === root.statusSuccess
                              && root.detailsState.episodes.length === 0)
                             || (root.page === 2
                              && root.matchState.status === root.statusSuccess
                              && root.matchState.matches.length === 0)
                    Item { Layout.fillHeight: true }
                    FluIcon {
                        Layout.alignment: Qt.AlignHCenter
                        iconSource: FluentIcons.Search
                        iconSize: 40
                        iconColor: FluTheme.fontSecondaryColor
                    }
                    FluText {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: qsTr("没有找到弹幕")
                        color: FluTheme.fontSecondaryColor
                    }
                    Item { Layout.fillHeight: true }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                FluButton {
                    text: qsTr("返回")
                    visible: root.page !== 0
                    onClicked: root.page = 0
                }
                Item { Layout.fillWidth: true }
                FluFilledButton {
                    text: qsTr("关闭")
                    onClicked: root.open = false
                }
            }
        }
    }
}
