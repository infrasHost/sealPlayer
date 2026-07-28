import QtQuick
import FluentUI

// A control-bar icon button: a FluIconButton pre-sized for the overlay chrome,
// with a semi-transparent hover/press treatment that reads well over video.
//
// Set `iconSource` to a FluentIcons value and handle `onClicked`. `tip` shows a
// tooltip label; `active` tints the icon with the accent color (e.g. an engaged
// toggle like mute).
FluIconButton {
    id: control

    property string tip: ""
    property bool active: false

    iconSize: 18
    implicitWidth: 40
    implicitHeight: 40
    radius: 6
    text: tip

    // Icons must stay readable over bright video, so keep them white unless the
    // control is disabled or explicitly marked active.
    iconColor: !enabled
        ? Qt.rgba(1, 1, 1, 0.35)
        : (active ? FluTheme.primaryColor : Qt.rgba(1, 1, 1, 0.95))

    normalColor: "transparent"
    hoverColor: Qt.rgba(1, 1, 1, 0.14)
    pressedColor: Qt.rgba(1, 1, 1, 0.22)
}
