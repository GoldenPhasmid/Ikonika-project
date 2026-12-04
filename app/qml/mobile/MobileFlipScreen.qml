import QtQuick
import QtQuick.Layouts

Item
{
    id: root

    property var controller: FlipRecallController {}

    property var store: null

    property bool showComplete: true
    property bool inSession: false
    property bool cardEditable: false
    property bool showMute: true
    property bool showOptions: true

    property string exerciseName: qsTr("Flip")
    property string incorrectLabel: qsTr("I forgot")
    property string correctLabel: qsTr("I knew it")

    readonly property bool finished: root.controller.finished
    readonly property bool wordShown: root.controller.showsTargetLanguage
    readonly property bool hiddenSideOpen: root.controller.answered
    readonly property string hiddenSideText: root.hiddenSideOpen ? root.controller.lastRevealedAnswer : "?"
    readonly property real heldSwipe: parseFloat(probe.environmentVariable("IKONIKA_STORE_SHOT_SWIPE"))

    function applyHeldSwipe()
    {
        if (isNaN(root.heldSwipe) || root.finished || shell.width <= 0)
            return

        if (!root.controller.answered)
        {
            root.controller.reveal()
            return
        }

        shell.holdSwipe(root.heldSwipe)
    }

    onHiddenSideOpenChanged: Qt.callLater(root.applyHeldSwipe)
    Component.onCompleted: Qt.callLater(root.applyHeldSwipe)

    UiProbe
    {
        id: probe
    }

    signal done()
    signal endSessionRequested()
    signal editCardRequested()
    signal restartRequested()
    signal completeRequested()
    signal wordTapped(string word, string sentence, var place)

    MobileExerciseShell
    {
        id: shell

        anchors.fill: parent
        visible: !(root.finished && root.showComplete)

        exerciseName: root.exerciseName
        showMute: root.showMute
        showOptions: root.showOptions
        store: root.store
        controller: root.controller

        progress: root.controller.exerciseProgress

        questionSideNames: root.store ? root.store.questionSideNames : []
        questionSideIndex: root.store ? root.store.questionSide : 0
        inSession: root.inSession

        onExitRequested: root.done()
        onWidthChanged: Qt.callLater(root.applyHeldSwipe)

        swipeEnabled: !root.finished && root.controller.answered
        swipeHints: true
        onSwiped: function(direction)
        {
            shell.swipeOut(direction > 0 ? function() { root.controller.answerYes() } : function() { root.controller.answerNo() },
                           direction)
        }
        onEndSessionRequested: root.endSessionRequested()
        cardEditable: root.cardEditable
        onEditCardRequested: root.editCardRequested()

        onRestartRequested:
        {
            if (root.inSession)
            {
                root.restartRequested()
            }
            else
            {
                root.controller.restart()
            }
        }

        onCompleteRequested: root.completeRequested()
        onQuestionSideChosen: function(index) { if (root.store) root.store.questionSide = index }

        MobileContentArea
        {
            swipeColour: shell.swipeFrameColour
            swipeStrength: shell.swipeHintStrength

            posText: root.controller.cardMeta
            posVisible: root.controller.cardMeta.length > 0
            counterText: qsTr("%1 / %2")
                .arg(root.controller.currentSessionCount)
                .arg(root.controller.maxSessionCount)

            primaryContent: [
                MobilePromptText
                {
                    text: root.wordShown ? root.controller.prompt : root.hiddenSideText
                    gender: root.wordShown ? root.controller.headwordGender : -1
                    verbGroup: root.wordShown ? root.controller.headwordVerbGroup : ""
                    baseColour: root.wordShown || root.hiddenSideOpen ? AppTheme.colourText : AppTheme.colourMuted
                },
                Text
                {
                    objectName: "flip_phonetic"

                    text: (root.wordShown || root.hiddenSideOpen) && root.controller.phonetic.length > 0
                        ? root.controller.phonetic : " "
                    font.pixelSize: AppMetrics.fontTitle
                    font.family: AppMetrics.fontFamily
                    color: AppTheme.colourMuted
                    Layout.fillWidth: true
                    Layout.topMargin: -13
                    horizontalAlignment: Text.AlignHCenter
                }
            ]

            secondaryContent: [
                Text
                {
                    text: root.wordShown ? root.hiddenSideText : root.controller.prompt
                    font.pixelSize: AppMetrics.sessionTranslationSize
                    font.weight: Font.Medium
                    font.family: AppMetrics.fontFamily
                    color: !root.wordShown && !root.controller.showsTargetLanguage ? AppTheme.verbGroupColours[root.controller.targetVerbGroup] ?? AppTheme.colourText
                        : !root.wordShown || root.hiddenSideOpen ? AppTheme.colourText : AppTheme.colourMuted
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                },
                Item
                {
                    Layout.fillHeight: true
                },
                MobileExampleBlock
                {
                    id: exampleBlock

                    sentence: root.hiddenSideOpen ? root.controller.example : ""
                    translation: root.controller.exampleTranslation

                    onWordTapped: function(word, sentence, place) { root.wordTapped(word, sentence, place) }
                }
            ]

            secondaryFillsArea: true

            MouseArea
            {
                anchors.fill: parent
                enabled: !root.controller.answered
                onClicked: root.controller.reveal()
            }
        }

        actions: [
            MobileSessionButton
            {
                label: qsTr("Reveal")
                visible: !root.controller.answered

                onClicked: root.controller.reveal()
            },
            MobileButtonPair
            {
                visible: root.controller.answered

                leftLabel: root.incorrectLabel
                rightLabel: root.correctLabel
                leftMarkColour: AppTheme.colourWrong
                rightMarkColour: AppTheme.colourCorrect

                onLeftClicked: shell.swap(function() { root.controller.answerNo() })
                onRightClicked: shell.swap(function() { root.controller.answerYes() })
            }
        ]
    }

    MobileExerciseCompleteScreen
    {
        anchors.fill: parent
        visible: root.finished && root.showComplete

        exerciseName: root.exerciseName

        wordCount: root.controller.currentSessionCount
        elapsedSeconds: root.controller.elapsedSeconds

        onDoneClicked: root.done()
    }
}
