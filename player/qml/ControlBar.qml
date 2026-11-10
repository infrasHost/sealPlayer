import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import FluentUI

// Fluent-styled bottom control bar: play/pause, seek, time, volume, speed,
// track + settings entry. Binds to the `player` (MpvPlayer) and `tracks`
// (TrackController) passed in from Main.qml, and asks Main.qml to open the
// settings overlay via the settingsRequested signal.
Item {
    id: root

    DesignTokens { id: tokens }

    // Injected by Main.qml.
    property var player
    property var tracks
    property string playMethod: ""

    // Ask the shell to reveal the settings panel.
    signal settingsRequested()
    // Ask the shell to reveal the episode list.
    signal playlistRequested()
    // Ask the shell to reveal the danmaku panel.
    signal danmakuRequested()

    // Playlist (PlaylistModel) — previous/next + list button appear when it
    // holds more than one item.
    readonly property bool hasPlaylist: session.playlist.count > 1
    // Below this width the secondary buttons collapse into a "more" menu.
    readonly property bool compact: width < 800

    implicitHeight: 96 + (titleBlock.visible ? titleBlock.height + 4 : 0)
    // Anchored left/right/bottom by Main.qml; a plain Item has no height of
    // its own, so bind it explicitly.
    height: implicitHeight

    // Format seconds as H:MM:SS or M:SS.
    function fmt(t) {
        if (isNaN(t) || t < 0)
            t = 0;
        var s = Math.floor(t % 60);
        var m = Math.floor((t / 60) % 60);
        var h = Math.floor(t / 3600);
        var ss = (s < 10 ? "0" : "") + s;
        if (h > 0) {
            var mm = (m < 10 ? "0" : "") + m;
            return h + ":" + mm + ":" + ss;
        }
        return m + ":" + ss;
    }

    // "1.2 MB/s" from bytes per second.
    // "1.0x" / "1.25x" like the reference speed button.
    function formatSpeed(v) {
        var str = v.toString()
        return (str.indexOf(".") === -1 ? str + ".0" : str) + "x"
    }

    function readableRate(bytesPerSecond) {
        if (bytesPerSecond <= 0) return ""
        var units = ["B", "KB", "MB", "GB"]
        var i = Math.min(units.length - 1,
                         Math.floor(Math.log(bytesPerSecond) / Math.log(1024)))
        var v = bytesPerSecond / Math.pow(1024, i)
        return v.toFixed(i >= 2 ? 1 : 0) + " " + units[i] + "/s"
    }

    // Gradient scrim so the controls stay legible over bright video.
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.85) }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        anchors.bottomMargin: 8
        spacing: 0

        // --- Now playing: series / episode title + network rate -------------
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.bottomMargin: 6
            spacing: 12
            ColumnLayout {
                id: titleBlock
                Layout.fillWidth: true
                spacing: 0
                visible: session.episodeTitle !== ""
                FluText {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    text: session.seriesName !== "" ? session.seriesName
                                                    : session.episodeTitle
                    color: "white"
                    font: tokens.bodyStrong
                    style: Text.Raised
                    styleColor: "#000000"
                    elide: Text.ElideRight
                }
                FluText {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    visible: session.seriesName !== ""
                    text: session.episodeTitle
                    color: Qt.rgba(1, 1, 1, 0.75)
                    font: tokens.caption
                    style: Text.Raised
                    styleColor: "#000000"
                    elide: Text.ElideRight
                }
            }
            Item { Layout.fillWidth: true; visible: !titleBlock.visible }
            // Buffering rate, only while data is actually flowing.
            FluText {
                textFormat: Text.PlainText
                visible: root.player && root.player.bufferSpeed > 0
                text: root.player ? root.readableRate(root.player.bufferSpeed) : ""
                color: Qt.rgba(1, 1, 1, 0.6)
                font: tokens.caption
                style: Text.Raised
                styleColor: "#000000"
                Layout.alignment: Qt.AlignBottom
            }
        }

        // --- Seek row: current time, slider, duration ----------------------
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            FluText {
                textFormat: Text.PlainText
                text: root.player ? root.fmt(root.player.position) : "0:00"
                color: "white"
                font: tokens.caption
                Layout.preferredWidth: 60
                horizontalAlignment: Text.AlignHCenter
            }

            SeekBar {
                id: seek
                Layout.fillWidth: true
                player: root.player
                chapters: session.chapters
            }

            FluText {
                textFormat: Text.PlainText
                text: root.player ? root.fmt(root.player.duration) : "0:00"
                color: "white"
                font: tokens.caption
                Layout.preferredWidth: 60
                horizontalAlignment: Text.AlignHCenter
            }
        }

        // --- Button row ----------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 6

            // Previous episode.
            IconButton {
                visible: root.hasPlaylist
                enabled: session.playlist.hasPrevious && !session.switching
                iconSource: FluentIcons.Previous
                tip: qsTr("上一集")
                onClicked: session.playPrevious()
            }

            // Configured skip back.
            IconButton {
                iconSource: FluentIcons.SkipBack10
                iconColor: "white"
                tip: qsTr("快退")
                onClicked: if (root.player)
                    root.player.seekRelative(-session.seekBackwardSeconds)
            }

            // Play / pause (accent-filled, larger).
            Rectangle {
                Layout.preferredWidth: 44
                Layout.preferredHeight: 44
                radius: 22
                color: playHover.containsMouse ? Qt.lighter(FluTheme.primaryColor, 1.15)
                                               : FluTheme.primaryColor
                FluIcon {
                    anchors.centerIn: parent
                    iconSource: root.player && root.player.paused
                        ? FluentIcons.Play : FluentIcons.Pause
                    iconSize: 18
                    iconColor: "white"
                }
                MouseArea {
                    id: playHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.player) root.player.togglePause()
                }
            }

            // Configured skip forward.
            IconButton {
                iconSource: FluentIcons.SkipForward30
                iconColor: "white"
                tip: qsTr("快进")
                onClicked: if (root.player)
                    root.player.seekRelative(session.seekForwardSeconds)
            }

            // Next episode.
            IconButton {
                visible: root.hasPlaylist
                enabled: session.playlist.hasNext && !session.switching
                iconSource: FluentIcons.Next
                tip: qsTr("下一集")
                onClicked: session.playNext()
            }

            // Mute toggle.
            IconButton {
                iconSource: root.player && root.player.muted
                    ? FluentIcons.Mute : FluentIcons.Volume
                iconColor: "white"
                tip: qsTr("静音")
                onClicked: if (root.player) root.player.muted = !root.player.muted
            }

            // Volume (up to the configured ceiling; 100 % is the natural level).
            FluSlider {
                Layout.preferredWidth: 110
                from: 0
                to: session.volumeMax
                value: root.player ? root.player.volume : 100
                tooltipEnabled: true
                text: Math.round(value)
                onValueChanged:
                    if (root.player && Math.abs(root.player.volume - value) >= 1)
                        root.player.volume = Math.round(value)
            }

            Item { Layout.fillWidth: true }

            // Speed button: pops the preset list (reference SpeedButton).
            Rectangle {
                id: speedButton
                Layout.preferredHeight: 32
                Layout.preferredWidth: speedText.implicitWidth + 24
                radius: 6
                color: speedHover.containsMouse ? Qt.rgba(1, 1, 1, 0.18)
                                                : Qt.rgba(1, 1, 1, 0.08)
                FluText {
                    textFormat: Text.PlainText
                    id: speedText
                    anchors.centerIn: parent
                    text: root.formatSpeed(root.player ? root.player.speed : 1.0)
                    color: "white"
                    font: tokens.caption
                }
                MouseArea {
                    id: speedHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: speedMenu.open()
                }
                FluMenu {
                    id: speedMenu
                    x: (speedButton.width - width) / 2
                    y: -implicitHeight - 8
                    width: 120
                    modal: true
                    dim: false
                    Repeater {
                        model: [8.0, 5.0, 3.0, 2.0, 1.5, 1.25, 1.0, 0.5]
                        FluMenuItem {
                            text: root.formatSpeed(modelData)
                            checkable: true
                            checked: root.player && root.player.speed === modelData
                            onTriggered: root.player.setSpeed(modelData)
                        }
                    }
                }
            }

            // Decoder mode: text (never colour alone) tells the user which
            // decoder is active, and a click flips HW/SW at runtime. Pure DV
            // sources start in software; everything else starts on hardware.
            Rectangle {
                id: decodeButton
                Layout.preferredHeight: 32
                Layout.preferredWidth: decodeText.implicitWidth + 24
                radius: tokens.radiusControl
                color: decodeHover.containsMouse ? Qt.rgba(1, 1, 1, 0.18)
                                                 : Qt.rgba(1, 1, 1, 0.08)
                border.width: activeFocus ? 2 : 0
                border.color: FluTheme.primaryColor
                activeFocusOnTab: true
                Keys.onReturnPressed: session.toggleDecodeMode()
                Keys.onSpacePressed: session.toggleDecodeMode()
                FluText {
                    textFormat: Text.PlainText
                    id: decodeText
                    anchors.centerIn: parent
                    text: session.decodeMode === "SW" ? qsTr("软解") : qsTr("硬解")
                    color: "white"
                    font: tokens.caption
                }
                MouseArea {
                    id: decodeHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        decodeButton.forceActiveFocus()
                        session.toggleDecodeMode()
                    }
                }
                Accessible.role: Accessible.Button
                Accessible.name: decodeText.text
                Accessible.description: "HW / SW"
                Accessible.onPressAction: session.toggleDecodeMode()
            }

            // Subtitle track quick entry.
            IconButton {
                visible: !root.compact
                iconSource: FluentIcons.CC
                iconColor: "white"
                tip: qsTr("字幕轨道")
                onClicked: root.settingsRequested()
            }

            // Episode list.
            IconButton {
                visible: root.hasPlaylist && !root.compact
                iconSource: FluentIcons.BulletedList
                iconColor: "white"
                tip: qsTr("剧集列表")
                onClicked: root.playlistRequested()
            }

            // Danmaku (bullet comments).
            IconButton {
                visible: !root.compact
                iconSource: FluentIcons.Comment
                iconColor: "white"
                tip: qsTr("弹幕")
                onClicked: root.danmakuRequested()
            }

            // Settings overlay.
            IconButton {
                visible: !root.compact
                iconSource: FluentIcons.Settings
                iconColor: "white"
                tip: qsTr("播放设置")
                onClicked: root.settingsRequested()
            }

            // Narrow windows: one "more" button with the folded entries.
            IconButton {
                id: moreButton
                visible: root.compact
                iconSource: FluentIcons.More
                iconColor: "white"
                tip: qsTr("更多")
                onClicked: moreMenu.open()
                FluMenu {
                    id: moreMenu
                    y: -implicitHeight - 8
                    FluMenuItem {
                        text: qsTr("剧集列表")
                        visible: root.hasPlaylist
                        height: visible ? implicitHeight : 0
                        onTriggered: root.playlistRequested()
                    }
                    FluMenuItem {
                        text: qsTr("弹幕")
                        onTriggered: root.danmakuRequested()
                    }
                    FluMenuItem {
                        text: qsTr("播放设置")
                        onTriggered: root.settingsRequested()
                    }
                }
            }
        }
    }
}
