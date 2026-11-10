import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import FluentUI

// Danmaku settings (mirrors the reference /danmuSettings window): opacity,
// scale, scroll speed, track counts, sync offset, bold, merge duplicates,
// Chinese conversion, the dandanplay credentials, and the actions to search,
// match, open a local XML file or export the loaded comments.
Item {
    id: root

    property bool open: false
    // True only while the slide-out animation is running.
    property bool closing: false

    readonly property var manager: session ? session.danmaku : null
    readonly property var settings: manager ? manager.settings : ({})
    readonly property int statusIdle: 0
    readonly property int statusLoading: 1
    readonly property int statusSuccess: 2
    readonly property int statusFailure: 3

    // Ask Main.qml to open the search panel.
    signal searchRequested()
    // Ask Main.qml to open the match panel.
    signal matchRequested()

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
        if (open && root.manager) {
            root.manager.currentTitle = session.mediaTitle
        }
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
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                FluText {
                    textFormat: Text.PlainText
                    text: qsTr("弹幕")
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

            // --- loaded state ------------------------------------------------
            FluText {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                visible: root.manager && root.manager.commentCount > 0
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                color: FluTheme.fontSecondaryColor
                font: tokens.caption
                // QML's String.arg() takes one argument at a time.
                text: qsTr("已加载 %1 条弹幕 · %2")
                      .arg(String(root.manager ? root.manager.commentCount : 0))
                      .arg(root.manager && root.manager.sourceTitle
                           ? root.manager.sourceTitle : "")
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
                    spacing: 14

                    // --- display ------------------------------------------------
                    RowLayout {
                        Layout.fillWidth: true
                        FluText {
                            textFormat: Text.PlainText
                            text: qsTr("显示弹幕")
                            font: tokens.bodyStrong
                            Layout.fillWidth: true
                        }
                        FluToggleSwitch {
                            checked: root.manager ? root.manager.visible : false
                            onClicked: {
                                if (root.manager) root.manager.setVisible(checked)
                            }
                        }
                    }

                    StyleSlider {
                        label: qsTr("弹幕透明度")
                        from: 0; to: 1; step: 0.01
                        value: root.settings.opacity !== undefined ? root.settings.opacity : 1
                        display: Math.round(value * 100) + "%"
                        onMoved: (v) => root.manager.updateSetting("opacity", v)
                    }

                    StyleSlider {
                        label: qsTr("弹幕缩放")
                        from: 0.1; to: 3; step: 0.1
                        value: root.settings.scale !== undefined ? root.settings.scale : 1
                        display: value.toFixed(1) + "x"
                        onMoved: (v) => root.manager.updateSetting("scale", v)
                    }

                    StyleSlider {
                        label: qsTr("弹幕滚动速度")
                        from: 0.1; to: 3; step: 0.1
                        value: root.settings.scrollSpeed !== undefined
                               ? root.settings.scrollSpeed : 1
                        display: value.toFixed(1) + "x"
                        onMoved: (v) => root.manager.updateSetting("scrollSpeed", v)
                    }

                    StyleSlider {
                        label: qsTr("弹幕同步偏移")
                        from: -36; to: 36; step: 0.1
                        value: root.settings.syncOffsetMs !== undefined
                               ? root.settings.syncOffsetMs / 1000 : 0
                        display: (value > 0 ? "+" : "") + value.toFixed(1) + " s"
                        onMoved: (v) => root.manager.updateSetting("syncOffsetMs",
                                                                   Math.round(v * 1000))
                    }

                    StyleSlider {
                        label: qsTr("滚动弹幕最大行数")
                        from: 0; to: 20; step: 1
                        value: root.settings.maxScrollLines !== undefined
                               ? root.settings.maxScrollLines : 10
                        display: String(Math.round(value))
                        onMoved: (v) => root.manager.updateSetting("maxScrollLines",
                                                                   Math.round(v))
                    }

                    StyleSlider {
                        label: qsTr("顶部弹幕最大行数")
                        from: 0; to: 20; step: 1
                        value: root.settings.maxTopLines !== undefined
                               ? root.settings.maxTopLines : 5
                        display: String(Math.round(value))
                        onMoved: (v) => root.manager.updateSetting("maxTopLines",
                                                                   Math.round(v))
                    }

                    StyleSlider {
                        label: qsTr("底部弹幕最大行数")
                        from: 0; to: 20; step: 1
                        value: root.settings.maxBottomLines !== undefined
                               ? root.settings.maxBottomLines : 5
                        display: String(Math.round(value))
                        onMoved: (v) => root.manager.updateSetting("maxBottomLines",
                                                                   Math.round(v))
                    }

                    StyleSlider {
                        label: qsTr("屏幕最大弹幕数")
                        from: 10; to: 300; step: 10
                        value: root.settings.maxOnScreen !== undefined
                               ? root.settings.maxOnScreen : 100
                        display: String(Math.round(value))
                        onMoved: (v) => root.manager.updateSetting("maxOnScreen",
                                                                   Math.round(v))
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        FluText {
                            textFormat: Text.PlainText
                            text: qsTr("粗体")
                            font: tokens.bodyStrong
                            Layout.fillWidth: true
                        }
                        FluToggleSwitch {
                            checked: root.settings.bold !== undefined
                                     ? root.settings.bold : false
                            onClicked: root.manager.updateSetting("bold", checked)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        FluText {
                            textFormat: Text.PlainText
                            text: qsTr("合并重复弹幕")
                            font: tokens.bodyStrong
                            Layout.fillWidth: true
                        }
                        FluToggleSwitch {
                            checked: root.settings.mergeDuplicates !== undefined
                                     ? root.settings.mergeDuplicates : false
                            onClicked: root.manager.updateSetting("mergeDuplicates",
                                                                   checked)
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        FluText {
                            textFormat: Text.PlainText
                            text: qsTr("弹幕简繁体转换")
                            font: tokens.bodyStrong
                        }
                        FluComboBox {
                            Layout.fillWidth: true
                            readonly property var values: [0, 1, 2]
                            model: [qsTr("不转换"), qsTr("转简体"), qsTr("转繁体")]
                            currentIndex: {
                                var v = root.settings.chConvert !== undefined
                                        ? root.settings.chConvert : 0
                                var i = values.indexOf(v)
                                return i >= 0 ? i : 0
                            }
                            onActivated: (index) => root.manager.updateSetting(
                                "chConvert", values[index])
                        }
                    }

                    // --- dandanplay credentials ---------------------------------
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        FluText {
                            textFormat: Text.PlainText
                            text: qsTr("弹幕接口")
                            font: tokens.bodyStrong
                        }
                        FluText {
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            font: tokens.caption
                            color: FluTheme.fontSecondaryColor
                            text: qsTr("dandanplay 需要 AppId 与 AppSecret，请在 dandanplay 开放平台申请后填写；留空时只能使用本地弹幕文件。")
                        }
                        FluTextBox {
                            id: apiUrlBox
                            Layout.fillWidth: true
                            cleanEnabled: false
                            placeholderText: "https://api.dandanplay.net"
                            text: root.settings.apiUrl !== undefined
                                  ? root.settings.apiUrl : ""
                            onEditingFinished: root.manager.updateSetting(
                                "apiUrl", apiUrlBox.text)
                        }
                        FluTextBox {
                            id: appIdBox
                            Layout.fillWidth: true
                            cleanEnabled: false
                            placeholderText: "AppId"
                            text: root.settings.appId !== undefined
                                  ? root.settings.appId : ""
                            onEditingFinished: root.manager.updateSetting(
                                "appId", appIdBox.text)
                        }
                        FluTextBox {
                            id: appSecretBox
                            Layout.fillWidth: true
                            cleanEnabled: false
                            placeholderText: "AppSecret"
                            text: root.settings.appSecret !== undefined
                                  ? root.settings.appSecret : ""
                            onEditingFinished: root.manager.updateSetting(
                                "appSecret", appSecretBox.text)
                        }
                    }

                    // --- actions -------------------------------------------------
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 8
                        rowSpacing: 8
                        FluButton {
                            text: qsTr("搜索弹幕…")
                            onClicked: root.searchRequested()
                        }
                        FluButton {
                            text: qsTr("匹配当前视频")
                            onClicked: root.matchRequested()
                        }
                        FluButton {
                            text: qsTr("打开本地弹幕")
                            onClicked: openDialog.open()
                        }
                        FluButton {
                            text: qsTr("导出弹幕")
                            enabled: root.manager && root.manager.commentCount > 0
                            onClicked: {
                                saveDialog.currentFile = root.manager
                                    ? root.manager.suggestedExportFileName() : ""
                                saveDialog.open()
                            }
                        }
                    }

                    FluButton {
                        Layout.fillWidth: true
                        text: qsTr("清空弹幕")
                        enabled: root.manager && root.manager.commentCount > 0
                        onClicked: root.manager.clearComments()
                    }

                    Item { Layout.preferredHeight: 8 }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                FluFilledButton {
                    text: qsTr("完成")
                    onClicked: root.open = false
                }
            }
        }
    }

    FileDialog {
        id: openDialog
        title: qsTr("打开弹幕文件")
        nameFilters: [qsTr("弹幕文件 (*.xml)"), qsTr("所有文件 (*)")]
        onAccepted: if (root.manager) root.manager.loadLocalFile(selectedFile)
    }

    FileDialog {
        id: saveDialog
        title: qsTr("导出弹幕")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "xml"
        nameFilters: [qsTr("弹幕文件 (*.xml)")]
        onAccepted: if (root.manager) root.manager.exportToFile(selectedFile)
    }

    // Labelled slider row with a value readout.
    component StyleSlider: ColumnLayout {
        property string label: ""
        property real from: 0
        property real to: 100
        property real step: 1
        property real value: 0
        property string display: ""
        signal moved(real value)

        Layout.fillWidth: true
        spacing: 4
        RowLayout {
            Layout.fillWidth: true
            FluText { textFormat: Text.PlainText; text: label; font: tokens.bodyStrong; Layout.fillWidth: true }
            FluText { textFormat: Text.PlainText; text: display; color: FluTheme.fontSecondaryColor }
        }
        FluSlider {
            id: slider
            Layout.fillWidth: true
            from: parent.from
            to: parent.to
            stepSize: parent.step
            tooltipEnabled: false
            value: parent.value
            onMoved: parent.moved(value)
        }
    }
}
