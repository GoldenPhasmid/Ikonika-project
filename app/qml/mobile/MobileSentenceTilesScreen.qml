import QtQuick
import QtQuick.Layouts

Item
{
    id: root

    required property var controller

    property var store: null

    property bool showComplete: true
    property bool inSession: false
    readonly property bool buildsTranslation: !!root.controller && root.controller.buildsTranslation
    readonly property bool showsSource: !!root.controller && root.controller.showsSource

    property string exerciseName: root.typing
        ? qsTr("Type the sentence")
        : root.showsSource
            ? (root.buildsTranslation ? qsTr("Translate the sentence") : qsTr("Build from the translation"))
            : (root.buildsTranslation ? qsTr("Listen and translate") : qsTr("Build a sentence"))

    readonly property bool finished: root.controller ? root.controller.finished : false
    readonly property bool answered: root.controller ? root.controller.answered : false
    readonly property bool revealed: !root.finished && root.answered

    readonly property bool sessionStage: !!root.controller && root.controller.typingAllowed
    readonly property bool typing: root.sessionStage && root.controller.typing
    readonly property bool awaiting: !root.finished && !root.answered
    readonly property bool bankShown: !root.typing && !root.revealed

    readonly property var tiles: root.controller && root.controller.tiles ? root.controller.tiles : []
    readonly property var placed: root.controller && root.controller.placed ? root.controller.placed : []

    readonly property color answerColour: !root.revealed
        ? AppTheme.colourBorder
        : (root.controller.lastAnswerCorrect ? AppTheme.colourCorrect : AppTheme.colourWrong)

    signal done()
    signal endSessionRequested()
    signal restartRequested()
    signal completeRequested()
    signal wordHeld(string word)
    signal wordTapped(string word, string sentence, var place)

    function advance()
    {
        shell.swap(function()
        {
            answerField.clear()
            tileInput.clear()
            root.controller.advance()
            root.focusInput()
        })
    }

    function focusInput()
    {
        if (!root.visible || !root.awaiting)
        {
            return
        }

        if (root.typing)
        {
            answerField.forceActiveFocus()
        }
        else
        {
            tileInput.forceActiveFocus()
        }

        Qt.inputMethod.show()
    }

    function normalised(word)
    {
        return word.toLowerCase().replace(/[’]/g, "'").replace(/[.,!?;:«»"“”()…¡¿]/g, "").trim()
    }

    function folded(word)
    {
        return root.normalised(word).normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/\u0153/g, "oe").replace(/\u00e6/g, "ae")
    }

    function findTile(typed, matches)
    {
        const found = []

        for (let index = 0; index < root.tiles.length; ++index)
        {
            if (root.placed.indexOf(index) < 0 && matches(root.tiles[index], typed))
            {
                found.push(index)
            }
        }

        return found
    }

    function placeTyped()
    {
        const typed = tileInput.text + tileInput.preeditText

        if (root.normalised(typed).length === 0)
        {
            tileInput.clear()

            return false
        }

        if (root.controller.canSubmit)
        {
            typingChip.shake()

            return false
        }

        const rules = [
            function(tile, text) { return root.normalised(tile) === root.normalised(text) },
            function(tile, text) { return root.folded(tile) === root.folded(text) },
            function(tile, text) { return root.folded(tile).startsWith(root.folded(text)) }
        ]

        for (let rule = 0; rule < rules.length; ++rule)
        {
            const found = root.findTile(typed, rules[rule])

            if (found.length === 1 || (found.length > 1 && rule < rules.length - 1))
            {
                tileInput.clear()
                root.controller.placeTile(found[0])

                return true
            }
        }

        typingChip.shake()

        return false
    }

    function submitTiles()
    {
        const typed = tileInput.text + tileInput.preeditText

        if (root.normalised(typed).length > 0 && !root.placeTyped())
        {
            return
        }

        root.controller.submit()
    }

    function removeLastTile()
    {
        if (root.placed.length > 0)
        {
            root.controller.removeTile(root.placed[root.placed.length - 1])
        }
    }

    function submitOrAdvance()
    {
        if (root.revealed)
        {
            root.advance()

            return
        }

        if (!root.awaiting)
        {
            return
        }

        if (root.typing)
        {
            if (answerField.text.trim().length > 0)
            {
                root.controller.submitTyped(answerField.text)
            }

            return
        }

        root.submitTiles()
    }

    onAwaitingChanged: if (!root.awaiting) tileInput.focus = false
    onVisibleChanged: if (root.visible) Qt.callLater(root.focusInput)
    onTypingChanged: Qt.callLater(root.focusInput)
    Component.onCompleted: Qt.callLater(root.focusInput)

    Connections
    {
        target: root.controller

        function onAnswerGraded(correct)
        {
            if (!correct && root.typing)
            {
                answerField.shake()
            }
        }
    }

    MobileExerciseShell
    {
        id: shell

        anchors.fill: parent
        visible: !(root.finished && root.showComplete)

        exerciseName: root.exerciseName
        store: root.store
        controller: root.controller
        hasActions: true

        showTypingOption: root.sessionStage
        typingOn: root.typing
        onTypingToggled: root.controller.typing = !root.controller.typing

        progress: root.controller ? root.controller.exerciseProgress : 0

        questionSideNames: []
        inSession: root.inSession

        onExitRequested: root.done()
        onEndSessionRequested: root.endSessionRequested()

        onRestartRequested:
        {
            if (root.inSession)
            {
                root.restartRequested()
            }
            else
            {
                root.controller.startSession()
            }
        }

        onCompleteRequested: root.completeRequested()

        actions: MobileSessionButton
        {
            label: root.revealed ? qsTr("Continue") : qsTr("Submit")
            interactive: root.revealed || (root.awaiting && (root.typing
                ? answerField.text.trim().length > 0
                : !!root.controller && root.controller.canSubmit))

            onClicked: root.submitOrAdvance()
        }

        MobileContentArea
        {
            posVisible: false
            primaryFillsArea: true
            primaryFitsContent: true
            primaryShare: 40
            counterText: root.controller
                ? qsTr("%1 / %2").arg(root.controller.currentSessionCount).arg(root.controller.maxSessionCount)
                : ""

            primaryContent: [
                Item
                {
                    Layout.fillHeight: true
                },
                MobilePlayButton
                {
                    visible: !root.revealed && !root.showsSource
                    Layout.fillWidth: true
                    playing: root.controller ? root.controller.speaking : false

                    onClicked: root.controller.replay()
                },
                MobileSentenceText
                {
                    visible: !root.revealed && root.showsSource
                    sentence: root.controller ? root.controller.sourceText : ""
                    holdEnabled: false
                },
                MobileSentenceText
                {
                    visible: root.revealed
                    sentence: root.controller ? root.controller.lastRevealedAnswer : ""
                    tapEnabled: true

                    onWordHeld: function(word) { root.wordHeld(word) }
                    onWordTapped: function(word, sentence, place) { root.wordTapped(word, sentence, place) }
                },
                Text
                {
                    visible: root.revealed
                    Layout.fillWidth: true
                    text: root.controller ? root.controller.lastTranslation : ""
                    font.pixelSize: AppMetrics.sessionOptionSize
                    font.weight: Font.Medium
                    font.family: AppMetrics.fontFamily
                    color: AppTheme.colourSubtle
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                },
                Item
                {
                    visible: !root.revealed
                    Layout.fillHeight: true
                },
                Item
                {
                    visible: root.revealed
                    Layout.preferredHeight: AppMetrics.gapLarge
                },
                MobileCenteredFlow
                {
                    visible: root.bankShown
                    Layout.fillWidth: true
                    spacing: AppMetrics.gapSmall

                    Repeater
                    {
                        model: root.tiles

                        delegate: MobileWordTile
                        {
                            id: bankTile

                            required property string modelData
                            required property int index

                            text: modelData
                            interactive: !root.finished && !root.answered
                            used: root.placed.indexOf(index) >= 0 || tileDrag.source === bankTile

                            TileDragHandler
                            {
                                enabled: bankTile.interactive && root.placed.indexOf(bankTile.index) < 0
                                overlay: tileDrag
                                tileIndex: bankTile.index
                                tileText: bankTile.modelData
                                fromAnswer: false
                            }

                            onClicked: root.controller.placeTile(index)
                            onHeld: root.wordHeld(text)
                        }
                    }
                }
            ]

            secondaryContent: [
                MobileAnswerField
                {
                    id: answerField

                    visible: root.typing
                    focus: root.visible && root.typing && !root.finished
                    placeholderText: qsTr("Type the sentence")
                    locked: !root.awaiting
                    marked: root.revealed
                    correct: !!root.controller && root.controller.lastAnswerCorrect

                    onAccepted: root.submitOrAdvance()
                },
                Rectangle
                {
                    id: answerWell

                    visible: !root.typing
                    Layout.fillWidth: true
                    implicitHeight: Math.max(answerRow.implicitHeight, tileMeasure.implicitHeight)
                                    + AppMetrics.gapSmall * 2

                    radius: AppMetrics.radiusMedium
                    color: AppTheme.colourSunken
                    border.color: tileInput.activeFocus && root.awaiting ? AppTheme.colourAccent : root.answerColour
                    border.width: root.revealed ? AppMetrics.borderWidth * 2 : AppMetrics.borderWidth

                    Behavior on border.color { ColorAnimation { duration: AppMetrics.motionBase } }

                    MouseArea
                    {
                        anchors.fill: parent
                        enabled: root.awaiting

                        onClicked: tileInput.forceActiveFocus()
                    }

                    Flow
                    {
                        id: answerRow

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: AppMetrics.gapSmall
                        spacing: AppMetrics.gapSmall

                        Repeater
                        {
                            id: answerRepeater

                            model: root.placed

                            delegate: MobileWordTile
                            {
                                id: answerTile

                                required property int modelData

                                readonly property bool lifted: tileDrag.source === answerTile

                                text: root.tiles[modelData] || ""
                                interactive: !root.answered
                                width: answerTile.lifted ? 0 : implicitWidth
                                opacity: answerTile.lifted ? 0 : 1

                                TileDragHandler
                                {
                                    enabled: answerTile.interactive
                                    overlay: tileDrag
                                    tileIndex: answerTile.modelData
                                    tileText: answerTile.text
                                    fromAnswer: true
                                }

                                onClicked: root.controller.removeTile(modelData)
                                onHeld: root.wordHeld(text)
                            }
                        }

                        AppStackingItem
                        {
                            id: dropGap

                            visible: tileDrag.overAnswer && tileDrag.gapShown
                            width: tileDrag.ghostWidth
                            height: tileMeasure.implicitHeight

                            Rectangle
                            {
                                anchors.fill: parent

                                radius: AppMetrics.radiusMedium
                                color: AppTheme.colourPanel
                                opacity: 0.5
                                border.width: AppMetrics.borderWidth
                                border.color: AppTheme.colourBorder
                            }
                        }

                        Rectangle
                        {
                            id: typingChip

                            function shake()
                            {
                                chipShake.play()
                            }

                            visible: root.awaiting
                            width: Math.max(tileInput.contentWidth + AppMetrics.gapCompact * 2,
                                            tileMeasure.implicitHeight * 2)
                            height: tileMeasure.implicitHeight

                            radius: AppMetrics.radiusMedium
                            color: AppTheme.colourPanel
                            border.width: tileDrag.endTarget ? AppMetrics.borderWidth * 2 : AppMetrics.borderWidth
                            border.color: tileInput.activeFocus || tileDrag.endTarget ? AppTheme.colourAccent : AppTheme.colourBorder

                            transform: MobileShake { id: chipShake }

                            Text
                            {
                                anchors.centerIn: parent
                                visible: tileInput.text.length === 0 && tileInput.preeditText.length === 0
                                text: qsTr("type...")
                                font.pixelSize: AppMetrics.sessionOptionSize
                                font.weight: Font.Medium
                                font.family: AppMetrics.fontFamily
                                color: AppTheme.colourMuted
                            }

                            TextInput
                            {
                                id: tileInput

                                anchors.fill: parent
                                anchors.leftMargin: AppMetrics.gapCompact
                                anchors.rightMargin: AppMetrics.gapCompact

                                readOnly: !root.awaiting
                                verticalAlignment: TextInput.AlignVCenter
                                horizontalAlignment: TextInput.AlignHCenter
                                font.family: AppMetrics.fontFamily
                                font.pixelSize: AppMetrics.sessionOptionSize
                                font.weight: Font.Medium
                                color: AppTheme.colourText
                                selectionColor: AppTheme.colourAccent
                                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase

                                Accessible.name: qsTr("Type a word")

                                onTextEdited:
                                {
                                    if (tileInput.text.endsWith(" "))
                                    {
                                        tileInput.text = tileInput.text.trim()
                                        root.placeTyped()
                                    }
                                }

                                onAccepted: root.submitTiles()

                                Keys.onPressed: function(event)
                                {
                                    if (event.key === Qt.Key_Backspace && tileInput.text.length === 0)
                                    {
                                        root.removeLastTile()
                                        event.accepted = true
                                    }
                                }
                            }
                        }
                    }
                }
            ]
        }
    }

    TileDrag
    {
        id: tileDrag

        anchors.fill: parent

        controller: root.controller
        answerArea: answerWell
        answerRepeater: answerRepeater
        gap: dropGap
        endItem: typingChip
        slack: tileMeasure.implicitHeight / 2

        MobileWordTile
        {
            visible: tileDrag.active
            interactive: false
            x: tileDrag.ghostX
            y: tileDrag.ghostY
            scale: 1.08
            text: tileDrag.text
        }
    }

    MobileWordTile
    {
        id: tileMeasure

        visible: false
        text: "M"
    }

    MobileExerciseCompleteScreen
    {
        anchors.fill: parent
        visible: root.finished && root.showComplete

        exerciseName: root.exerciseName

        wordCount: root.controller ? root.controller.currentSessionCount : 0
        countLabel: qsTr("sentences practised")
        elapsedSeconds: root.controller ? root.controller.elapsedSeconds : 0

        onDoneClicked: root.done()
    }
}
