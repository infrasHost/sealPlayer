import QtQuick
import QtQuick.Window
import QWindowKit
import FluentUI
import SealPlayer
// Not used directly: FluentUI's FluComboBox / FluClip depend on this module and
// windeployqt only scans our own imports, so name it here to get it staged.
import Qt5Compat.GraphicalEffects

// Frameless player window. QWindowKit removes the native title bar and lets us
// draw our own (TopBar) while keeping native snap / resize / caption buttons.
// The video surface (MpvPlayer) fills the window; the top bar and bottom
// control bar auto-hide, and a settings overlay slides in from the right.
Window {
    id: root
    width: 1280
    height: 720
    // Show the window only after QWindowKit has taken over the frame and the
    // scene graph is ready. With visible: true the QML root exposed the native
    // title bar and an unpainted white client area for one frame: setup() runs
    // in Component.onCompleted below and changes the window flags, which makes
    // Qt recreate the HWND (see QWindowKit's own tutorial / FramelessWindow.qml).
    visible: false
    title: session.mediaTitle !== "" ? session.mediaTitle : qsTr("sealPlayer")
    color: "black"

    property bool topmost: false
    flags: Qt.Window | (topmost ? Qt.WindowStaysOnTopHint : 0)

    // Dark Fluent theme with an Emby-blue accent, set before the first frame.
    Component.onCompleted: {
        // FluentUI's own controls read their QFonts from the FluTextStyle
        // singleton, which the plugin creates with "Microsoft YaHei". That
        // plugin is loaded dynamically (the exe cannot link it), so re-point
        // the four styles our QML consumes from here. Values come from
        // DesignTokens, so this changes only the family, not the sizes.
        FluTextStyle.Caption = tokens.caption
        FluTextStyle.Body = tokens.body
        FluTextStyle.BodyStrong = tokens.bodyStrong
        FluTextStyle.Title = tokens.title
        FluTheme.darkMode = FluThemeType.Dark
        // Follow the shell's accent colour when it sent one.
        var accent = session.accentColor
        FluTheme.accentColor = /^#[0-9A-Fa-f]{6,8}$/.test(accent)
            ? FluColors.createAccentColor(accent) : FluColors.Blue
        windowAgent.setup(root)
        windowAgent.setWindowAttribute("dark-mode", true)
        // Register the title bar only after setup() (QWindowKit requirement).
        topBar.registerWithAgent()
        // Restore the last window placement the shell remembered, when it is
        // still (mostly) on a screen.
        var g = session.windowGeometry
        if (g.width > 0 && g.height > 0) {
            var onScreen = false
            for (var i = 0; i < Qt.application.screens.length; ++i) {
                var s = Qt.application.screens[i]
                if (g.x + g.width - 100 > s.virtualX && g.x + 100 < s.virtualX + s.width
                        && g.y + 50 > s.virtualY && g.y + 50 < s.virtualY + s.height) {
                    onScreen = true
                    break
                }
            }
            if (onScreen) {
                root.x = g.x; root.y = g.y
                root.width = g.width; root.height = g.height
            }
            if (g.maximized) root.visibility = Window.Maximized
        }
        if (session.startFullscreen)
            root.visibility = Window.FullScreen
        windowReportTimer.armed = true
        // Expose the window on the next event-loop iteration: by then setup()
        // owns the frame, all child Component.onCompleted handlers (including
        // MpvPlayer's session.attachPlayer) have run, and the scene graph has
        // synced once, so the first painted frame is already opaque black with
        // our own title bar. Never show before the geometry/fullscreen restore
        // above, or the window would visibly jump from 1280x720.
        Qt.callLater(function() {
            root.visible = true
            // FluComboBox text fields grab active focus as they are created
            // (even inside hidden panels); take it back once everything exists.
            Qt.callLater(root.restoreShortcutFocus)
        })
    }

    // Keyboard shortcuts live on `shortcuts`; panels hand focus back on close.
    readonly property bool anyPanelOpen: settings.open || subtitleStyle.open
        || skipSettings.open || playlist.open || shortcutGuide.open
        || onlineSubtitles.open || danmakuPanel.open || danmakuSearch.open
    function restoreShortcutFocus() {
        if (root.anyPanelOpen) return
        // Native mode: key events go to the overlay window, not this one.
        if (root.overlayWindow) root.overlayWindow.requestActivate()
        shortcuts.forceActiveFocus()
    }
    onAnyPanelOpenChanged: if (!anyPanelOpen) restoreShortcutFocus()
    // Native mode: Alt+Tab / taskbar / restore-from-minimized give keyboard
    // focus to this top-level window, which holds no focusable item. Hand it
    // back to the overlay window; the overlay's own focus item (shortcuts, or
    // an open panel's field) comes back with it. `active` cannot tell the two
    // windows apart (QWindow::isActive() is true along the parent/child
    // chain), so re-activate unconditionally: when the overlay already has
    // focus this changes nothing and emits nothing.
    function activateOverlay() {
        if (root.overlayWindow) root.overlayWindow.requestActivate()
    }

    // Escape strings shown by the vendor FluInfoBar, whose two FluText labels
    // are Text.AutoText: unescaped external data (an error string containing
    // <img>, a filename, ...) would be interpreted as rich text and could
    // trigger a remote image request. First-party Text/FluText are already
    // Text.PlainText, so never pass their output through here (double escape).
    function plainText(s) {
        return String(s === undefined || s === null ? "" : s)
            .replace(/&/g, "&amp;").replace(/</g, "&lt;")
            .replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;")
    }

    // Hand keyboard focus to a panel's result list when it opens. The
    // shortcuts Item holds focus:true and would otherwise swallow the arrow
    // keys the list needs. activateOverlay() first because in native video
    // mode key events go to the overlay window, not this one.
    function focusPanelResults(panel) {
        root.activateOverlay()
        Qt.callLater(function() { panel.focusResults() })
    }

    onActiveChanged: {
        if (active && root.overlayWindow) Qt.callLater(root.activateOverlay)
        // Losing window activation is one of the unified restore paths for a
        // hold-to-speed-up gesture (see holdSpeedTimer.forceRestore).
        if (!active) holdSpeedTimer.forceRestore()
    }

    // Report placement changes (debounced) so the shell can remember them.
    Timer {
        id: windowReportTimer
        property bool armed: false
        interval: 600
        onTriggered: {
            if (root.visibility === Window.FullScreen
                    || root.visibility === Window.Minimized
                    || root.visibility === Window.Hidden)
                return
            var maximized = root.visibility === Window.Maximized
            session.reportWindow(root.x, root.y, root.width, root.height, maximized)
        }
    }
    onXChanged: if (windowReportTimer.armed) windowReportTimer.restart()
    onYChanged: if (windowReportTimer.armed) windowReportTimer.restart()
    onWidthChanged: if (windowReportTimer.armed) windowReportTimer.restart()
    onHeightChanged: if (windowReportTimer.armed) windowReportTimer.restart()
    onVisibilityChanged: if (windowReportTimer.armed) windowReportTimer.restart()

    WindowAgent {
        id: windowAgent
    }

    // Native video mode: mpv must let go of the video window before Qt
    // destroys it, or closing deadlocks (see MpvPlayer::releaseVideoOutput).
    onClosing: { player.releaseVideoOutput(); holdSpeedTimer.forceRestore() }
    Connections {
        target: Qt.application
        function onAboutToQuit() { player.releaseVideoOutput() }
    }

    // The libmpv player. Compatibility mode: it is also the video surface
    // (OpenGL render API inside this scene graph). Native mode: it renders
    // nothing and mpv draws (vo=gpu-next) into nativeLayers' video window.
    // We hand it to the C++ session, which applies options, injects the
    // reporter, wires tracks, and loads the file.
    MpvPlayer {
        id: player
        anchors.fill: parent
        visible: !nativeVideo
        Component.onCompleted: if (!nativeVideo) session.attachPlayer(player)
    }

    // Native video mode (sample-player layout): window -> WindowContainer
    // (video window, mpv `wid`) -> WindowContainer (transparent overlay
    // window holding the chrome layer). Native child windows always cover
    // Qt Quick content of their parent, so the chrome has to live in a window
    // stacked above the video one.
    readonly property var overlayWindow: nativeLayers.item ? nativeLayers.item.overlay : null
    Loader {
        id: nativeLayers
        anchors.fill: parent
        active: player.nativeVideo
        sourceComponent: WindowContainer {
            property alias overlay: overlayWin
            window: Window {
                id: videoWin
                color: "black"
                flags: Qt.FramelessWindowHint
                WindowContainer {
                    anchors.fill: parent
                    window: Window {
                        id: overlayWin
                        color: "transparent"
                        flags: Qt.FramelessWindowHint | Qt.Tool
                    }
                }
            }
            Component.onCompleted: {
                player.setVideoWindow(videoWin)
                // Otherwise QWindowKit shifts both by the player window's
                // Windows 11 frame border (MpvPlayer::guardChildWindow).
                player.guardChildWindow(videoWin)
                player.guardChildWindow(overlayWin)
                session.attachPlayer(player)
            }
            // mpv creates its own child of videoWin when the video output
            // starts (and again if it is re-created); keep the chrome above it.
            Connections {
                target: player
                function onFileLoaded() { Qt.callLater(function() { overlayWin.raise() }) }
            }
        }
    }

    // Whether the transient chrome (top + bottom bars) is showing.
    property bool chromeVisible: true

    // Transient "volume 80%" pill shown while adjusting by wheel / keys.
    property bool volumeHintVisible: false
    function setVolume(v) {
        player.volume = Math.max(0, Math.min(session.volumeMax, Math.round(v)))
        root.volumeHintVisible = true
        volumeHintTimer.restart()
        root.revealChrome()
    }
    Timer {
        id: volumeHintTimer
        interval: 1200
        onTriggered: root.volumeHintVisible = false
    }

    function revealChrome() {
        root.chromeVisible = true
        hideTimer.restart()
    }

    function toggleFullScreen() {
        root.visibility = root.visibility === Window.FullScreen
            ? Window.Windowed : Window.FullScreen
    }

    // Everything drawn over the video. In native video mode (vo=gpu-next)
    // the video is a native child window that would cover Qt Quick items
    // of this window, so this whole layer moves into the transparent
    // overlay window stacked above it (see overlayWindow below).
    Item {
        id: chrome
        parent: root.overlayWindow ? root.overlayWindow.contentItem : root.contentItem
        anchors.fill: parent

        // Danmaku (bullet comments) drawn over the video. The comment list comes
        // from the C++ manager; the overlay schedules and lays it out.
        DanmakuOverlay {
            id: danmakuOverlay
            player: player
            anchors.fill: parent
        }

        DesignTokens { id: tokens }

        // Reveal chrome on mouse move, auto-hide after inactivity.
        // Right button: a short click opens the context menu; holding it past
        // holdSpeedTimer engages the hold-to-speed-up gesture instead.
        MouseArea {
            id: videoMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            // Hide the pointer together with the chrome while it rests over video.
            cursorShape: root.chromeVisible ? Qt.ArrowCursor : Qt.BlankCursor
            onPositionChanged: root.revealChrome()
            onClicked: (mouse) => {
                if (mouse.button === Qt.LeftButton)
                    player.togglePause()
            }
            onPressed: (mouse) => {
                if (mouse.button === Qt.RightButton)
                    holdSpeedTimer.begin(holdSpeedTimer.sourceMouse)
            }
            onReleased: (mouse) => {
                if (mouse.button === Qt.RightButton
                        && holdSpeedTimer.release(holdSpeedTimer.sourceMouse)
                           !== holdSpeedTimer.holdRestored) {
                    root.revealChrome()
                    contextMenu.showAt(mouse.x, mouse.y)
                }
            }
            // Mouse grab cancelled (system stole the pointer / another item
            // took over): restore unconditionally, never as a short tap.
            onCanceled: holdSpeedTimer.forceRestore()
            onDoubleClicked: (mouse) => {
                if (mouse.button === Qt.LeftButton) root.toggleFullScreen()
            }
            // Wheel: volume (reference behaviour, ±4 per notch).
            onWheel: (wheel) => {
                var step = wheel.angleDelta.y > 0 ? 4 : (wheel.angleDelta.y < 0 ? -4 : 0)
                if (step !== 0) root.setVolume(player.volume + step)
            }
            // Don't eat clicks meant for the chrome; those items sit above this.
        }

        // Hold-to-speed-up gesture, shared by the right mouse button and the
        // Right arrow key. Exactly one input owns the gesture at a time
        // (last press wins); a release from any other input is ignored so the
        // two cannot interleave into a stray seek or a stuck speed.
        Timer {
            id: holdSpeedTimer
            interval: 350
            repeat: false

            // Which input currently owns the gesture.
            property int gestureSource: 0
            readonly property int sourceNone: 0
            readonly property int sourceMouse: 1
            readonly property int sourceKey: 2

            // release() result codes (readable names for the three outcomes).
            readonly property int ignored: 0       // not the owner
            readonly property int shortTap: 1      // owner, hold never fired
            readonly property int holdRestored: 2   // owner, speed restored

            // The speed to put back (reference `originalSpeedUp`, -1 idle).
            property bool activeSpeed: false
            property double originalSpeed: -1

            function begin(source) {
                if (activeSpeed) {
                    // Already holding: just hand ownership to the latest
                    // press; never re-sample the original speed or restart.
                    gestureSource = source
                    return
                }
                gestureSource = source
                restart()
            }

            onTriggered: {
                // A stray trigger with no owner (e.g. after forceRestore)
                // must not change the speed.
                if (gestureSource === sourceNone)
                    return
                activeSpeed = true
                originalSpeed = player.speed
                player.setSpeed(session.holdSpeed)
                root.revealChrome()
            }

            function release(source) {
                if (gestureSource !== source)
                    return ignored
                var wasHold = activeSpeed
                stop()
                if (wasHold)
                    player.setSpeed(originalSpeed > 0 ? originalSpeed : 1.0)
                activeSpeed = false
                originalSpeed = -1
                gestureSource = sourceNone
                return wasHold ? holdRestored : shortTap
            }

            // Single restore path for focus loss, mouse cancellation and
            // window close: unconditional, never reports a short tap.
            function forceRestore() {
                stop()
                if (activeSpeed)
                    player.setSpeed(originalSpeed > 0 ? originalSpeed : 1.0)
                activeSpeed = false
                originalSpeed = -1
                gestureSource = sourceNone
            }
        }

        // Losing application activation (Alt+Tab, minimise, another window
        // taking focus) must restore the speed. Qt.application.state is the
        // primary hook: it also covers the native-video layout where the
        // overlay window, not this one, really holds keyboard focus.
        Connections {
            target: Qt.application
            function onStateChanged() {
                if (Qt.application.state !== Qt.ApplicationActive)
                    holdSpeedTimer.forceRestore()
            }
        }

        // Speed-up pill (top centre) while a hold gesture is active.
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 64
            width: speedHint.implicitWidth + 28
            height: 34
            radius: 8
            color: Qt.rgba(0, 0, 0, 0.7)
            visible: holdSpeedTimer.activeSpeed
            z: 35
            Row {
                id: speedHint
                anchors.centerIn: parent
                spacing: 6
                FluIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconSource: FluentIcons.FastForward
                    iconSize: 16
                    iconColor: "white"
                }
                FluText {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: player.speed.toFixed(1) + "x"
                    color: "white"
                    font: tokens.body
                }
            }
        }

        Timer {
            id: hideTimer
            interval: 3000
            onTriggered: {
                // Keep chrome up while paused, while buffering, or while settings
                // is open — hiding it then is disorienting.
                if (!player.paused && !player.buffering && !settings.open
                        && !playlist.open && !contextMenu.opened && !shortcutGuide.open
                        && !subtitleStyle.open && !skipSettings.open
                        && !onlineSubtitles.open && !danmakuPanel.open
                        && !danmakuSearch.open)
                    root.chromeVisible = false
            }
        }

        // --- Top bar: back + title + window caption buttons --------------------
        TopBar {
            id: topBar
            windowAgent: windowAgent
            hostWindow: root
            manualDrag: player.nativeVideo
            mediaTitle: root.title
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
            }
            opacity: root.chromeVisible ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: tokens.chromeDuration; easing.type: Easing.OutCubic } }
            onBackRequested: root.close()
            topmost: root.topmost
            onTopmostToggled: root.topmost = !root.topmost
        }

        // Volume pill (top centre), mirrors the reference volume tooltip.
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 64
            width: volumeHint.implicitWidth + 28
            height: 34
            radius: 8
            color: Qt.rgba(0, 0, 0, 0.7)
            visible: root.volumeHintVisible
            z: 35
            Row {
                id: volumeHint
                anchors.centerIn: parent
                spacing: 6
                FluIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconSource: player.muted || player.volume === 0 ? FluentIcons.Mute : FluentIcons.Volume
                    iconSize: 16
                    iconColor: "white"
                }
                FluText {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: player.volume + "%"
                    color: "white"
                    font: tokens.body
                }
            }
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
            Behavior on opacity { NumberAnimation { duration: tokens.chromeDuration; easing.type: Easing.OutCubic } }
            onSettingsRequested: settings.open = true
            onPlaylistRequested: { playlist.open = true; root.focusPanelResults(playlist) }
            onDanmakuRequested: danmakuPanel.open = true
        }

        // --- Loading / buffering overlay ---------------------------------------
        BusyOverlay {
            anchors.fill: parent
            active: player.loading || player.buffering
            label: player.loading ? qsTr("正在加载…") : qsTr("正在缓冲…")
            // While the loading state is still up, replace the spinner with the
            // structured failure reason. Once loading clears (END_FILE now resets
            // it), FluInfoBar carries the same message over the video.
            errorText: (player.loading || player.buffering) ? session.lastError : ""
        }

        // --- Settings overlay (slides in from the right) -----------------------
        SettingsPanel {
            id: settings
            player: player
            tracks: session.tracks
            onSubtitleStyleRequested: subtitleStyle.open = true
            onOnlineSubtitleRequested: (primary) => {
                onlineSubtitles.primarySub = primary
                onlineSubtitles.open = true
                root.focusPanelResults(onlineSubtitles)
            }
        }
        SubtitleStylePanel {
            id: subtitleStyle
        }
        OnlineSubtitlePanel {
            id: onlineSubtitles
        }
        SkipSettingsPanel {
            id: skipSettings
            player: player
        }
        DanmakuPanel {
            id: danmakuPanel
            onSearchRequested: danmakuSearch.showSearch()
            onMatchRequested: {
                if (session.danmaku)
                    session.danmaku.matchFile(session.danmakuFileName, player.duration)
                danmakuSearch.showMatches()
            }
        }
        DanmakuSearchPanel {
            id: danmakuSearch
        }

        // "Skip intro / outro" button above the control bar, bottom-right.
        SkipButton {
            anchors.right: parent.right
            anchors.bottom: controls.top
            anchors.rightMargin: 24
            anchors.bottomMargin: 16
            z: 30
        }

        // --- Episode list overlay ----------------------------------------------
        PlaylistPanel {
            id: playlist
        }

        // --- Right-click menu + shortcut reference ------------------------------
        ContextMenu {
            id: contextMenu
            player: player
            onShortcutGuideRequested: shortcutGuide.open = true
            onSettingsRequested: settings.open = true
            onPlaylistRequested: { playlist.open = true; root.focusPanelResults(playlist) }
            onSubtitleStyleRequested: subtitleStyle.open = true
            onSkipSettingsRequested: skipSettings.open = true
        }
        ShortcutGuide {
            id: shortcutGuide
        }

        // Surface switch failures (PlaybackInfo errors) without leaving the player.
        // FluInfoBar hides its close button whenever duration > 0, so every message
        // uses duration 0 and is dismissed explicitly. Errors carry an actionable
        // retry hint in the third `moremsg` argument because FluInfoBar offers no
        // action button of its own.
        FluInfoBar {
            id: infoBar
            root: root.overlayWindow ? root.overlayWindow : root
        }
        Connections {
            target: session
            function onLastErrorChanged() {
                if (session.lastError !== "")
                    infoBar.showError(root.plainText(session.lastError), 0,
                                      qsTr("请重试，或返回主程序重新打开本片。"))
            }
        }
        Connections {
            target: session.onlineSubtitles
            function onDownloadFailed(message) {
                infoBar.showError(
                    root.plainText(qsTr("字幕下载失败: %1").arg(message)), 0,
                    qsTr("请在「在线搜索字幕」中重试，或检查网络与 API 配置。"))
            }
            function onSubtitleDownloadCompleted(count) {
                infoBar.showSuccess(
                    root.plainText(qsTr("已添加 %1 个字幕").arg(count)), 0)
            }
        }
        Connections {
            target: session.danmaku
            function onErrorOccurred(message) {
                infoBar.showError(
                    root.plainText(qsTr("弹幕: %1").arg(message)), 0,
                    qsTr("请在「弹幕」面板中重试，或检查接口凭据。"))
            }
            function onInfoMessage(message) {
                infoBar.showSuccess(root.plainText(message), 0)
            }
        }
        Connections {
            target: player
            function onScreenshotSaved(path) {
                infoBar.showSuccess(
                    root.plainText(qsTr("截图已保存: %1").arg(path)), 0)
            }
            function onScreenshotFailed() {
                infoBar.showError(root.plainText(qsTr("截图保存失败")), 0,
                                  qsTr("请重试截图，或检查保存目录权限。"))
            }
        }

        // Keep chrome visible whenever playback is paused or buffering.
        Connections {
            target: player
            function onPausedChanged() { if (player.paused) root.revealChrome() }
            function onBufferingChanged() { if (player.buffering) root.revealChrome() }
        }

        // Keyboard shortcuts.
        Item {
            id: shortcuts
            anchors.fill: parent
            focus: true
            // A panel taking focus (or the window losing it) must never leave
            // a hold gesture running with the speed cranked up.
            onActiveFocusChanged: if (!activeFocus) holdSpeedTimer.forceRestore()
            Keys.onPressed: (event) => {
                switch (event.key) {
                case Qt.Key_Space:
                    player.togglePause(); break
                case Qt.Key_Left:
                    player.seekRelative(-session.seekBackwardSeconds)
                    root.revealChrome(); break
                // Right arrow: tap seeks forward, holding it speeds playback up
                // until release (reference shortPress / longPressStarted).
                case Qt.Key_Right:
                    if (!event.isAutoRepeat)
                        holdSpeedTimer.begin(holdSpeedTimer.sourceKey)
                    break
                case Qt.Key_Up:
                    root.setVolume(player.volume + 5); break
                case Qt.Key_Down:
                    root.setVolume(player.volume - 5); break
                case Qt.Key_F:
                    root.toggleFullScreen(); break
                case Qt.Key_PageUp:
                    session.seekPreviousChapter(); root.revealChrome(); break
                case Qt.Key_PageDown:
                    session.seekNextChapter(); root.revealChrome(); break
                case Qt.Key_M:
                    player.muted = !player.muted; root.revealChrome(); break
                case Qt.Key_I:
                    player.toggleStats(); break
                // D: show / hide the danmaku (reference binding).
                case Qt.Key_D:
                    if (session.danmaku) session.danmaku.toggleVisible()
                    root.revealChrome(); break
                case Qt.Key_S:
                    if (event.modifiers & Qt.ControlModifier)
                        player.takeScreenshot(session.mediaTitle)
                    break
                case Qt.Key_Escape:
                    if (shortcutGuide.open)
                        shortcutGuide.open = false
                    else if (danmakuSearch.open)
                        danmakuSearch.open = false
                    else if (danmakuPanel.open)
                        danmakuPanel.open = false
                    else if (onlineSubtitles.open)
                        onlineSubtitles.open = false
                    else if (subtitleStyle.open)
                        subtitleStyle.open = false
                    else if (skipSettings.open)
                        skipSettings.open = false
                    else if (settings.open)
                        settings.open = false
                    else if (playlist.open)
                        playlist.open = false
                    else if (root.visibility === Window.FullScreen)
                        root.visibility = Window.Windowed
                    break
                // Shift+, / Shift+. — previous / next episode (reference bindings).
                case Qt.Key_Less:
                case Qt.Key_Comma:
                    if (event.modifiers & Qt.ShiftModifier) session.playPrevious()
                    break
                case Qt.Key_Greater:
                case Qt.Key_Period:
                    if (event.modifiers & Qt.ShiftModifier) session.playNext()
                    break
                }
            }
            Keys.onReleased: (event) => {
                if (event.key !== Qt.Key_Right || event.isAutoRepeat) return
                // Only an owner short tap seeks forward. A completed hold
                // already restored the speed; a non-owner release is ignored,
                // so interleaving the two inputs never causes a stray seek.
                if (holdSpeedTimer.release(holdSpeedTimer.sourceKey)
                        === holdSpeedTimer.shortTap) {
                    player.seekRelative(session.seekForwardSeconds)
                    root.revealChrome()
                }
            }
        }
    }

}
