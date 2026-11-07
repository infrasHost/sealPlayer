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
    // control is disabled or explicitly marked active. The player is always dark,
    // so there is no light-theme branch to select here.
    // Player is intentionally always dark; see docs/protocol.md.
    iconColor: !enabled
        ? Qt.rgba(1, 1, 1, 0.35)
        : (active ? FluTheme.primaryColor : Qt.rgba(1, 1, 1, 0.95))

    normalColor: "transparent"
    hoverColor: Qt.rgba(1, 1, 1, 0.14)
    pressedColor: Qt.rgba(1, 1, 1, 0.22)

    // Screen readers get the action name, and the disabled state is spelled out
    // so it is never conveyed by the 0.35 alpha alone (P2-5).
    Accessible.role: Accessible.Button
    Accessible.name: tip
    Accessible.description: enabled ? "" : qsTr("（已禁用）")

    // 2px focus ring for keyboard users (P1-2). Re-draw the FluentUI
    // background so the ring can share its rounded surface; `control.color`
    // keeps the original hover / press / disabled tint intact.
    background: Rectangle {
        radius: control.radius
        color: control.color
        border.width: control.activeFocus ? 2 : 0
        border.color: FluTheme.primaryColor
    }
}
