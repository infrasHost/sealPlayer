import QtQuick
import QtQuick.Controls.Basic
import FluentUI

// "Skip intro / outro" overlay (mirrors the reference SkipIntroOutroButton):
// a plain button in showButton mode, or a countdown button that auto-skips
// after 5 s unless clicked (which cancels for this segment).
Item {
    id: root

    DesignTokens { id: tokens }

    readonly property var skip: session.skip
    readonly property bool intro: skip && (skip.state === 1 || skip.state === 2)
    readonly property bool countdown: skip && (skip.state === 2 || skip.state === 4)

    visible: skip && skip.state !== 0
    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight

    Rectangle {
        id: button
        implicitWidth: label.implicitWidth + 48
        implicitHeight: 38
        radius: 6
        color: mouse.containsMouse ? Qt.rgba(68/255, 68/255, 68/255, 0.85)
                                   : Qt.rgba(62/255, 62/255, 62/255, 0.8)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.12)
        clip: true

        // Countdown progress fill.
        Rectangle {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            height: 3
            visible: root.countdown
            width: root.countdown
                   ? parent.width * (1 - root.skip.countdownMs / 5000)
                   : 0
            color: FluTheme.primaryColor
        }

        FluText {
            textFormat: Text.PlainText
            id: label
            anchors.centerIn: parent
            color: "white"
            font: tokens.bodyStrong
            text: {
                if (!root.skip) return ""
                var secs = Math.ceil(root.skip.countdownMs / 1000)
                if (root.countdown)
                    return root.intro ? qsTr("%1 秒后跳过片头，点击取消").arg(secs)
                                      : qsTr("%1 秒后跳过片尾，点击取消").arg(secs)
                return root.intro ? qsTr("跳过片头") : qsTr("跳过片尾")
            }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.countdown) root.skip.cancelSkip()
                else if (root.intro) root.skip.skipIntro()
                else root.skip.skipOutro()
            }
        }
    }
}
