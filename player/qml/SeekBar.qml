import QtQuick
import QtQuick.Templates as T
import FluentUI

// Seek bar with buffered range, Emby chapter markers and a hover tooltip.
// Mirrors the reference player's SeekBar: markers are clickable and show the
// chapter name; hovering the track shows the time at the pointer.
//
// `player` is the MpvPlayer; chapters come from the session's current item.
T.Slider {
    id: control

    property var player
    // [{name, seconds}] from session.chapters.
    property var chapters: []

    // Seconds the demuxer has buffered ahead (absolute timestamp).
    property real bufferedTo: player ? player.bufferPos : 0

    from: 0
    to: player && player.duration > 0 ? player.duration : 1
    stepSize: 0
    padding: 6
    implicitHeight: 24

    // Track position while dragging; commit on release.
    property bool seeking: false
    value: seeking ? value : (player ? player.position : 0)
    onPressedChanged: {
        if (pressed) {
            seeking = true
        } else if (seeking) {
            if (player) player.seekAbsolute(value)
            seeking = false
        }
    }

    function fmt(t) {
        if (isNaN(t) || t < 0) t = 0
        var s = Math.floor(t % 60), m = Math.floor((t / 60) % 60), h = Math.floor(t / 3600)
        var ss = (s < 10 ? "0" : "") + s
        if (h > 0) return h + ":" + (m < 10 ? "0" : "") + m + ":" + ss
        return m + ":" + ss
    }

    // Pixel x of the handle centre for a given time.
    function xForTime(t) {
        var usable = control.availableWidth - handle.width
        return control.leftPadding + handle.width / 2
             + usable * Math.max(0, Math.min(1, t / control.to))
    }

    handle: Rectangle {
        x: control.leftPadding + control.visualPosition * (control.availableWidth - width)
        y: control.topPadding + (control.availableHeight - height) / 2
        implicitWidth: 14
        implicitHeight: 14
        radius: 7
        color: "white"
        scale: control.pressed ? 0.9 : (control.hovered || hover.hovered ? 1.15 : 1)
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    }

    background: Item {
        x: control.leftPadding
        y: control.topPadding + (control.availableHeight - height) / 2
        width: control.availableWidth
        implicitHeight: 4
        height: 4

        // Track.
        Rectangle {
            anchors.fill: parent
            radius: 2
            color: Qt.rgba(1, 1, 1, 0.25)
        }
        // Buffered range.
        Rectangle {
            height: parent.height
            radius: 2
            width: parent.width * Math.max(0, Math.min(1, control.bufferedTo / control.to))
            color: Qt.rgba(1, 1, 1, 0.35)
        }
        // Played range.
        Rectangle {
            height: parent.height
            radius: 2
            width: control.position * parent.width
            color: FluTheme.primaryColor
        }
    }

    // Chapter markers, laid out over the track in handle-centre coordinates.
    property var hoveredChapter: null
    Repeater {
        model: control.chapters
        delegate: Rectangle {
            required property var modelData
            property real ratio: modelData.seconds / control.to
            visible: ratio > 0 && ratio < 1
            x: control.xForTime(modelData.seconds) - width / 2
            y: control.topPadding + (control.availableHeight - height) / 2
            width: 7
            height: 7
            radius: 3.5
            z: 1
            color: (modelData.seconds <= control.value || markerMouse.containsMouse)
                   ? FluTheme.primaryColor : "white"
            opacity: modelData.seconds <= control.value ? 1 : 0.85
            MouseArea {
                id: markerMouse
                anchors.fill: parent
                anchors.margins: -3
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: control.hoveredChapter = modelData
                onExited: if (control.hoveredChapter === modelData) control.hoveredChapter = null
                onClicked: if (control.player) control.player.seekAbsolute(modelData.seconds)
            }
        }
    }

    HoverHandler { id: hover }

    // Time (or chapter) under the pointer.
    FluTooltip {
        parent: control
        visible: control.hoveredChapter !== null || hover.hovered || control.pressed
        property real hoverRatio: (hover.point.position.x - control.leftPadding - control.handle.width / 2)
                                  / Math.max(1, control.availableWidth - control.handle.width)
        property real hoverTime: Math.max(0, Math.min(control.to, hoverRatio * control.to))
        text: {
            if (control.hoveredChapter)
                return control.hoveredChapter.name + "\n" + control.fmt(control.hoveredChapter.seconds)
            return control.fmt(control.pressed ? control.value : hoverTime)
        }
        x: {
            if (control.hoveredChapter) return control.xForTime(control.hoveredChapter.seconds) - width / 2
            return (control.pressed ? control.handle.x + control.handle.width / 2
                                    : hover.point.position.x) - width / 2
        }
        y: -height - 4
    }
}
