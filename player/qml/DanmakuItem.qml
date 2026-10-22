import QtQuick
import FluentUI

// A single danmaku comment.
//
// The overlay owns the lifecycle: it fills in the properties, calls start()
// and receives finished() when the comment has left the screen (scrolling).
// Pinned comments (top / bottom) are additionally expired by the overlay,
// which knows the playback position; the animation only provides the fade.
Item {
    id: root

    // 1 = scrolling, 4 = pinned to the bottom, 5 = pinned to the top.
    property int mode: 1
    property int colorValue: 0xFFFFFF
    property int fontSize: 25
    property int repeatCount: 1
    property string commentText: ""
    property bool bold: false
    // Where the comment is placed (set by the overlay).
    property real trackY: 0
    // Viewport the comment travels in.
    property real viewportWidth: 0
    // Pixels per second for scrolling comments.
    property real speedPxPerSec: 120
    // How long a pinned comment stays on screen (seconds).
    property real displayDuration: 4.0

    signal finished()

    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight
    width: implicitWidth
    height: implicitHeight

    Text {
        id: label
        text: root.repeatCount > 1
              ? root.commentText + " ×" + root.repeatCount
              : root.commentText
        color: "#" + ("000000" + Number(root.colorValue).toString(16)).slice(-6)
        font.pixelSize: root.fontSize
        font.bold: root.bold
        // A dark outline keeps the comment readable over bright video.
        style: Text.Raised
        styleColor: "#000000"
    }

    // Scrolling comment: enters from the right and leaves on the left.
    NumberAnimation {
        id: scrollAnimation
        target: root
        property: "x"
        from: root.viewportWidth
        to: -root.width
        duration: Math.max(
            600, (root.viewportWidth + root.width) / Math.max(1, root.speedPxPerSec) * 1000)
        onFinished: root.finished()
    }

    // Pinned comment: fades in, waits, fades out. The whole sequence lasts
    // exactly displayDuration so the overlay can expire it on the same clock.
    SequentialAnimation {
        id: pinnedAnimation
        NumberAnimation {
            target: root
            property: "opacity"
            from: 0
            to: 1
            duration: 150
        }
        PauseAnimation {
            duration: Math.max(200, root.displayDuration * 1000 - 550)
        }
        NumberAnimation {
            target: root
            property: "opacity"
            from: 1
            to: 0
            duration: 400
        }
    }

    function start() {
        stop()
        x = 0
        y = root.trackY
        opacity = 1
        visible = true
        if (root.mode === 1)
            scrollAnimation.start()
        else
            pinnedAnimation.start()
    }

    function stop() {
        scrollAnimation.stop()
        pinnedAnimation.stop()
    }

    // Pause the animations without losing their position (the player was
    // paused). The reference player does the same via pauseItems() /
    // resumeItems() on its overlay.
    function pauseAnimation() {
        scrollAnimation.paused = true
        pinnedAnimation.paused = true
    }

    function resumeAnimation() {
        scrollAnimation.paused = false
        pinnedAnimation.paused = false
    }

    // Called by the overlay when the comment is recycled.
    function recycle() {
        stop()
        visible = false
        opacity = 0
    }
}
