import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import FluentUI

// Centered keyboard-shortcut reference (mirrors the reference ShortcutGuide).
Item {
    id: root

    property bool open: false

    DesignTokens { id: tokens }

    anchors.fill: parent
    visible: open
    z: 60

    readonly property var shortcuts: [
        { key: "Space",        action: qsTr("播放 / 暂停") },
        { key: "F",            action: qsTr("切换全屏") },
        { key: "Esc",          action: qsTr("退出全屏 / 关闭面板") },
        { key: "← / →", action: qsTr("快退 / 快进") },
        { key: "↑ / ↓", action: qsTr("调整音量") },
        { key: "M",            action: qsTr("静音") },
        { key: "PgUp / PgDn",  action: qsTr("上一章节 / 下一章节") },
        { key: "Shift + <",    action: qsTr("上一集") },
        { key: "Shift + >",    action: qsTr("下一集") },
        { key: "I",            action: qsTr("统计信息") },
        { key: "Ctrl + S",     action: qsTr("截图") },
        { key: qsTr("长按 → / 右键长按"), action: qsTr("倍速播放（松开恢复）") },
        { key: qsTr("右键单击"), action: qsTr("菜单") },
        { key: qsTr("双击"),     action: qsTr("切换全屏") },
        { key: qsTr("滚轮"),     action: qsTr("调整音量") }
    ]

    Rectangle {
        anchors.fill: parent
        color: tokens.scrimColor
        opacity: 0.45
        MouseArea {
            anchors.fill: parent
            onClicked: root.open = false
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(440, parent.width - 40)
        height: Math.min(content.implicitHeight + 40, parent.height - 40)
        radius: tokens.radiusDialog
        // Player is intentionally always dark; see docs/protocol.md.
        color: tokens.panelColor
        border.width: 1
        border.color: FluTheme.dividerColor
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: content
            anchors.fill: parent
            anchors.margins: 20
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                FluText {
                    textFormat: Text.PlainText
                    text: qsTr("快捷键")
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

            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: list.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: FluScrollBar {}

                ColumnLayout {
                    id: list
                    width: parent.width
                    spacing: 0
                    Repeater {
                        model: root.shortcuts
                        delegate: ColumnLayout {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            spacing: 0
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 8
                                Layout.bottomMargin: 8
                                spacing: 16
                                FluText {
                                    textFormat: Text.PlainText
                                    Layout.fillWidth: true
                                    text: modelData.action
                                    wrapMode: Text.WordWrap
                                }
                                Rectangle {
                                    implicitWidth: Math.max(keyLabel.implicitWidth + 20, 84)
                                    implicitHeight: 30
                                    radius: tokens.radiusChip
                                    // Player is intentionally always dark; see docs/protocol.md.
                                    color: Qt.rgba(1, 1, 1, 0.06)
                                    border.width: 1
                                    border.color: FluTheme.dividerColor
                                    FluText {
                                        textFormat: Text.PlainText
                                        id: keyLabel
                                        anchors.centerIn: parent
                                        text: modelData.key
                                        font: tokens.caption
                                    }
                                }
                            }
                            FluDivider {
                                Layout.fillWidth: true
                                visible: index < root.shortcuts.length - 1
                            }
                        }
                    }
                }
            }
        }
    }
}
