import QtQuick
import FluentUI

// Danmaku overlay: draws the comments over the video.
//
// The C++ DanmakuManager owns the comment list (fetched from dandanplay or
// loaded from a local XML file); this overlay schedules them against the
// playback position and lays them out on tracks, the way the reference
// player's DanmakuOverlay does:
//
//   * mode 1  scrolling comments travel from the right edge to the left. A
//     track becomes free again once the previous comment on it has fully
//     entered the screen.
//   * mode 4  comments pinned to the bottom of the screen.
//   * mode 5  comments pinned to the top of the screen.
//
// A comment that has no free track is dropped.
Item {
    id: root

    // Injected by Main.qml.
    property var player: null
    readonly property var manager: session ? session.danmaku : null

    // The comment list (from the manager) and the scheduler state.
    property var comments: []
    property var cfg: ({
        opacity: 1.0, scale: 1.0, scrollSpeed: 1.0, bold: false,
        syncOffsetMs: 0, maxScrollLines: 10, maxTopLines: 5,
        maxBottomLines: 5, maxOnScreen: 100
    })
    property int cursor: 0
    property double lastPosition: -1

    // Track bookkeeping: [{freeAt: seconds}]
    property var scrollTracks: []
    property var topTracks: []
    property var bottomTracks: []

    // Item pool.
    property var pool: []
    property var idle: []
    // Comments currently on screen: [{item, mode, expiresAt}].
    property var activeItems: []
    property int activeCount: 0

    // How long a pinned comment stays on screen (seconds).
    readonly property real pinnedDuration: 4.0
    // Extra gap between two scrolling comments on the same track (pixels).
    readonly property int scrollGap: 48

    visible: manager !== null && manager.visible && manager.commentCount > 0
    // The whole overlay is dimmed with the danmaku opacity setting, the way
    // the reference player applies `setDanmakuOpacity`.
    opacity: visible ? (root.cfg.opacity !== undefined ? root.cfg.opacity : 1) : 0
    clip: true

    onVisibleChanged: if (!visible) root.recycleAll()

    // The manager only exists once the session has attached the player, which
    // happens after this overlay was created — pick up the comments and the
    // settings as soon as it shows up.
    onManagerChanged: {
        root.reset()
        root.syncSettings()
    }

    Component.onCompleted: root.syncSettings()

    Connections {
        target: root.manager
        function onCommentsChanged() { root.reset() }
        function onSettingsChanged() { root.syncSettings() }
    }

    // Pick up the settings the overlay needs. The manager exposes them as a
    // plain map so the panel can edit the same values.
    function syncSettings() {
        if (!root.manager) return
        var s = root.manager.settings
        if (!s) return
        root.cfg = {
            opacity: s.opacity !== undefined ? s.opacity : 1.0,
            scale: s.scale !== undefined ? s.scale : 1.0,
            scrollSpeed: s.scrollSpeed !== undefined ? s.scrollSpeed : 1.0,
            bold: s.bold !== undefined ? s.bold : false,
            syncOffsetMs: s.syncOffsetMs !== undefined ? s.syncOffsetMs : 0,
            maxScrollLines: s.maxScrollLines !== undefined ? s.maxScrollLines : 10,
            maxTopLines: s.maxTopLines !== undefined ? s.maxTopLines : 5,
            maxBottomLines: s.maxBottomLines !== undefined ? s.maxBottomLines : 5,
            maxOnScreen: s.maxOnScreen !== undefined ? s.maxOnScreen : 100
        }
    }

    // Forget the schedule and hide everything that is on screen.
    function reset() {
        root.comments = root.manager ? root.manager.comments : []
        root.cursor = 0
        root.lastPosition = -1
        root.scrollTracks = []
        root.topTracks = []
        root.bottomTracks = []
        root.recycleAll()
    }

    function recycleAll() {
        for (var i = 0; i < root.pool.length; ++i)
            root.pool[i].recycle()
        root.idle = root.pool.slice()
        root.activeItems = []
        root.activeCount = 0
    }

    // Rough text width: CJK glyphs are about one font size wide, latin
    // letters about half. Used for the track spacing; the real width is
    // measured by the item itself.
    function estimateWidth(text, fontSize) {
        var total = 0
        for (var i = 0; i < text.length; ++i) {
            var code = text.charCodeAt(i)
            total += (code > 0x2E80) ? fontSize : fontSize * 0.55
        }
        return total
    }

    function acquireItem() {
        while (root.idle.length > 0) {
            var candidate = root.idle.pop()
            if (candidate) return candidate
        }
        var item = danmakuItemComponent.createObject(root)
        if (!item) return null
        root.pool.push(item)
        return item
    }

    // Take a comment off the screen. Safe to call twice for the same item:
    // the second call does nothing.
    function releaseItem(item) {
        if (!item) return
        var index = -1
        for (var i = 0; i < root.activeItems.length; ++i) {
            if (root.activeItems[i].item === item) { index = i; break }
        }
        if (index < 0) return
        root.activeItems.splice(index, 1)
        item.recycle()
        if (root.activeCount > 0) root.activeCount -= 1
        root.idle.push(item)
    }

    // Index of the first track that is free at [now]; -1 when all are busy.
    function findScrollTrack(now) {
        var limit = Math.max(0, Math.round(root.cfg.maxScrollLines))
        while (root.scrollTracks.length < limit)
            root.scrollTracks.push({ freeAt: 0 })
        for (var i = 0; i < limit; ++i) {
            if (root.scrollTracks[i].freeAt <= now) return i
        }
        return -1
    }

    function findFixedTrack(tracks, limit, now) {
        while (tracks.length < limit)
            tracks.push({ freeAt: 0 })
        for (var i = 0; i < limit; ++i) {
            if (tracks[i].freeAt <= now) return i
        }
        return -1
    }

    // Spawn one comment.
    function spawn(comment, lineHeight, baseSpeed) {
        var mode = comment.mode === 4 ? 4 : (comment.mode === 5 ? 5 : 1)
        var fontSize = Math.max(10,
                                Math.round((comment.size || 25) * root.cfg.scale))
        var text = comment.text || ""
        var now = root.lastPosition
        var width = root.estimateWidth(text, fontSize)
        // The whole lifetime is expressed in VIDEO seconds, so a mid-gesture
        // speed change needs no re-timing: `pos` simply advances faster or
        // slower. Scrolling travels viewport + text width at baseSpeed px per
        // video second (same run as the old wall-clock animation); pinned
        // comments last pinnedDuration. Pause needs no handling either: pos
        // stops, so the output freezes on its own.
        var lifeVideo = (mode === 1)
            ? (root.width + width) / Math.max(1, baseSpeed)
            : root.pinnedDuration
        var track = -1
        var y = 0

        if (mode === 1) {
            track = root.findScrollTrack(now)
            if (track < 0) return
            // The track frees up once the previous comment has fully entered
            // the screen (its own width plus the gap has been travelled).
            root.scrollTracks[track] = {
                freeAt: now + (width + root.scrollGap) / Math.max(1, baseSpeed)
            }
            y = track * lineHeight
        } else {
            var tracks = (mode === 5) ? root.topTracks : root.bottomTracks
            var limit = (mode === 5)
                ? Math.max(0, Math.round(root.cfg.maxTopLines))
                : Math.max(0, Math.round(root.cfg.maxBottomLines))
            track = root.findFixedTrack(tracks, limit, now)
            if (track < 0) return
            tracks[track] = { freeAt: now + root.pinnedDuration }
            y = (mode === 5)
                ? track * lineHeight
                : root.height - (track + 1) * lineHeight
        }

        var item = root.acquireItem()
        if (!item) return
        item.mode = mode
        item.commentText = text
        item.colorValue = comment.color !== undefined ? comment.color : 0xFFFFFF
        item.fontSize = fontSize
        item.bold = root.cfg.bold
        item.repeatCount = comment.count !== undefined ? comment.count : 1
        item.viewportWidth = root.width
        item.trackY = y
        item.birthPos = now
        item.lifeVideo = lifeVideo
        item.startX = root.width
        root.activeItems.push({
            item: item,
            mode: mode,
            // One clock for every mode: a video-second deadline. The overlay
            // is the sole recycling authority; no wall-clock animation can be
            // cut short or let a track be reused early.
            expiresAt: now + lifeVideo
        })
        root.activeCount += 1
        item.start()
    }

    // Advance the schedule: show every comment that is due.
    function advance() {
        if (!root.player || !root.manager) return
        var pos = root.player.position
        if (pos === undefined || pos < 0) pos = 0
        if (root.lastPosition < 0) {
            root.lastPosition = pos
            return
        }
        if (pos + 0.5 < root.lastPosition) {
            // The user seeked backwards: start over at the new position.
            root.reset()
            root.lastPosition = pos
            return
        }

        var offset = (root.cfg.syncOffsetMs || 0) / 1000
        var scale = root.cfg.scale || 1
        var lineHeight = Math.max(12, Math.round(25 * scale * 1.3))
        var baseSpeed = Math.max(40, root.width / 8) * (root.cfg.scrollSpeed || 1)

        // Drive every on-screen item from the video position first. Pinned
        // fades and scrolling travel are pure functions of `pos`, so a pause
        // (pos stops) freezes output and a speed change needs no re-timing.
        for (var i = 0; i < root.activeItems.length; ++i)
            root.activeItems[i].item.updateAt(pos)

        // Recycle on the same video clock for every mode. expiresAt and the
        // track freeAt values are both in video seconds, so 2x playback keeps
        // the fade, the recycling and the next track in agreement.
        for (var j = root.activeItems.length - 1; j >= 0; --j) {
            if (pos >= root.activeItems[j].expiresAt)
                root.releaseItem(root.activeItems[j].item)
        }

        while (root.cursor < root.comments.length) {
            var comment = root.comments[root.cursor]
            var due = comment.time + offset
            if (due > pos) break
            root.cursor += 1
            // Skip comments that are already long past (e.g. after a seek).
            if (pos - due > 3) continue
            if (root.activeCount >= Math.max(1, root.cfg.maxOnScreen)) continue
            root.spawn(comment, lineHeight, baseSpeed)
        }
        root.lastPosition = pos
    }

    Timer {
        id: tick
        // Position-driven frames: the tick rate is now the animation frame
        // rate, so 40 fps (25 ms) keeps scrolling smooth. The old 40 ms was
        // fine when a NumberAnimation interpolated between wall-clock ticks;
        // now each tick computes x/opacity directly. Cost is ~60% more idle
        // wakeups, negligible next to video decode.
        interval: 25
        repeat: true
        running: root.visible && root.player !== null
        onTriggered: root.advance()
    }

    Component {
        id: danmakuItemComponent
        DanmakuItem {}
    }
}
