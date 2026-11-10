import QtQuick
import FluentUI

// A single danmaku comment. The overlay owns the lifecycle and drives every
// frame from the video position (seconds), so 2x playback fast-forwards the
// comment on the same clock as the picture instead of a wall-clock animation.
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
    property real viewportWidth: 0

    // Video-time lifecycle, all set by the overlay in video seconds.
    property real birthPos: 0
    property real lifeVideo: 4.0
    property real startX: 0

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
        textFormat: Text.PlainText
    }

    // Pure function of the video position. The overlay calls this on every
    // tick and is the sole authority for recycling (expiresAt), so nothing
    // here stops an animation or emits a finished() signal.
    function updateAt(pos) {
        var life = Math.max(0.001, root.lifeVideo)
        var p = (pos - root.birthPos) / life
        p = Math.max(0, Math.min(1, p))
        if (root.mode === 1) {
            root.x = root.startX - p * (root.viewportWidth + root.width)
            root.opacity = 1
        } else {
            // Pinned comments do not move (x stays at 0 from start()).
            // Fade in over the first 4% of the lifetime, hold, then fade out
            // over the last 10% - all in video-time ratios, never wall ms.
            if (p < 0.04)
                root.opacity = p / 0.04
            else if (p > 0.9)
                root.opacity = Math.max(0, (1 - p) / 0.1)
            else
                root.opacity = 1
        }
    }

    function start() {
        root.x = 0
        root.y = root.trackY
        root.visible = true
        root.updateAt(root.birthPos)
    }

    // Called by the overlay when the comment is recycled.
    function recycle() {
        root.visible = false
        root.opacity = 0
        // Clear the video-time state; spawn() re-fills it for the next use.
        root.birthPos = 0
        root.lifeVideo = 0
        root.startX = 0
    }
}
