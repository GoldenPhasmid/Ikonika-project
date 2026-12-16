import QtQuick
import Ikonika

Item
{
    id: root

    property bool active: true

    readonly property bool present: root.visible && root.active && Qt.application.state === Qt.ApplicationActive
    readonly property bool ready: root.currentClip !== null
    readonly property var currentClip: player.clips[root.clipId] ?? null
    readonly property real aspect: player.clips.idle ? player.clips.idle.width / player.clips.idle.height : 0
    readonly property var celebrations: [
        { weight: 40, clips: ["paw-boop"] },
        { weight: 30, clips: ["track-an-imaginary-fly"] },
        { weight: 30, clips: ["big-eyed-meow-left", "big-eyed-meow-right"] }
    ]
    readonly property bool celebrating: root.clipId !== "" && root.clipId !== "idle"
    readonly property int frameNumber: Math.min(Math.floor(root.playbackFrame), root.currentClip?.frames ?? 1)
    readonly property bool blinking: blinkHold.running
        || (root.celebrating && (root.currentClip?.blinkFrames.includes(root.frameNumber) ?? false))
    readonly property int maximumBreathWait: 250
    property bool celebrated: false
    property bool nightEyes: false
    property bool finishingBreath: false
    property string queuedClip: ""
    property string lastClip: ""
    property string clipId: ""
    property real playbackFrame: 1

    function refreshNightEyes()
    {
        const hour = new Date().getHours()
        root.nightEyes = hour >= 22 || hour < 6
    }

    function start()
    {
        if (!root.present || !player.clips.idle)
        {
            root.pausePlayback()
            return
        }

        root.refreshNightEyes()
        if (!root.celebrated)
        {
            root.celebrated = true
            root.playClip("idle")
            root.queuedClip = root.pickCelebration()
            entryDelay.restart()
            return
        }

        root.resumePlayback()
    }

    function playClip(next)
    {
        const clip = player.clips[next]
        if (!clip)
        {
            console.warn("Lufi celebration: no clip named", next)
            next = "idle"
        }

        playback.stop()
        if (root.clipId !== next)
        {
            blinkHold.stop()
            console.info("Lufi celebration", next)
        }
        root.clipId = next
        if (next !== "idle")
            root.lastClip = next
        root.playbackFrame = 1
        root.finishingBreath = false
        const frames = player.clips[next].frames
        const tempo = next === "idle" ? 0.94 + Math.random() * 0.12 : 1
        root.configurePlayback(1, frames + 1, 1000 * frames / (player.clips[next].fps * tempo))
        Qt.callLater(root.resumePlayback)
    }

    function configurePlayback(firstFrame, endFrame, duration)
    {
        playback.from = firstFrame
        playback.to = endFrame
        playback.duration = Math.max(1, Math.round(duration))
        playback.elapsed = 0
    }

    function resumePlayback()
    {
        if (!root.present || !root.ready || playback.running)
            return

        playback.startedAt = player.playbackTime() - playback.elapsed
        playback.start()
    }

    function pausePlayback()
    {
        if (!playback.running)
            return

        playback.elapsed = Math.min(player.playbackTime() - playback.startedAt, playback.duration)
        playback.stop()
    }

    function pickCelebration()
    {
        const available = root.celebrations
            .map(entry => ({ weight: entry.weight, clips: entry.clips.filter(clip => player.clips[clip]) }))
            .filter(entry => entry.clips.length > 0 && !entry.clips.includes(root.lastClip))
        let ticket = Math.random() * available.reduce((total, entry) => total + entry.weight, 0)
        for (const entry of available)
        {
            ticket -= entry.weight
            if (ticket < 0)
                return entry.clips[Math.floor(Math.random() * entry.clips.length)]
        }
        return ""
    }

    function finishBreath()
    {
        if (root.clipId !== "idle" || !root.present || root.queuedClip.length === 0
            || root.finishingBreath || blinkHold.running)
            return

        const frame = root.playbackFrame
        if (frame <= 1 || frame >= root.currentClip.frames)
        {
            root.advance()
            return
        }

        const remaining = playback.duration * (playback.to - frame) / (playback.to - playback.from)
        if (remaining > root.maximumBreathWait)
        {
            playback.stop()
            root.finishingBreath = true
            root.configurePlayback(frame, root.currentClip.frames, root.maximumBreathWait)
            Qt.callLater(root.resumePlayback)
        }
    }

    function advance()
    {
        const next = root.clipId === "idle" && root.queuedClip.length > 0 && !entryDelay.running ? root.queuedClip : "idle"
        if (next !== "idle")
            root.queuedClip = ""
        root.playClip(next)
    }

    function reactToTap()
    {
        if (root.clipId !== "idle" || root.queuedClip.length > 0)
            return

        console.info("Lufi celebration tapped")
        root.queuedClip = root.pickCelebration()
        root.finishBreath()
    }

    function randomDelay(minimum, maximum)
    {
        return Math.round(minimum + Math.random() * (maximum - minimum))
    }

    onPresentChanged: Qt.callLater(root.start)
    Component.onCompleted: Qt.callLater(root.start)

    Accessible.name: qsTr("Lufi")
    Accessible.role: Accessible.Button
    Accessible.onPressAction: root.reactToTap()

    TapHandler
    {
        onTapped: root.reactToTap()
    }

    HoverHandler
    {
        cursorShape: Qt.PointingHandCursor
    }

    LufiAnimation
    {
        id: player

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: root.ready ? Math.min(root.width, root.height * root.aspect) : 0
        height: root.ready ? width / root.aspect : 0
        opacity: root.ready ? 1 : 0
        viewBox: root.ready ? Qt.rect(0, 0, root.currentClip.width, root.currentClip.height) : Qt.rect(0, 0, 0, 0)
        clipName: root.clipId
        selectedEyes: root.blinking ? "Eyes Closed" : "Eyes Happy"
        nightEyes: root.nightEyes
        sleepSymbolColour: AppTheme.colourText
        frame: root.frameNumber

        onClipsChanged: Qt.callLater(root.start)

        Behavior on opacity { NumberAnimation { duration: AppMetrics.motionSlow; easing.type: AppMetrics.motionEasing } }
    }

    FrameAnimation
    {
        id: playback

        property real from: 1
        property real to: 1
        property real duration: 1
        property real elapsed: 0
        property real startedAt: 0

        onTriggered:
        {
            const elapsed = player.playbackTime() - playback.startedAt
            if (elapsed >= playback.duration)
            {
                playback.stop()
                root.advance()
                return
            }

            root.playbackFrame = playback.from + (playback.to - playback.from) * elapsed / playback.duration
        }
    }

    Timer
    {
        id: entryDelay

        interval: AppMetrics.motionSlow
        onTriggered: root.finishBreath()
    }

    Timer
    {
        interval: root.randomDelay(2500, 5500)
        repeat: true
        running: root.present && root.clipId === "idle" && root.queuedClip.length === 0
        onTriggered:
        {
            interval = root.randomDelay(2500, 5500)
            blinkHold.restart()
        }
    }

    Timer
    {
        id: blinkHold

        interval: 160
        onTriggered: root.finishBreath()
    }
}
