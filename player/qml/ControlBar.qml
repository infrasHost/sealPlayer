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

    // Injected by Main.qml.
    property var player
    property var tracks
    property string playMethod: ""

    // Ask the shell to reveal the settings panel.
    signal settingsRequested()

    implicitHeight: 96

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

        // --- Seek row: current time, slider, duration ----------------------
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            FluText {
                text: root.player ? root.fmt(root.player.position) : "0:00"
                color: "white"
                font: FluTextStyle.Caption
                Layout.preferredWidth: 60
                horizontalAlignment: Text.AlignHCenter
            }

            FluSlider {
                id: seek
                Layout.fillWidth: true
                from: 0
                to: root.player && root.player.duration > 0 ? root.player.duration : 1
                tooltipEnabled: true
                text: root.fmt(seek.value)

                // Avoid feedback while the user is dragging.
                property bool seeking: false
                value: seeking ? value : (root.player ? root.player.position : 0)

                onPressedChanged: {
                    if (!pressed && seeking) {
                        root.player.seekAbsolute(value);
                        seeking = false;
                    } else if (pressed) {
                        seeking = true;
                    }
                }
            }

            FluText {
                text: root.player ? root.fmt(root.player.duration) : "0:00"
                color: "white"
                font: FluTextStyle.Caption
                Layout.preferredWidth: 60
                horizontalAlignment: Text.AlignHCenter
            }
        }

        // --- Button row ----------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 6

            // Configured skip back.
            IconButton {
                iconSource: FluentIcons.SkipBack10
                iconColor: "white"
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
                onClicked: if (root.player)
                    root.player.seekRelative(session.seekForwardSeconds)
            }

            // Mute toggle.
            IconButton {
                iconSource: root.player && root.player.muted
                    ? FluentIcons.Mute : FluentIcons.Volume
                iconColor: "white"
                onClicked: if (root.player) root.player.muted = !root.player.muted
            }

            // Volume.
            FluSlider {
                Layout.preferredWidth: 110
                from: 0
                to: 100
                value: root.player ? root.player.volume : 100
                tooltipEnabled: true
                text: Math.round(value)
                onValueChanged:
                    if (root.player && Math.abs(root.player.volume - value) >= 1)
                        root.player.volume = Math.round(value)
            }

            Item { Layout.fillWidth: true }

            // Speed indicator (opens settings for the full list).
            Rectangle {
                Layout.preferredHeight: 32
                Layout.preferredWidth: speedText.implicitWidth + 24
                radius: 6
                color: speedHover.containsMouse ? Qt.rgba(1, 1, 1, 0.18)
                                                : Qt.rgba(1, 1, 1, 0.08)
                FluText {
                    id: speedText
                    anchors.centerIn: parent
                    text: (root.player ? root.player.speed.toFixed(2) : "1.00") + "x"
                    color: "white"
                    font: FluTextStyle.Caption
                }
                MouseArea {
                    id: speedHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.settingsRequested()
                }
            }

            // Subtitle track quick entry.
            IconButton {
                iconSource: FluentIcons.CC
                iconColor: "white"
                onClicked: root.settingsRequested()
            }

            // Settings overlay.
            IconButton {
                iconSource: FluentIcons.Settings
                iconColor: "white"
                onClicked: root.settingsRequested()
            }
        }
    }
}
