import QtQuick
import QtQuick.Layouts
import FluentUI

// A centered spinner + label shown while the player is opening the file
// (initial load) or stalled refilling the network cache (buffering). When the
// session has a structured failure reason, the spinner is replaced by that
// text: an endless spinner with no explanation is exactly the failure mode
// this overlay must not produce. Sits above the video surface, below the
// control bar. Non-interactive when hidden.
Item {
    id: root

    DesignTokens { id: tokens }

    // Driven by Main.qml from the MpvPlayer state.
    property bool active: false
    property string label: qsTr("正在加载…")

    // Non-empty: show the redacted, structured reason instead of the spinner.
    // The native session owns the wording (it already names the diagnostic
    // log), so this component adds no extra translation strings.
    property string errorText: ""

    visible: opacity > 0
    opacity: active ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

    // Dim the video a touch so the spinner reads clearly. A failed load gets a
    // deeper scrim so the error text stays legible over a bright frame.
    Rectangle {
        anchors.fill: parent
        color: root.errorText !== "" ? Qt.rgba(0, 0, 0, 0.72) : Qt.rgba(0, 0, 0, 0.35)
        Behavior on color { ColorAnimation { duration: tokens.chromeDuration; easing.type: Easing.OutCubic } }
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - 2 * tokens.spaceXxl, 560)
        spacing: tokens.spaceLg

        FluProgressRing {
            visible: root.errorText === ""
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 56
            implicitHeight: 56
        }

        FluText {
            textFormat: Text.PlainText
            visible: root.errorText === ""
            Layout.alignment: Qt.AlignHCenter
            text: root.label
            color: "white"
            font: tokens.body
        }

        // Failure state: the message itself is the status (text redundancy,
        // never colour alone).
        FluText {
            textFormat: Text.PlainText
            visible: root.errorText !== ""
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: root.errorText
            color: "#F4F2F6"
            font: tokens.body
        }
    }
}
