import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import FluentUI

// Online subtitle search (mirrors the reference OnlineSubtitleSearch.qml):
// keyword box with 500 ms debounce, OpenSubtitles / ASSRT provider toggle,
// language filter (OpenSubtitles only), result list; clicking a row downloads
// it as the primary or secondary subtitle. ASSRT archives with several files
// open a second page where the files to download are ticked.
Item {
    id: root

    property bool open: false
    // True only while the slide-out animation is running.
    property bool closing: false
    // true: add as the main subtitle, false: as the secondary subtitle.
    property bool primarySub: true

    readonly property var manager: session.onlineSubtitles
    readonly property int providerOpenSubtitles: 0
    readonly property int providerAssrt: 1
    readonly property int statusLoading: 0
    readonly property int statusSuccess: 1
    readonly property int statusFailure: 2
    readonly property int statusSkipped: 3
    readonly property var languageOptions: [
        qsTr("简体中文"), qsTr("繁體中文"), qsTr("English"), qsTr("日本語"), qsTr("한국어")
    ]

    readonly property var searchState: manager ? manager.searchState : ({ status: 3, results: [], pagination: {} })
    readonly property var fileSelection: manager ? manager.fileSelectionState : ({ visible: false, files: [] })
    readonly property var progress: manager ? manager.downloadProgress : ({ completed: 0, total: 0 })
    readonly property bool downloading: progress.total > 0
    readonly property bool providerConfigured: manager
        ? (manager.provider === providerAssrt ? manager.assrtConfigured : manager.openSubtitlesConfigured)
        : false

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
    z: 46

    onOpenChanged: {
        root.closing = !open
        if (open) closeTimer.stop()
        else closeTimer.restart()
        if (open && manager) {
            manager.prepareForCurrentPlayback(session.subtitleSearchKeyword)
            keywordBox.text = manager.keyword
            debounce.restart()
        }
    }

    Connections {
        target: root.manager
        function onDirectSubtitleDownloadStarted() { root.open = false }
        function onSubtitleDownloadCompleted(count) { root.open = false }
    }

    function hasText(value) {
        return value !== undefined && value !== null && value.length > 0
    }

    function providerName(provider) {
        return provider === providerAssrt ? "ASSRT" : "OpenSubtitles"
    }

    function selectedFileCount() {
        var files = fileSelection.files || []
        var count = 0
        for (var i = 0; i < files.length; ++i) if (files[i].selected) ++count
        return count
    }

    function allFilesSelected() {
        var files = fileSelection.files || []
        if (files.length === 0) return false
        for (var i = 0; i < files.length; ++i) if (!files[i].selected) return false
        return true
    }

    function fileName(entry) {
        if (hasText(entry.file.fileName)) return entry.file.fileName
        if (hasText(entry.file.id)) return entry.file.id
        return qsTr("字幕文件")
    }

    // Keyboard activation of a search result (Enter / Space / Accessible
    // press). Mirrors rowArea.onClicked, including the downloading guard.
    function activateRow(i) {
        if (root.downloading || !root.manager) return
        var results = root.searchState.results || []
        if (i < 0 || i >= results.length) return
        root.manager.download(results[i], root.primarySub)
    }

    // Toggle one ASSRT file's selection. The list owns Space / Enter so a
    // single press fires exactly once (the inline FluCheckBox is not
    // tab-focusable and no longer has its own clickListener).
    function toggleFileAt(i) {
        if (root.downloading || !root.manager) return
        var files = root.fileSelection.files || []
        if (i < 0 || i >= files.length) return
        root.manager.updateFileSelection(files[i].file.id, !files[i].selected)
    }

    // Main.qml calls this when the panel opens. Focus whichever result list
    // is on screen; fall back to the keyword box while the search is still
    // loading so the always-focused shortcuts Item cannot swallow arrow keys.
    function focusResults() {
        if (root.fileSelection.visible === true)
            fileList.forceActiveFocus()
        else if (resultList.visible)
            resultList.forceActiveFocus()
        else
            keywordBox.forceActiveFocus()
    }

    Rectangle {
        anchors.fill: parent
        color: tokens.scrimColor
        opacity: root.open ? 0.4 : 0
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        MouseArea {
            anchors.fill: parent
            enabled: root.open && !root.downloading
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
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                FluText {
                    textFormat: Text.PlainText
                    text: root.primarySub ? qsTr("在线搜索字幕") : qsTr("在线搜索次字幕")
                    font: tokens.title
                    Layout.fillWidth: true
                }
                IconButton {
                    id: closeButton
                    iconSource: FluentIcons.ChromeClose
                    iconSize: 14
                    tip: qsTr("关闭")
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    enabled: !root.downloading
                    KeyNavigation.tab: keywordBox
                    onClicked: root.open = false
                }
            }

            // ---- search page -------------------------------------------------
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12
                visible: !root.fileSelection.visible

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    FluTextBox {
                        id: keywordBox
                        Layout.fillWidth: true
                        cleanEnabled: false
                        placeholderText: session.subtitleSearchKeyword !== "" ? session.subtitleSearchKeyword : qsTr("关键词")
                        KeyNavigation.tab: resultList
                        onTextChanged: debounce.restart()
                        Timer {
                            id: debounce
                            interval: 500
                            repeat: false
                            onTriggered: if (root.manager) root.manager.search(keywordBox.text)
                        }
                    }
                    FluComboBox {
                        id: languageBox
                        Layout.preferredWidth: 120
                        visible: root.manager && root.manager.provider === root.providerOpenSubtitles
                        model: root.languageOptions
                        currentIndex: root.manager ? root.manager.language : 0
                        onActivated: (index) => { if (root.manager) root.manager.updateLanguage(index) }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: [
                            { text: "OpenSubtitles", value: root.providerOpenSubtitles },
                            { text: "ASSRT", value: root.providerAssrt }
                        ]
                        delegate: FluButton {
                            readonly property bool selected: root.manager && root.manager.provider === modelData.value
                            text: modelData.text
                            // Player is intentionally always dark; see docs/protocol.md.
                            normalColor: selected ? FluTheme.primaryColor
                                                  : Qt.rgba(62 / 255, 62 / 255, 62 / 255, 1)
                            hoverColor: selected ? FluTheme.primaryColor
                                                 : Qt.rgba(68 / 255, 68 / 255, 68 / 255, 1)
                            textColor: selected ? Qt.rgba(0, 0, 0, 1)
                                                : FluTheme.fontPrimaryColor
                            onClicked: if (root.manager) root.manager.updateProvider(modelData.value)
                        }
                    }
                    Item { Layout.fillWidth: true }
                    FluText {
                        textFormat: Text.PlainText
                        text: qsTr("字幕由 %1 提供").arg(root.providerName(root.manager ? root.manager.provider : 0))
                        font: tokens.caption
                        color: FluTheme.fontSecondaryColor
                    }
                }

                // Missing credential hint (set in the shell's settings).
                FluText {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    visible: root.manager && !root.providerConfigured
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    color: FluTheme.fontSecondaryColor
                    text: root.manager && root.manager.provider === root.providerAssrt
                          ? qsTr("尚未设置 ASSRT Token，请在主程序「设置 → 播放器 → 在线字幕」中填写。")
                          : qsTr("尚未设置 OpenSubtitles API Key，请在主程序「设置 → 播放器 → 在线字幕」中填写。")
                }

                // Loading
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.searchState.status === root.statusLoading
                    FluProgressRing { anchors.centerIn: parent }
                }

                // Failure
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.searchState.status === root.statusFailure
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
                        text: root.hasText(root.searchState.errorMessage)
                              ? qsTr("加载失败：%1").arg(root.searchState.errorMessage) : qsTr("加载失败")
                        color: FluTheme.fontSecondaryColor
                    }
                    FluButton {
                        Layout.alignment: Qt.AlignHCenter
                        text: qsTr("重试")
                        onClicked: if (root.manager) root.manager.retrySearch()
                    }
                    Item { Layout.fillHeight: true }
                }

                // Empty
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.searchState.status === root.statusSuccess
                             && root.searchState.results.length === 0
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
                        text: qsTr("没有找到字幕")
                        color: FluTheme.fontSecondaryColor
                    }
                    Item { Layout.fillHeight: true }
                }

                // Idle
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.searchState.status === root.statusSkipped
                }

                // Results
                ListView {
                    id: resultList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.searchState.status === root.statusSuccess
                             && root.searchState.results.length > 0
                    clip: true
                    spacing: 6
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: FluScrollBar {}
                    model: root.searchState.results

                    // Single tab stop; arrow keys select, Enter / Space
                    // download the current result.
                    focus: root.open && !root.fileSelection.visible
                    activeFocusOnTab: true
                    onCurrentIndexChanged:
                        positionViewAtIndex(currentIndex, ListView.Contain)
                    Keys.onUpPressed:
                        resultList.currentIndex = Math.max(0, resultList.currentIndex - 1)
                    Keys.onDownPressed:
                        resultList.currentIndex = Math.min(resultList.count - 1,
                                                           resultList.currentIndex + 1)
                    Keys.onReturnPressed: root.activateRow(resultList.currentIndex)
                    Keys.onSpacePressed: root.activateRow(resultList.currentIndex)
                    Accessible.role: Accessible.List
                    Accessible.name: qsTr("字幕搜索结果")

                    delegate: Rectangle {
                        id: resultRow
                        required property int index
                        width: resultList.width
                        height: row.implicitHeight + 20
                        radius: tokens.radiusChip
                        // Player is intentionally always dark; see docs/protocol.md.
                        color: rowArea.containsMouse
                               ? Qt.rgba(1, 1, 1, 0.08)
                               : Qt.rgba(1, 1, 1, 0.04)
                        border.width: (resultList.activeFocus
                                       && ListView.isCurrentItem) ? 2 : 0
                        border.color: FluTheme.primaryColor

                        Accessible.role: Accessible.ListItem
                        Accessible.name: root.hasText(modelData.title)
                                         ? modelData.title : String(modelData.id)
                        Accessible.onPressAction: root.activateRow(resultRow.index)

                        RowLayout {
                            id: row
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 12

                            Rectangle {
                                Layout.preferredWidth: 48
                                Layout.preferredHeight: 64
                                radius: tokens.radiusControl
                                // Player is intentionally always dark; see docs/protocol.md.
                                color: Qt.rgba(1, 1, 1, 0.08)
                                clip: true
                                FluIcon {
                                    anchors.centerIn: parent
                                    iconSource: FluentIcons.Subtitles
                                    iconSize: 22
                                    iconColor: FluTheme.fontSecondaryColor
                                    visible: !root.hasText(modelData.imageUrl) || poster.status !== Image.Ready
                                }
                                Image {
                                    id: poster
                                    anchors.fill: parent
                                    source: root.hasText(modelData.imageUrl) ? modelData.imageUrl : ""
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    visible: status === Image.Ready
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 3
                                FluText {
                                    textFormat: Text.PlainText
                                    Layout.fillWidth: true
                                    text: root.hasText(modelData.title) ? modelData.title : modelData.id
                                    font: tokens.bodyStrong
                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                                FluText {
                                    textFormat: Text.PlainText
                                    Layout.fillWidth: true
                                    visible: root.hasText(modelData.comments)
                                    text: modelData.comments
                                    font: tokens.caption
                                    color: FluTheme.fontSecondaryColor
                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                                FluText {
                                    textFormat: Text.PlainText
                                    Layout.fillWidth: true
                                    visible: root.hasText(modelData.subtitleFormat)
                                    text: qsTr("格式：%1").arg(modelData.subtitleFormat)
                                    font: tokens.caption
                                    color: FluTheme.fontSecondaryColor
                                }
                                FluText {
                                    textFormat: Text.PlainText
                                    Layout.fillWidth: true
                                    visible: root.hasText(modelData.language)
                                    text: qsTr("语言：%1").arg(modelData.language)
                                    font: tokens.caption
                                    color: FluTheme.fontSecondaryColor
                                }
                                FluText {
                                    textFormat: Text.PlainText
                                    Layout.fillWidth: true
                                    visible: modelData.downloadCount > 0
                                    text: qsTr("下载次数：%1").arg(modelData.downloadCount)
                                    font: tokens.caption
                                    color: FluTheme.fontSecondaryColor
                                }
                            }
                        }
                        MouseArea {
                            id: rowArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            enabled: !root.downloading
                            onClicked: {
                                resultList.currentIndex = resultRow.index
                                resultList.forceActiveFocus()
                                root.activateRow(resultRow.index)
                            }
                        }
                    }

                    // ASSRT pagination footer (OpenSubtitles shows one page).
                    footer: Item {
                        width: resultList.width
                        height: root.manager && root.manager.provider === root.providerAssrt ? footerColumn.implicitHeight + 12 : 0
                        visible: height > 0
                        ColumnLayout {
                            id: footerColumn
                            width: parent.width
                            y: 6
                            spacing: 6
                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                visible: root.searchState.pagination.isLoadingMore === true
                                FluProgressRing { Layout.preferredWidth: 16; Layout.preferredHeight: 16; strokeWidth: 2 }
                                FluText { textFormat: Text.PlainText; text: qsTr("正在加载…"); font: tokens.caption; color: FluTheme.fontSecondaryColor }
                            }
                            FluButton {
                                Layout.alignment: Qt.AlignHCenter
                                visible: root.searchState.pagination.isLoadingMore !== true
                                         && root.hasText(root.searchState.pagination.errorMessage)
                                text: qsTr("重试")
                                onClicked: if (root.manager) root.manager.loadMore()
                            }
                            FluButton {
                                Layout.alignment: Qt.AlignHCenter
                                visible: root.searchState.pagination.isLoadingMore !== true
                                         && root.searchState.pagination.hasMore === true
                                         && !root.hasText(root.searchState.pagination.errorMessage)
                                text: qsTr("加载更多")
                                onClicked: if (root.manager) root.manager.loadMore()
                            }
                            FluText {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                visible: root.searchState.pagination.isLoadingMore !== true
                                         && root.searchState.pagination.hasMore !== true
                                         && !root.hasText(root.searchState.pagination.errorMessage)
                                text: qsTr("没有更多结果")
                                font: tokens.caption
                                color: FluTheme.fontSecondaryColor
                            }
                        }
                    }
                }
            }

            // ---- ASSRT file selection page ----------------------------------
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10
                visible: root.fileSelection.visible === true

                FluText {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    text: {
                        var r = root.fileSelection.result
                        if (!r) return ""
                        if (root.hasText(r.title)) return r.title
                        return root.hasText(r.id) ? r.id : ""
                    }
                    font: tokens.bodyStrong
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.fileSelection.loading === true
                    FluProgressRing { anchors.centerIn: parent }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.fileSelection.loading !== true && root.hasText(root.fileSelection.errorMessage)
                    Item { Layout.fillHeight: true }
                    FluText {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        text: qsTr("加载失败：%1").arg(root.fileSelection.errorMessage || "")
                        color: FluTheme.fontSecondaryColor
                    }
                    FluButton {
                        Layout.alignment: Qt.AlignHCenter
                        text: qsTr("重试")
                        onClicked: if (root.manager) root.manager.download(root.fileSelection.result, root.primarySub)
                    }
                    Item { Layout.fillHeight: true }
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: root.fileSelection.loading !== true && !root.hasText(root.fileSelection.errorMessage)
                    FluButton {
                        text: root.allFilesSelected() ? qsTr("取消全选") : qsTr("全选")
                        enabled: !root.downloading
                        onClicked: if (root.manager) root.manager.updateAllFileSelection(!root.allFilesSelected())
                    }
                    Item { Layout.fillWidth: true }
                    FluText {
                        textFormat: Text.PlainText
                        text: qsTr("已选择 %1 个文件").arg(root.selectedFileCount())
                        font: tokens.caption
                        color: FluTheme.fontSecondaryColor
                    }
                }

                ListView {
                    id: fileList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.fileSelection.loading !== true && !root.hasText(root.fileSelection.errorMessage)
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: FluScrollBar {}
                    model: root.fileSelection.files || []

                    // Single tab stop; Space / Enter toggle the current row's
                    // selection exactly once (the inline FluCheckBox is no
                    // longer independently clickable).
                    focus: root.open && root.fileSelection.visible === true
                    activeFocusOnTab: true
                    onCurrentIndexChanged:
                        positionViewAtIndex(currentIndex, ListView.Contain)
                    Keys.onUpPressed:
                        fileList.currentIndex = Math.max(0, fileList.currentIndex - 1)
                    Keys.onDownPressed:
                        fileList.currentIndex = Math.min(fileList.count - 1,
                                                         fileList.currentIndex + 1)
                    Keys.onReturnPressed: root.toggleFileAt(fileList.currentIndex)
                    Keys.onSpacePressed: root.toggleFileAt(fileList.currentIndex)
                    Accessible.role: Accessible.List
                    Accessible.name: qsTr("字幕文件列表")
                    delegate: Rectangle {
                        id: fileRowBg
                        required property int index
                        width: fileList.width
                        height: Math.max(fileRow.implicitHeight + 20, 48)
                        // Player is intentionally always dark; see docs/protocol.md.
                        color: index % 2 === 0
                               ? Qt.rgba(1, 1, 1, 0.06)
                               : Qt.rgba(1, 1, 1, 0.025)
                        border.width: (fileList.activeFocus
                                       && ListView.isCurrentItem) ? 2 : 0
                        border.color: FluTheme.primaryColor

                        Accessible.role: Accessible.CheckBox
                        Accessible.name: root.fileName(modelData)
                        Accessible.checkable: true
                        Accessible.checked: modelData.selected === true
                        Accessible.onPressAction: root.toggleFileAt(fileRowBg.index)

                        RowLayout {
                            id: fileRow
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 12
                            FluCheckBox {
                                checked: modelData.selected === true
                                enabled: !root.downloading
                                // Not a separate tab stop and no clickListener:
                                // the full-row MouseArea / list Keys own the
                                // single toggle, so a press fires exactly once.
                                activeFocusOnTab: false
                            }
                            FluText {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                text: root.fileName(modelData)
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: !root.downloading
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                fileList.currentIndex = fileRowBg.index
                                fileList.forceActiveFocus()
                                root.toggleFileAt(fileRowBg.index)
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Item { Layout.fillWidth: true }
                    FluButton {
                        text: qsTr("返回")
                        enabled: !root.downloading
                        onClicked: if (root.manager) root.manager.cancelFileSelection()
                    }
                    FluFilledButton {
                        visible: root.fileSelection.loading !== true && !root.hasText(root.fileSelection.errorMessage)
                        enabled: !root.downloading && root.selectedFileCount() > 0
                        text: root.downloading
                              ? qsTr("正在下载 %1/%2").arg(root.progress.completed).arg(root.progress.total)
                              : qsTr("下载所选")
                        onClicked: if (root.manager) root.manager.confirmFileSelection()
                    }
                }
            }
        }
    }
}
