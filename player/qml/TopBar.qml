import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QWindowKit
import FluentUI

// Top overlay bar: a back button on the left, the media title in the centre, and
// the Windows caption buttons (minimize / maximize / close) on the right. The
// whole strip doubles as the draggable title bar: it registers itself with the
// QWindowKit agent passed in from Main.qml, and the interactive children opt
// back out of the drag region via setHitTestVisible / setSystemButton.
Item {
    id: root

    DesignTokens { id: tokens }

    // The QWindowKit WindowAgent (already set up on the window by Main.qml).
    property var windowAgent
    // The top-level window the caption buttons act on. In native video mode
    // this bar lives in a child overlay window, so Window.window would be the
    // overlay rather than the player window.
    property var hostWindow: root.Window.window
    // Native video mode: QWindowKit cannot hit-test a bar that lives in a
    // child window, so dragging / double-click-maximize is done here.
    property bool manualDrag: false
    // Title shown in the centre.
    property string mediaTitle: ""

    // Emitted when the user presses the leftmost back button. Main.qml maps this
    // to "stop playback and quit".
    signal backRequested()
    // "Stay on top" toggle (window flag is applied by Main.qml).
    property bool topmost: false
    signal topmostToggled()

    implicitHeight: 48

    // Maximize <-> restore (caption button and title double-click).
    function toggleMaximize() {
        var w = root.hostWindow
        if (!w) return
        if (w.visibility === Window.Maximized) w.showNormal()
        else w.showMaximized()
    }

    // Register this bar as the draggable title region and carve out the buttons.
    // Called by Main.qml *after* windowAgent.setup(window) — QWindowKit requires
    // setup() first, and a child's Component.onCompleted runs before the parent's,
    // so we cannot do this in our own onCompleted.
    function registerWithAgent() {
        if (!windowAgent || manualDrag)
            return
        windowAgent.setTitleBar(root)
        windowAgent.setSystemButton(WindowAgent.Minimize, minButton)
        windowAgent.setSystemButton(WindowAgent.Maximize, maxButton)
        windowAgent.setSystemButton(WindowAgent.Close, closeButton)
        windowAgent.setHitTestVisible(backButton, true)
        windowAgent.setHitTestVisible(pinButton, true)
    }

    // Drag fallback for native video mode (see manualDrag). Declared before
    // the buttons so they stay on top and keep their own clicks. Like the
    // QWindowKit title bar, it neither moves nor maximizes a fullscreen window.
    MouseArea {
        id: dragArea
        anchors.fill: parent
        enabled: root.manualDrag
        acceptedButtons: Qt.LeftButton
        readonly property bool fullScreen: !!root.hostWindow
            && root.hostWindow.visibility === Window.FullScreen
        property point pressPos
        property bool moveStarted: false
        // Start the system move once per press, and only after the pointer
        // actually travels: starting it on press lets the modal move loop
        // swallow the release, which breaks double-click. The loop swallows
        // the release after a real drag too, leaving `pressed` stale, so test
        // the button held in this event instead.
        onPressed: (mouse) => {
            pressPos = Qt.point(mouse.x, mouse.y)
            moveStarted = false
        }
        onPositionChanged: (mouse) => {
            if (moveStarted || fullScreen || !root.hostWindow
                    || !(mouse.buttons & Qt.LeftButton))
                return
            if (Math.abs(mouse.x - pressPos.x) + Math.abs(mouse.y - pressPos.y) >= 4) {
                moveStarted = true
                root.hostWindow.startSystemMove()
            }
        }
        onDoubleClicked: if (!fullScreen) root.toggleMaximize()
    }

    // Gradient scrim so white text/icons stay legible over bright video.
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.55) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.0) }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        spacing: 4

        IconButton {
            id: backButton
            iconSource: FluentIcons.ChromeBack
            tip: qsTr("返回")
            Layout.alignment: Qt.AlignVCenter
            onClicked: root.backRequested()
        }

        FluText {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            text: root.mediaTitle
            color: Qt.rgba(1, 1, 1, 0.95)
            font: tokens.bodyStrong
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }

        // Windows caption buttons. Height matches the bar; hover colors follow
        // the platform convention (red close).
        Row {
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignTop | Qt.AlignRight

            CaptionButton {
                id: pinButton
                iconSource: root.topmost ? FluentIcons.Pinned : FluentIcons.Pin
                active: root.topmost
                onClicked: root.topmostToggled()
            }
            CaptionButton {
                id: minButton
                iconSource: FluentIcons.ChromeMinimize
                onClicked: root.hostWindow.showMinimized()
            }
            CaptionButton {
                id: maxButton
                iconSource: root.hostWindow
                    && root.hostWindow.visibility === Window.Maximized
                    ? FluentIcons.ChromeRestore : FluentIcons.ChromeMaximize
                onClicked: root.toggleMaximize()
            }
            CaptionButton {
                id: closeButton
                iconSource: FluentIcons.ChromeClose
                hoverColor: Qt.rgba(0xe8 / 255, 0x11 / 255, 0x23 / 255, 1)
                pressColor: Qt.rgba(0xe8 / 255, 0x11 / 255, 0x23 / 255, 0.85)
                onClicked: root.backRequested()
            }
        }
    }

    // A flat 46x48 caption button sized like the native Windows chrome. Kept
    // inline so the title-bar file stays self-contained.
    component CaptionButton: Item {
        id: cap
        property int iconSource: 0
        property bool active: false
        property color hoverColor: Qt.rgba(1, 1, 1, 0.14)
        property color pressColor: Qt.rgba(1, 1, 1, 0.22)
        signal clicked()

        width: 46
        height: 48

        Rectangle {
            anchors.fill: parent
            color: mouse.pressed ? cap.pressColor
                 : (mouse.containsMouse ? cap.hoverColor : "transparent")
        }
        FluIcon {
            anchors.centerIn: parent
            iconSource: cap.iconSource
            iconSize: 12
            // Player is intentionally always dark; see docs/protocol.md.
            iconColor: cap.active ? FluTheme.primaryColor : Qt.rgba(1, 1, 1, 0.95)
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: cap.clicked()
        }
    }
}
