import QtQuick

// Shared design tokens for the always-dark player chrome, kept in sync with the
// main shell's app/lib/ui/theme.dart (SealRadius / SealSpace). The player QML
// directory is not a registered QML module, so panels instantiate this in place
// (`DesignTokens { id: tokens }`) instead of importing a singleton.
QtObject {
    // Corner radii.
    readonly property real radiusControl: 5
    readonly property real radiusCard: 7
    readonly property real radiusChip: 6
    readonly property real radiusDialog: 20

    // Spacing scale.
    readonly property real spaceXs: 4
    readonly property real spaceSm: 8
    readonly property real spaceMd: 12
    readonly property real spaceLg: 16
    readonly property real spaceXl: 24
    readonly property real spaceXxl: 32

    // Surfaces and motion.
    readonly property color panelColor: Qt.rgba(0.13, 0.13, 0.13, 0.96)
    readonly property color scrimColor: "black"
    readonly property int panelSlideDuration: 220
    readonly property int chromeDuration: 200

    // Typography. Sizes mirror FluentUI's FluTextStyle so switching the family
    // introduces no visual jump; SealType in app/lib/ui/theme.dart is the
    // semantic counterpart on the shell side.
    readonly property string fontFamily: "MiSans VF"
    readonly property font caption: Qt.font({ family: fontFamily, pixelSize: 12 })
    readonly property font body: Qt.font({ family: fontFamily, pixelSize: 13 })
    readonly property font bodyStrong: Qt.font({ family: fontFamily, pixelSize: 13, weight: Font.DemiBold })
    readonly property font title: Qt.font({ family: fontFamily, pixelSize: 28, weight: Font.DemiBold })
}
