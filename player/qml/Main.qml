import QtQuick
import QtQuick.Window
import QWindowKit
import FluentUI
import SealPlayer

// Frameless player window. QWindowKit removes the native title bar and lets us
// draw our own (TopBar) while keeping native snap / resize / caption buttons.
// The video surface (MpvPlayer) fills the window; the top bar and bottom
// control bar auto-hide, and a settings overlay slides in from the right.
Window {
    id: root
    width: 1280
    height: 720
    visible: true
    title: session.mediaTitle !== "" ? session.mediaTitle : qsTr("sealPlayer")
    color: "black"

    // Dark Fluent theme with an Emby-blue accent, set before the first frame.
    Component.onCompleted: {
        FluTheme.darkMode = FluThemeType.Dark
        FluTheme.accentColor = FluColors.Blue
        windowAgent.setup(root)
        windowAgent.setWindowAttribute("dark-mode", true)
        // Register the title bar only after setup() (QWindowKit requirement).
        topBar.registerWithAgent()
        if (session.startFullscreen)
            root.visibility = Window.FullScreen
    }

    WindowAgent {
        id: windowAgent
    }

    // The libmpv-backed video surface. Must be created here (in the scene
    // graph) so it can render; main.cpp cannot construct it. We hand it to the
    // C++ session, which applies options, injects the reporter, wires tracks,
    // and loads the file.
    MpvPlayer {
        id: player
        anchors.fill: parent
        Component.onCompleted: session.attachPlayer(player)
    }

    // Whether the transient chrome (top + bottom bars) is showing.
    property bool chromeVisible: true

    function revealChrome() {
        root.chromeVisible = true
        hideTimer.restart()
    }

    // Reveal chrome on mouse move, auto-hide after inactivity.
    MouseArea {
        id: videoMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPositionChanged: root.revealChrome()
        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton)
                player.togglePause()
        }
        onPressed: (mouse) => {
            if (mouse.button === Qt.RightButton)
                holdSpeedTimer.restart()
        }
        onReleased: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                holdSpeedTimer.stop()
                if (holdSpeedTimer.activeSpeed) {
                    player.setSpeed(1.0)
                    holdSpeedTimer.activeSpeed = false
                }
            }
        }
        onDoubleClicked: root.toggleFullScreen()
        // Don't eat clicks meant for the chrome; those items sit above this.
    }

    Timer {
        id: holdSpeedTimer
        interval: 350
        repeat: false
        property bool activeSpeed: false
        onTriggered: {
            activeSpeed = true
            player.setSpeed(session.holdSpeed)
            root.revealChrome()
        }
    }

    Timer {
        id: hideTimer
        interval: 3000
        onTriggered: {
            // Keep chrome up while paused, while buffering, or while settings
            // is open — hiding it then is disorienting.
            if (!player.paused && !player.buffering && !settings.open)
                root.chromeVisible = false
        }
    }

    function toggleFullScreen() {
        root.visibility = root.visibility === Window.FullScreen
            ? Window.Windowed : Window.FullScreen
    }

    // --- Top bar: back + title + window caption buttons --------------------
    TopBar {
        id: topBar
        windowAgent: windowAgent
        mediaTitle: root.title
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        opacity: root.chromeVisible ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 200 } }
        onBackRequested: root.close()
    }

    // --- Bottom control bar ------------------------------------------------
    ControlBar {
        id: controls
        player: player
        tracks: session.tracks
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        opacity: root.chromeVisible ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 200 } }
        onSettingsRequested: settings.open = true
    }

    // --- Loading / buffering overlay ---------------------------------------
    BusyOverlay {
        anchors.fill: parent
        active: player.loading || player.buffering
        label: player.loading ? qsTr("正在加载…") : qsTr("正在缓冲…")
    }

    // --- Settings overlay (slides in from the right) -----------------------
    SettingsPanel {
        id: settings
        player: player
        tracks: session.tracks
    }

    // Keep chrome visible whenever playback is paused or buffering.
    Connections {
        target: player
        function onPausedChanged() { if (player.paused) root.revealChrome() }
        function onBufferingChanged() { if (player.buffering) root.revealChrome() }
    }

    // Keyboard shortcuts.
    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: (event) => {
            switch (event.key) {
            case Qt.Key_Space:
                player.togglePause(); break
            case Qt.Key_Left:
                player.seekRelative(-session.seekBackwardSeconds)
                root.revealChrome(); break
            case Qt.Key_Right:
                player.seekRelative(session.seekForwardSeconds)
                root.revealChrome(); break
            case Qt.Key_Up:
                player.volume = Math.min(100, player.volume + 5)
                root.revealChrome(); break
            case Qt.Key_Down:
                player.volume = Math.max(0, player.volume - 5)
                root.revealChrome(); break
            case Qt.Key_F:
                root.toggleFullScreen(); break
            case Qt.Key_Escape:
                if (settings.open)
                    settings.open = false
                else if (root.visibility === Window.FullScreen)
                    root.visibility = Window.Windowed
                break
            }
        }
    }
}
