import QtQuick
import QtQuick.Layouts
import FluentUI

// A centered spinner + label shown while the player is opening the file
// (initial load) or stalled refilling the network cache (buffering). Sits above
// the video surface, below the control bar. Non-interactive when hidden.
Item {
    id: root

    DesignTokens { id: tokens }

    // Driven by Main.qml from the MpvPlayer state.
    property bool active: false
    property string label: qsTr("正在加载…")

    visible: opacity > 0
    opacity: active ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

    // Dim the video a touch so the spinner reads clearly.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.35)
    }

    ColumnLayout {
        anchors.centerIn: parent
        spacing: 16

        FluProgressRing {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 56
            implicitHeight: 56
        }

        FluText {
            Layout.alignment: Qt.AlignHCenter
            text: root.label
            color: "white"
            font: tokens.body
        }
    }
}
