import QtQuick

Item
{
    id: root

    property bool waiting: false
    readonly property bool running: minimumDelay.running || root.waiting

    signal triggered()

    function start()
    {
        root.waiting = false
        minimumDelay.restart()
        speechLimit.restart()
    }

    function stop()
    {
        root.waiting = false
        minimumDelay.stop()
        speechLimit.stop()
    }

    function fire()
    {
        root.stop()
        root.triggered()
    }

    Timer
    {
        id: minimumDelay

        interval: AppMetrics.exerciseAdvanceDelayCorrect

        onTriggered:
        {
            if (!AppSpeech.busy)
            {
                root.fire()

                return
            }

            console.info("auto-advance waits for the speech to finish")

            root.waiting = true
        }
    }

    Timer
    {
        id: speechLimit

        interval: AppMetrics.exerciseAdvanceSpeechLimit

        onTriggered:
        {
            console.info("auto-advance stopped waiting for the speech after", interval, "ms")

            root.fire()
        }
    }

    Connections
    {
        target: AppSpeech
        enabled: root.waiting

        function onBusyChanged(value)
        {
            if (!value)
            {
                root.fire()
            }
        }
    }
}
