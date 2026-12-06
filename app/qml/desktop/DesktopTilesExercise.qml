import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../TextInsertion.js" as TextInsertion

Item
{
    id: root

    property var controller: null
    property var store: null

    readonly property string kind: "tiles"
    readonly property Item surface: card.surface
    readonly property bool editable: false

    signal wordClicked(string word, string sentence, rect wordRect)

    readonly property bool sessionStage: !!root.controller && root.controller.typingAllowed
    readonly property bool typing: root.sessionStage && root.controller.typing

    readonly property bool buildsTranslation: !!root.controller && root.controller.buildsTranslation
    readonly property bool showsSource: !!root.controller && root.controller.showsSource
    readonly property string instruction: root.showsSource
        ? (root.buildsTranslation ? qsTr("Translate the sentence")
                                  : (root.typing ? qsTr("Type the sentence") : qsTr("Build the sentence from its translation")))
        : root.typing
            ? (root.buildsTranslation ? qsTr("Type the translation") : qsTr("Listen and type the sentence"))
            : (root.buildsTranslation ? qsTr("Build the translation") : qsTr("Listen and build the sentence"))
    readonly property bool voiceSupported: false
    readonly property bool voiceOn: false
    readonly property bool typingSupported: root.sessionStage
    readonly property bool typingOn: root.typing

    readonly property bool revealed: !!root.controller && !root.controller.finished && root.controller.answered
    readonly property bool awaiting: !!root.controller && !root.controller.finished && !root.controller.answered

    readonly property var tiles: root.controller && root.controller.tiles ? root.controller.tiles : []
    readonly property var placed: root.controller && root.controller.placed ? root.controller.placed : []

    function toggleVoice()
    {
    }

    function toggleTyping()
    {
        root.controller.typing = !root.controller.typing
        Qt.callLater(root.focusAnswer)
    }

    function focusAnswer()
    {
        if (!root.awaiting)
        {
            return
        }

        if (root.typing)
        {
            answerField.forceActiveFocus()

            return
        }

        tileInput.forceActiveFocus()
    }

    function advance()
    {
        if (root.revealed)
        {
            card.swap(function()
            {
                answerField.clear()
                tileInput.clear()
                root.controller.advance()
                Qt.callLater(root.focusAnswer)
            })
        }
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
        const typed = tileInput.text

        if (root.normalised(typed).length === 0)
        {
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
        if (root.normalised(tileInput.text).length > 0 && !root.placeTyped())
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
            root.controller.submitTyped(answerField.text + answerField.preeditText)

            return
        }

        root.submitTiles()
    }

    function playVoice()
    {
        root.controller.replay()
    }

    function dontKnow()
    {
        if (root.awaiting)
        {
            root.controller.skip()
        }
    }

    function handleKey(event)
    {
        if (!root.controller)
        {
            return false
        }

        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
        {
            root.submitOrAdvance()

            return true
        }

        return false
    }

    Connections
    {
        target: root.controller

        function onAnswerGraded(correct)
        {
            if (correct)
            {
                card.armMasteryPop()

                return
            }

            if (root.typing)
            {
                answerField.shake()
            }
        }
    }

    onControllerChanged: Qt.callLater(root.focusAnswer)
    onVisibleChanged: if (root.visible) Qt.callLater(root.focusAnswer)
    onTypingChanged: Qt.callLater(root.focusAnswer)

    DesktopSentenceFit
    {
        id: sentenceFit

        width: card.surface.width - AppMetrics.contentPadding * 2
        availableHeight: card.primaryHeight
        foreignText: root.controller && !root.controller.finished ? root.controller.answer : ""
        nativeText: root.revealed ? root.controller.lastTranslation : ""
    }

    DesktopExerciseCard
    {
        id: card

        anchors.fill: parent

        primarySpeaks: root.revealed
        onPrimaryClicked: root.playVoice()

        counterText: root.controller ? qsTr("%1 / %2").arg(root.controller.currentSessionCount).arg(root.controller.maxSessionCount) : ""
        masteryTarget: root.controller ? root.controller.masteryTarget : 0
        masteryFilled: root.controller ? root.controller.cardMasteryCount : 0

        primary: [
            DesktopSentenceText
            {
                maximumSize: sentenceFit.foreignSize
                visible: !root.revealed && root.showsSource
                interactive: false
                sentence: root.controller ? root.controller.sourceText : ""
            },
            DesktopSentenceText
            {
                maximumSize: sentenceFit.foreignSize
                visible: root.revealed
                sentence: root.controller ? root.controller.lastRevealedAnswer : ""

                onWordClicked: function(word, sentence, wordRect) { root.wordClicked(word, sentence, wordRect) }
            },
            DesktopLabel
            {
                Layout.fillWidth: true
                visible: root.revealed && text.length > 0
                text: root.controller ? root.controller.lastTranslation : ""
                font.pixelSize: sentenceFit.nativeSize
                color: AppTheme.colourSubtle
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            },
            DesktopPlayButton
            {
                visible: !root.revealed && !root.showsSource
                Layout.alignment: Qt.AlignHCenter
                playing: root.controller ? root.controller.speaking : false
                keyHint: qsTr("Ctrl+Space")

                onClicked: root.controller.replay()
            },
            DesktopChipArea
            {
                visible: !root.typing && !root.revealed
                interactive: !tileDrag.active
                Layout.fillWidth: true
                Layout.maximumHeight: Math.max(AppMetrics.buttonHeight,
                    card.primaryHeight - AppMetrics.waveformButtonHeight - AppMetrics.gapSmall * 2)
                Layout.topMargin: AppMetrics.gapSmall
                spacing: AppMetrics.gapSmall

                Accessible.role: Accessible.List
                Accessible.name: qsTr("Words")

                Repeater
                {
                    model: root.tiles

                    delegate: DesktopWordTile
                    {
                        id: bankTile

                        required property string modelData
                        required property int index

                        objectName: "tile_bank_" + index
                        text: modelData
                        used: root.placed.indexOf(index) >= 0
                        enabled: root.awaiting && !used
                        opacity: used || tileDrag.source === bankTile ? AppTheme.opacityDisabled : 1.0

                        TileDragHandler
                        {
                            overlay: tileDrag
                            tileIndex: bankTile.index
                            tileText: bankTile.modelData
                            fromAnswer: false
                        }

                        onClicked:
                        {
                            root.controller.placeTile(index)
                            root.focusAnswer()
                        }
                    }
                }
            }
        ]

        secondary: ColumnLayout
        {
            Layout.fillWidth: true
            spacing: AppMetrics.gapSmall

            DesktopAnswerField
            {
                id: answerField

                objectName: "exercise_answer"

                visible: root.typing
                readOnly: !root.awaiting
                marked: root.revealed
                correct: !!root.controller && root.controller.lastAnswerCorrect

            }

            Rectangle
            {
                id: answerWell

                visible: !root.typing
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(card.secondaryHeight, answerTiles.implicitHeight + AppMetrics.gapSmall * 2)

                radius: AppMetrics.radiusMedium
                color: AppTheme.colourWell
                border.width: root.revealed ? AppMetrics.focusRingWidth : AppMetrics.borderWidth
                border.color: !root.revealed ? AppTheme.colourBorder
                                             : (root.controller.lastAnswerCorrect ? AppTheme.colourCorrect : AppTheme.colourWrong)

                Accessible.role: Accessible.List
                Accessible.name: qsTr("Your sentence")

                MouseArea
                {
                    anchors.fill: parent

                    onClicked: root.focusAnswer()
                }

                DesktopChipArea
                {
                    id: answerTiles

                    anchors.fill: parent
                    anchors.margins: AppMetrics.gapSmall
                    spacing: AppMetrics.gapSmall
                    centred: false
                    followEnd: true
                    interactive: !tileDrag.active

                    Repeater
                    {
                        id: answerRepeater

                        model: root.placed

                        delegate: DesktopWordTile
                        {
                            id: answerTile

                            required property int modelData
                            required property int index

                            readonly property bool lifted: tileDrag.source === answerTile

                            objectName: "tile_answer_" + index
                            text: root.tiles[modelData] || ""
                            enabled: root.awaiting
                            width: answerTile.lifted ? 0 : implicitWidth
                            opacity: answerTile.lifted ? 0 : 1

                            TileDragHandler
                            {
                                overlay: tileDrag
                                tileIndex: answerTile.modelData
                                tileText: answerTile.text
                                fromAnswer: true
                            }

                            onClicked: root.controller.removeTile(modelData)
                        }
                    }

                    AppStackingItem
                    {
                        id: dropGap

                        visible: tileDrag.overAnswer && tileDrag.gapShown
                        width: tileDrag.ghostWidth
                        height: AppMetrics.buttonHeight

                        Rectangle
                        {
                            anchors.fill: parent

                            radius: AppMetrics.radiusMedium
                            color: AppTheme.colourSunken
                            border.width: AppMetrics.borderWidth
                            border.color: AppTheme.colourOutline
                        }
                    }

                    Rectangle
                    {
                        id: typingChip

                        property real shakeOffset: 0

                        function shake()
                        {
                            chipShake.restart()
                        }

                        visible: root.awaiting
                        width: Math.max(tileInput.contentWidth + AppMetrics.gapCompact * 2, AppMetrics.buttonHeight)
                        height: AppMetrics.buttonHeight

                        radius: AppMetrics.radiusMedium
                        color: AppTheme.colourCard
                        border.width: tileDrag.endTarget ? AppMetrics.borderWidth * 2 : AppMetrics.borderWidth
                        border.color: tileInput.activeFocus || tileDrag.endTarget ? AppTheme.colourAccent : AppTheme.colourBorder

                        transform: Translate { x: typingChip.shakeOffset }

                        DesktopShakeAnimation
                        {
                            id: chipShake

                            target: typingChip
                        }

                        TextInput
                        {
                            id: tileInput

                            objectName: "tiles_input"

                            anchors.fill: parent
                            anchors.leftMargin: AppMetrics.gapCompact
                            anchors.rightMargin: AppMetrics.gapCompact

                            readOnly: !root.awaiting || root.typing
                            verticalAlignment: TextInput.AlignVCenter
                            horizontalAlignment: TextInput.AlignHCenter
                            font.family: AppMetrics.fontFamily
                            font.pixelSize: AppMetrics.fontLabel
                            font.weight: Font.Medium
                            color: AppTheme.colourText
                            selectionColor: AppTheme.colourAccent
                            inputMethodHints: Qt.ImhNoPredictiveText

                            Accessible.name: qsTr("Type a word")

                            function typeCharacter(character)
                            {
                                TextInsertion.insertAtCursor(tileInput, character)
                            }

                            Keys.onSpacePressed: function(event)
                            {
                                event.accepted = event.text === " " && !(event.modifiers & Qt.ControlModifier)

                                if (event.accepted)
                                {
                                    root.placeTyped()
                                }
                            }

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

            DesktopAccentBar
            {
                readonly property string nativeCode: !!root.store ? (root.store.nativeLanguageCodes[root.store.nativeLanguageIndex] ?? "") : ""

                languageCode: !root.store ? "" : (root.buildsTranslation ? nativeCode : root.store.targetLanguageCode)
                field: root.typing ? answerField : tileInput
            }
        }

        controls: [
            DesktopButton
            {
                objectName: "exercise_dont_know"

                visible: root.awaiting
                Layout.preferredWidth: AppMetrics.actionButtonWidth
                large: true
                tone: "secondary"
                text: qsTr("I don't know")
                keyHint: qsTr("Ctrl+D")

                onClicked: root.dontKnow()
            },
            DesktopButton
            {
                objectName: "exercise_continue"

                visible: root.revealed || root.awaiting
                Layout.preferredWidth: AppMetrics.actionButtonWidth
                large: true
                tone: "primary"
                text: root.revealed ? qsTr("Continue") : qsTr("Submit")
                keyHint: qsTr("Enter")
                enabled: root.revealed || (root.awaiting && (root.typing
                    ? (answerField.text + answerField.preeditText).trim().length > 0
                    : root.controller.canSubmit))

                onClicked: root.submitOrAdvance()
            }
        ]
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
        slack: AppMetrics.buttonHeight / 2

        onGapMoved: answerTiles.arrange()

        DesktopWordTile
        {
            visible: tileDrag.active
            enabled: false
            x: tileDrag.ghostX
            y: tileDrag.ghostY
            width: tileDrag.ghostWidth
            scale: 1.05
            text: tileDrag.text
        }
    }
}
