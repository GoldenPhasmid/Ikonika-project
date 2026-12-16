import QtQuick
import Ikonika

Item
{
    id: root

    required property bool todayActive
    required property bool goalComplete
    required property DailySessionController daily
    property var training: null
    property var review: null
    property bool tapEnabled: true
    property rect crop

    readonly property bool present: root.visible && root.todayActive
    readonly property bool ready: root.currentClip !== null
    readonly property bool cropped: root.crop.width > 0 && root.crop.height > 0
    readonly property var currentClip: player.clips[root.clipId] ?? null
    readonly property var interestedClips: ["interested-left", "interested"]
    readonly property var meowClips: ["big-eyed-meow-left", "big-eyed-meow-right"]
    readonly property var idleBreakReactions: [
        { weight: 20, clips: ["paw-lick"] },
        { weight: 20, clips: ["hear-something", "hear-something-right"] },
        { weight: 7, clips: root.interestedClips },
        { weight: 15, clips: ["side-eye-left", "side-eye-right"] },
        { weight: 10, clips: root.meowClips },
        { weight: 8, clips: ["incoming-sneeze"] },
        { weight: 20, clips: ["track-an-imaginary-fly"] }
    ]
    readonly property var zeroProgressTapReactions: [
        { weight: 45, clips: root.interestedClips },
        { weight: 40, clips: root.meowClips },
        { weight: 15, clips: ["angry-head-shake"] }
    ]
    readonly property var tapReactions: [
        { weight: 40, clips: root.interestedClips },
        { weight: 40, clips: root.meowClips },
        { weight: 20, clips: ["paw-boop"] }
    ]
    readonly property var sleepIdleBreakReactions: ["sleep-idle-break", "deep-sleep-sigh", "dream-meow", "dream-snack"]
        .map(clip => ({ weight: 1, clips: [clip] }))
    readonly property var sleepTapReactions: ["sleep-tap-reaction", "sleepy-protest", "half-awake-squeak", "startled-then-freezes"]
        .map(clip => ({ weight: 1, clips: [clip] }))
    readonly property bool awakeIdle: root.clipId === "idle" && !root.goalReached
    readonly property bool asleepIdle: root.clipId === "idle-sleep" && root.goalReached
    readonly property bool canReact: root.present && (root.awakeIdle || root.asleepIdle)
    readonly property bool playingAwakeReaction: root.idleBreakReactions.some(reaction => reaction.clips.includes(root.clipId))
        || root.tapReactions.some(reaction => reaction.clips.includes(root.clipId))
    readonly property bool playingSleepReaction: root.sleepIdleBreakReactions.some(reaction => reaction.clips.includes(root.clipId))
        || root.sleepTapReactions.some(reaction => reaction.clips.includes(root.clipId))
    readonly property int frameNumber: Math.min(Math.floor(root.playbackFrame), root.currentClip?.frames ?? 1)
    readonly property bool blinking: blinkHold.running || (root.playingAwakeReaction
        && (root.currentClip?.blinkFrames.includes(root.frameNumber) ?? false))
    readonly property bool reactionQueued: root.milestoneReactionPending || root.sessionReactionPending
        || root.queuedReaction.length > 0
    readonly property var idleEyes: ["Eyes Normal", "Eyes Excited", "Eyes Happy"]
    readonly property int maximumBreathWait: 250
    property int learningDay: -1
    readonly property int completedSessions: root.daily.completedSessionsToday
    property bool goalReached: false
    property bool reviewComplete: false
    property bool learnComplete: false
    property bool milestoneReactionPending: false
    property bool waitingForSleep: false
    property bool sessionReactionPending: false
    property bool nightEyes: false
    property bool finishingBreath: false
    property string queuedReaction: ""
    property string lastReactionClip: ""
    property string clipId: ""
    property real playbackFrame: 1
    readonly property var heldPose:
    {
        const parts = probe.environmentVariable("IKONIKA_STORE_SHOT_LUFI").split(":")
        const frame = parseInt(parts[1])
        if (parts[0].length === 0 || isNaN(frame))
            return null
        return { clip: parts[0], frame: frame, eyes: parts.length > 2 ? "Eyes " + parts[2] : "" }
    }

    function refreshNightEyes()
    {
        const hour = new Date().getHours()
        root.nightEyes = root.heldPose === null && (hour >= 22 || hour < 6)
    }

    function holdPose()
    {
        const clip = player.clips[root.heldPose.clip]
        if (!clip)
        {
            console.warn("Lufi store shot: no clip named", root.heldPose.clip)
            return false
        }

        playback.stop()
        wakeDelay.stop()
        blinkHold.stop()
        root.clipId = root.heldPose.clip
        root.playbackFrame = Math.max(1, Math.min(root.heldPose.frame, clip.frames))
        root.nightEyes = false
        console.info("Lufi store shot: held", root.clipId, "on frame", root.playbackFrame, "of", clip.frames)
        return true
    }

    function queueSessionReaction()
    {
        player.queueSessionReaction()
        Qt.callLater(root.syncProgress)
    }

    function syncProgress()
    {
        if (root.heldPose !== null && player.clips.idle && root.holdPose())
            return

        const progress = player.syncDay(-1, root.goalComplete)
        const reviewComplete = root.daily.dueCount === 0 && root.daily.reviewedToday > 0
        const learnComplete = root.daily.dailyGoal > 0 && root.daily.wordsLeftForGoal === 0
        const reachedMilestone = (reviewComplete && !root.reviewComplete) || (learnComplete && !root.learnComplete)
        const reachedGoal = progress.goalReached === true && !root.goalReached
        root.goalReached = progress.goalReached === true
        root.sessionReactionPending = progress.reactionPending === true
        if (root.learningDay !== progress.learningDay)
        {
            root.learningDay = progress.learningDay
            playback.stop()
            wakeDelay.stop()
            blinkHold.stop()
            root.clipId = ""
            root.queuedReaction = ""
            root.lastReactionClip = ""
            root.milestoneReactionPending = false
            root.waitingForSleep = false
        }
        else if (root.clipId !== "" && root.clipId !== "idle-sleep" && root.clipId !== "active-to-sleep"
            && !root.waitingForSleep && (reachedGoal || (!root.goalReached && reachedMilestone)))
            root.milestoneReactionPending = true
        root.reviewComplete = reviewComplete
        root.learnComplete = learnComplete

        if (!root.present || !player.clips.idle)
        {
            root.pausePlayback()
            wakeDelay.stop()
            blinkHold.stop()
            return
        }

        root.refreshNightEyes()
        if (root.goalReached)
        {
            wakeDelay.stop()
            if (root.clipId === "")
                root.playClip("idle-sleep")
        }
        else if (progress.wake)
        {
            if (root.clipId === "")
                root.playClip("idle-sleep")
            if (!wakeDelay.running)
                wakeDelay.start()
        }
        else if (root.clipId === "")
            root.playClip("idle")

        root.finishBreath()
        root.resumePlayback()
    }

    function playClip(next)
    {
        const clip = player.clips[next]
        playback.stop()
        if (root.clipId !== next)
        {
            blinkHold.stop()
            console.info("Lufi animation", next)
        }
        root.clipId = next
        if (root.playingAwakeReaction || root.playingSleepReaction || next === "angry-head-shake")
            root.lastReactionClip = next
        root.waitingForSleep = false
        root.playbackFrame = 1
        root.finishingBreath = false
        const tempo = next === "idle" ? 0.94 + Math.random() * 0.12 : 1
        root.configurePlayback(1, clip.frames + 1, 1000 * clip.frames / (clip.fps * tempo))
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
        if (!root.present || !root.ready || root.waitingForSleep || playback.running)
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

    function pickClip(choices)
    {
        const available = choices.filter(clip => player.clips[clip])
        return available[Math.floor(Math.random() * available.length)]
    }

    function pickReaction(pool)
    {
        const available = pool.filter(reaction => reaction.clips.some(clip => player.clips[clip]))
        const fresh = available.filter(reaction => !reaction.clips.includes(root.lastReactionClip))
        const choices = fresh.length > 0 ? fresh : available
        let ticket = Math.random() * choices.reduce((total, reaction) => total + reaction.weight, 0)
        for (const reaction of choices)
        {
            ticket -= reaction.weight
            if (ticket < 0)
                return root.pickClip(reaction.clips)
        }
        return ""
    }

    function queueReaction(clip)
    {
        if (clip && root.canReact && !root.reactionQueued)
        {
            root.queuedReaction = clip
            root.finishBreath()
        }
    }

    function reactToTap()
    {
        if (root.asleepIdle)
        {
            root.queueReaction(root.pickReaction(root.sleepTapReactions))
            return
        }

        root.queueReaction(root.pickReaction(root.completedSessions === 0 ? root.zeroProgressTapReactions : root.tapReactions))
    }

    function finishBreath()
    {
        if ((root.clipId !== "idle" && !root.asleepIdle) || !root.present
            || !root.reactionQueued || root.finishingBreath || blinkHold.running)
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
        if (root.clipId === "active-to-sleep" || root.clipId === "idle-sleep" || root.playingSleepReaction)
        {
            const next = root.asleepIdle && root.queuedReaction.length > 0 ? root.queuedReaction : "idle-sleep"
            root.queuedReaction = ""
            root.playClip(next)
            return
        }
        if (root.milestoneReactionPending)
        {
            if (root.sessionReactionPending)
                player.consumeSessionReaction()
            root.sessionReactionPending = false
            root.milestoneReactionPending = false
            root.queuedReaction = ""
            root.playClip("paw-boop")
            return
        }
        if (root.goalReached && root.clipId === "paw-boop")
        {
            root.playbackFrame = root.currentClip.frames
            root.waitingForSleep = true
            return
        }
        if (!root.awakeIdle || !root.reactionQueued)
        {
            root.playClip("idle")
            root.finishBreath()
            return
        }

        let next = root.queuedReaction
        if (root.sessionReactionPending)
        {
            player.consumeSessionReaction()
            root.sessionReactionPending = false
            next = root.pickClip(["paw-lick", "paw-boop"])
        }
        root.queuedReaction = ""
        root.playClip(next)
    }

    function randomDelay(minimum, maximum)
    {
        return Math.round(minimum + Math.random() * (maximum - minimum))
    }

    onPresentChanged: Qt.callLater(root.syncProgress)
    onGoalCompleteChanged: Qt.callLater(root.syncProgress)
    Component.onCompleted: Qt.callLater(root.syncProgress)

    UiProbe
    {
        id: probe
    }

    activeFocusOnTab: root.canReact
    Accessible.name: qsTr("Lufi")
    Accessible.role: root.canReact ? Accessible.Button : Accessible.Graphic
    Accessible.onPressAction: root.reactToTap()
    Keys.onReturnPressed: root.reactToTap()
    Keys.onSpacePressed: root.reactToTap()

    Connections
    {
        target: root.daily
        function onCountsChanged() { Qt.callLater(root.syncProgress) }
    }

    Connections
    {
        target: root.training

        function onSessionEnded()
        {
            if (!root.training.formsSession)
                root.queueSessionReaction()
        }
    }

    Connections
    {
        target: root.review
        function onSessionEnded() { root.queueSessionReaction() }
    }

    TapHandler
    {
        enabled: root.tapEnabled && root.canReact
        onTapped: root.reactToTap()
    }

    HoverHandler
    {
        enabled: root.tapEnabled && root.canReact
        cursorShape: Qt.PointingHandCursor
    }

    LufiAnimation
    {
        id: player

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: !root.ready ? 0 : root.cropped ? root.width : root.height * root.currentClip.width / root.currentClip.height
        height: root.ready ? root.height : 0
        viewBox:
        {
            const clip = root.currentClip
            if (!clip)
                return Qt.rect(0, 0, 0, 0)
            if (!root.cropped)
                return Qt.rect(0, 0, clip.width, clip.height)

            return Qt.rect(root.crop.x * clip.width, root.crop.y * clip.height,
                           root.crop.width * clip.width, root.crop.height * clip.height)
        }
        clipName: root.clipId
        selectedEyes: root.heldPose !== null && root.heldPose.eyes.length > 0 ? root.heldPose.eyes
            : root.awakeIdle || root.playingAwakeReaction
            ? (root.blinking ? "Eyes Closed" : root.idleEyes[Math.min(root.completedSessions, root.idleEyes.length - 1)])
            : "Eyes Authored"
        nightEyes: root.nightEyes
        sleepSymbolColour: AppTheme.colourText
        frame: root.frameNumber

        onClipsChanged: Qt.callLater(root.syncProgress)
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
        id: wakeDelay

        interval: 2000
        onTriggered:
        {
            if (!root.present)
                return

            const progress = player.syncDay(root.learningDay, root.goalComplete)
            if (progress.wake && progress.learningDay === root.learningDay)
                root.playClip("sleep-to-awake")
            else
                root.syncProgress()
        }
    }

    Timer
    {
        interval: 2000
        running: root.present && root.waitingForSleep
        onTriggered: root.playClip("active-to-sleep")
    }

    Timer
    {
        interval: 1000
        repeat: true
        running: root.present
        onTriggered: root.refreshNightEyes()
    }

    Timer
    {
        interval: root.randomDelay(2500, 5500)
        repeat: true
        running: root.present && root.awakeIdle && !root.reactionQueued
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

    Timer
    {
        interval: root.randomDelay(18000, 35000)
        repeat: true
        running: root.canReact && !root.reactionQueued
        onTriggered:
        {
            interval = root.randomDelay(18000, 35000)
            root.queueReaction(root.pickReaction(root.asleepIdle ? root.sleepIdleBreakReactions : root.idleBreakReactions))
        }
    }
}
