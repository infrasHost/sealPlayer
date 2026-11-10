import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import FluentUI

// Subtitle appearance panel (mirrors the reference SubtitleSettings window):
// primary / secondary tabs, font, sync, size, position, border, shadow,
// scale, bold and ASS override. Every change applies live; the style is
// reported to the shell for persistence when the panel closes.
Item {
    id: root

    property bool open: false
    // True only while the slide-out animation is running.
    property bool closing: false
    property bool primary: true

    readonly property var style: session.subtitleStyle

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
        // Intentional: closing is the save point for live style edits.
        if (!open && style && style.dirty) style.save()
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
                spacing: 10
                FluText {
                    textFormat: Text.PlainText
                    text: qsTr("字幕样式")
                    font: tokens.title
                    Layout.fillWidth: true
                }
                // Primary / secondary tab switch ("1" / "2").
                Rectangle {
                    Layout.preferredWidth: 72
                    Layout.preferredHeight: 26
                    radius: tokens.radiusControl
                    // Player is intentionally always dark; see docs/protocol.md.
                    color: Qt.rgba(1, 1, 1, 0.05)
                    border.width: 1
                    border.color: FluTheme.dividerColor
                    Row {
                        anchors.fill: parent
                        anchors.margins: 2
                        spacing: 2
                        Repeater {
                            model: [true, false]
                            delegate: Rectangle {
                                required property bool modelData
                                width: 33
                                height: 20
                                radius: tokens.radiusControl
                                // Player is intentionally always dark; see docs/protocol.md.
                                color: root.primary === modelData
                                       ? Qt.rgba(1, 1, 1, 0.12)
                                       : "transparent"
                                FluText {
                                    textFormat: Text.PlainText
                                    anchors.centerIn: parent
                                    text: modelData ? "1" : "2"
                                    font: tokens.caption
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.primary = parent.modelData
                                }
                            }
                        }
                    }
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
                contentWidth: width
                contentHeight: content.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: FluScrollBar {}

                ColumnLayout {
                    id: content
                    width: parent.width
                    spacing: 18

                    // --- Font (primary only) ---------------------------------
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: root.primary
                        spacing: 6
                        FluText { textFormat: Text.PlainText; text: qsTr("字体"); font: tokens.bodyStrong }
                        FluComboBox {
                            id: fontBox
                            Layout.fillWidth: true
                            property var fonts: []
                            model: [qsTr("默认")].concat(fonts)
                            Component.onCompleted: {
                                fonts = root.style ? root.style.availableFonts() : []
                                var i = fonts.indexOf(root.style ? root.style.font : "")
                                currentIndex = i >= 0 ? i + 1 : 0
                            }
                            onActivated: (index) => {
                                root.style.font = index <= 0 ? "" : fonts[index - 1]
                            }
                        }
                    }

                    // --- Sync -------------------------------------------------
                    StyleSlider {
                        label: qsTr("字幕同步")
                        from: -30; to: 30; step: 0.1
                        value: root.primary ? root.style.delay : root.style.secondaryDelay
                        display: (value > 0 ? "+" : "") + value.toFixed(1) + " s"
                        onMoved: (v) => {
                            if (root.primary) root.style.delay = v
                            else root.style.secondaryDelay = v
                        }
                    }

                    // --- Size (primary) --------------------------------------
                    StyleSlider {
                        visible: root.primary
                        label: qsTr("字幕大小")
                        from: 20; to: 100; step: 1
                        value: root.style.fontSize
                        display: String(root.style.fontSize)
                        onMoved: (v) => root.style.fontSize = Math.round(v)
                    }

                    // --- Position ---------------------------------------------
                    StyleSlider {
                        label: qsTr("字幕位置")
                        from: 0; to: 150; step: 1
                        value: root.primary ? root.style.position : root.style.secondaryPosition
                        display: String(Math.round(value))
                        onMoved: (v) => {
                            if (root.primary) root.style.position = Math.round(v)
                            else root.style.secondaryPosition = Math.round(v)
                        }
                    }

                    // --- Border / shadow / scale (primary) --------------------
                    StyleSlider {
                        visible: root.primary
                        label: qsTr("描边")
                        from: 0; to: 12; step: 1
                        value: root.style.borderSize
                        display: String(root.style.borderSize)
                        onMoved: (v) => root.style.borderSize = Math.round(v)
                    }
                    StyleSlider {
                        visible: root.primary
                        label: qsTr("阴影偏移")
                        from: 0; to: 20; step: 1
                        value: root.style.shadowOffset
                        display: String(root.style.shadowOffset)
                        onMoved: (v) => root.style.shadowOffset = Math.round(v)
                    }
                    StyleSlider {
                        visible: root.primary
                        label: qsTr("缩放")
                        from: 0.1; to: 3; step: 0.1
                        value: root.style.scale
                        display: root.style.scale.toFixed(1) + "x"
                        onMoved: (v) => root.style.scale = v
                    }

                    // --- Bold (primary) ---------------------------------------
                    RowLayout {
                        Layout.fillWidth: true
                        visible: root.primary
                        FluText { textFormat: Text.PlainText; text: qsTr("粗体"); font: tokens.bodyStrong; Layout.fillWidth: true }
                        FluToggleSwitch {
                            checked: root.style.bold
                            onClicked: root.style.bold = checked
                        }
                    }

                    // --- ASS override -----------------------------------------
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        FluText { textFormat: Text.PlainText; text: qsTr("覆盖 ASS/SSA 样式"); font: tokens.bodyStrong }
                        FluComboBox {
                            Layout.fillWidth: true
                            readonly property var values: ["no", "yes", "scale", "force", "strip"]
                            model: [qsTr("否"), qsTr("是"), qsTr("仅缩放"), qsTr("强制"), qsTr("去除样式")]
                            currentIndex: values.indexOf(root.primary ? root.style.assOverride
                                                                      : root.style.secondaryAssOverride)
                            onActivated: (index) => {
                                if (root.primary) root.style.assOverride = values[index]
                                else root.style.secondaryAssOverride = values[index]
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 8
                        spacing: 8
                        FluButton {
                            text: qsTr("恢复默认")
                            onClicked: { root.style.resetDefaults(); fontBox.currentIndex = 0 }
                        }
                        Item { Layout.fillWidth: true }
                        FluFilledButton {
                            text: qsTr("完成")
                            onClicked: root.open = false
                        }
                    }
                }
            }
        }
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
