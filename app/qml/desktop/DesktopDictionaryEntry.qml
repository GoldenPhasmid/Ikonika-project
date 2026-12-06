import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQml.Models
import "../Decks.js" as Decks

Item
{
    id: root

    required property DictionaryController controller

    property string word: ""
    property string searchText: ""
    property string partOfSpeech: ""
    property bool showAdd: true
    property bool showWordActions: true
    property bool mobileForms: false
    property bool shellHeader: false
    property string emptyText: ""
    property int stageCount: 1

    property alias actions: actionRow.data

    signal addWordRequested(string word, string translation, string partOfSpeech, string meaningGist)
    signal editWordRequested(string cardId, string word, string translation, int gender,
                             string partOfSpeech, int box)
    signal wordClicked(string word)
    signal tensePickRequested()
    signal wordTrainingRequested(string kind, string headword, string tense)
    signal deckOpenRequested(int deckId, string word, string partOfSpeech)

    readonly property var entry: root.controller.entry.headword ? root.controller.entry : null
    readonly property string headword: root.entry ? root.entry.headword : root.word

    readonly property var addedTranslation: root.controller.allTranslations.find(Translation => Translation.learnedStage >= 0) || null

    readonly property string shownPartOfSpeech: root.entry ? root.entry.partOfSpeech : root.partOfSpeech
    readonly property var meanings: root.entry ? (root.entry.meanings || []) : []
    readonly property bool hasMeanings: root.meanings.length > 0

    readonly property var markKeys: ["learnedStage", "completed", "stage", "cardId", "cardTranslation", "cardGender",
                                     "cardPartOfSpeech"]

    function withoutMarks(row)
    {
        const shape = Object.assign({}, row)

        for (const key of root.markKeys)
        {
            delete shape[key]
        }

        return shape
    }

    function marked(shape, row)
    {
        const result = Object.assign({}, shape)

        if (!row)
        {
            return result
        }

        for (const key of root.markKeys)
        {
            if (row[key] !== undefined)
            {
                result[key] = row[key]
            }
        }

        return result
    }

    StableValue { id: meaningRows; source: root.meanings.map(Meaning => root.withoutMarks(Meaning)) }
    StableValue { id: otherTranslationRows; source: root.otherTranslations.map(Translation => root.withoutMarks(Translation)) }
    StableValue { id: readingRows; source: root.controller.readings.map(Reading => root.withoutMarks(Reading)) }
    StableValue { id: formRowValues; source: root.formRows }
    StableValue { id: senseRows; source: root.entry ? root.entry.senses : [] }
    StableValue { id: exampleRows; source: root.entry ? root.entry.examples : [] }
    StableValue { id: formsValue; source: root.entry ? root.entry.forms : ({ kind: "none" }) }
    StableValue { id: deckChipValues; source: root.deckChips }

    readonly property var formRows: !root.entry ? []
        : (root.entry.forms.matchedForms || []).length > 0 ? root.entry.forms.matchedForms
        : (root.entry.forms.matchedText || "").length > 0
            ? [{ form: root.entry.forms.matchedText, query: "", readings: root.entry.forms.matchedReadings || [],
                 cues: [], imperative: false }]
        : []
    readonly property var tenseChoices: conjugation.tenseChoices

    function chooseTense(key)
    {
        conjugation.chosenKey = key
    }

    readonly property color formTint: AppTheme.verbGroupColours[root.entry ? root.entry.verbGroup : ""]
        ?? AppTheme.colourAccent

    readonly property var deckChips: (root.entry ? root.entry.decks || [] : []).map(Name =>
    {
        const deck = DecksController.decks.find(Deck => Deck.name === Name)

        return deck
            ? { id: deck.id, name: deck.name, icon: deck.icon,
                tint: Decks.tint(Decks.categories(DecksController.decks), deck.category, AppTheme.coverColours) }
            : null
    }).filter(Chip => Chip !== null)

    function lowerFirst(text)
    {
        if (text.length === 0 || text === "I" || text.startsWith("I ") || text.startsWith("I'"))
        {
            return text
        }

        return text.charAt(0).toLowerCase() + text.slice(1)
    }

    function formTenses(row)
    {
        const readings = row.readings || []
        const lead = readings.length > 0 ? readings[0].split(" ")[0] + " " : ""

        return readings.map((Reading, Index) => Index > 0 && lead.length > 1 && Reading.startsWith(lead)
            ? Reading.slice(lead.length) : Reading).join(", ")
    }

    function formPronouns(row)
    {
        const cues = row.cues || []
        const showsCues = row.imperative ? cues.length > 0 : cues.length > 1

        return showsCues ? cues.join(", ") : ""
    }

    function formTranslation(row)
    {
        const translated = row.query ? root.controller.formTranslations[row.query] || "" : ""

        return root.lowerFirst(translated)
    }

    readonly property var meaningTranslationKeys: root.meanings.reduce(
        (Keys, Meaning) => Keys.concat(Meaning.translations.map(Text => Text.trim().toLowerCase())), [])

    readonly property var otherTranslations: root.hasMeanings
        ? root.controller.allTranslations.filter(Translation =>
            root.meaningTranslationKeys.indexOf(Translation.text.trim().toLowerCase()) < 0)
        : root.controller.allTranslations

    function findTranslationRow(text)
    {
        const wanted = text.trim().toLowerCase()

        return root.controller.allTranslations.find(Translation => Translation.text.trim().toLowerCase() === wanted)
            || ({ text: text, relative: 0, hasProbability: false, learnedStage: -1, cardId: "" })
    }

    function pickTranslation(translation, meaningGist)
    {
        if (translation.learnedStage >= 0 && translation.cardId.length > 0)
        {
            root.editWordRequested(translation.cardId, root.headword, translation.text, translation.cardGender,
                                   translation.cardPartOfSpeech, translation.learnedStage)

            return
        }

        root.addWordRequested(root.headword, translation.text, root.shownPartOfSpeech, meaningGist)
    }

    function open(headword, pos, record, query)
    {
        root.searchText = query || headword
        root.word = headword
        root.partOfSpeech = pos || ""

        root.controller.openEntry(headword, root.partOfSpeech, root.searchText)

        if (record)
        {
            root.controller.recordSearch()
        }

        page.contentY = 0
    }

    function clear()
    {
        root.word = ""
        root.partOfSpeech = ""
        root.controller.openEntry("", "")
    }

    function refresh()
    {
        if (root.word.length > 0)
        {
            root.controller.openEntry(root.word, root.partOfSpeech, root.searchText)
        }
    }

    function selectPartOfSpeech(pos)
    {
        if (pos === root.entry.partOfSpeech)
        {
            return
        }

        root.partOfSpeech = pos
        root.controller.openEntry(root.word, pos, root.searchText)
    }

    function editCard(card)
    {
        root.editWordRequested(card.cardId, card.word, card.translation, card.gender, card.partOfSpeech, card.stage)
    }

    function addWord()
    {
        root.addWordRequested(root.headword, "", root.shownPartOfSpeech, "")
    }

    function editCards()
    {
        if (root.controller.cards.length === 1)
        {
            root.editCard(root.controller.cards[0])

            return
        }

        cardMenu.open()
    }

    function searchWeb()
    {
        root.controller.openWebSearch(root.headword)
    }

    function speak()
    {
        if (root.headword.length > 0)
        {
            root.controller.speak(root.entry ? root.entry.displayHeadword : root.headword)
        }
    }

    Shortcut
    {
        sequence: "Ctrl+Space"
        enabled: root.visible && root.headword.length > 0
        context: Qt.WindowShortcut

        onActivated: entryHeader.speak()
    }

    Connections
    {
        target: root.controller

        function onEntryChanged()
        {
            const forms = root.controller.entry.forms ? root.controller.entry.forms.matchedForms || [] : []

            root.controller.translateForms(forms.map(Form => Form.query))
        }
    }

    DesktopLabel
    {
        anchors.centerIn: parent
        width: Math.min(parent.width - AppMetrics.contentPadding * 2, AppMetrics.contentWidthNarrow)
        visible: root.word.length === 0
        text: root.emptyText
        font.pixelSize: AppMetrics.fontLabel
        color: AppTheme.colourMuted
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }

    DesktopPage
    {
        id: page
        objectName: "dictionary_entry_page"

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        visible: root.word.length > 0
        maximumWidth: AppMetrics.contentWidthNarrow
        spacing: AppMetrics.gapLarge + AppMetrics.gapSmall

        ColumnLayout
        {
            Layout.fillWidth: true
            spacing: AppMetrics.gapSmall

            DesktopEntryHeader
            {
                id: entryHeader

                headword: root.entry ? root.entry.displayHeadword : root.headword
                gender: root.entry ? root.entry.headwordGender : -1
                verbGroup: root.entry ? root.entry.verbGroup || "" : ""
                verbGroupLabel: root.entry ? root.entry.verbGroupLabel || "" : ""
                meta: root.entry ? root.entry.gender : ""
                phonetic: root.entry ? root.entry.phonetic : ""
                frequencyBucket: root.entry ? root.entry.frequencyBucket : ""
                cefrLevel: root.entry ? root.entry.cefrLevel : ""
                decks: deckChipValues.value
                speakShown: !root.shellHeader
                webSearchShown: !root.shellHeader

                onSpeakRequested: root.speak()
                onDeckOpenRequested: function(deckId) { root.deckOpenRequested(deckId, root.headword, root.shownPartOfSpeech) }
                onWebSearchRequested: root.searchWeb()

                toolItems: DesktopProgressRing
                {
                    Layout.rightMargin: (AppMetrics.iconTapSize - AppMetrics.progressRingSize) / 2
                    visible: root.shellHeader && root.addedTranslation !== null
                    stage: root.addedTranslation ? root.addedTranslation.learnedStage : -1
                    stageCount: root.stageCount
                    completed: root.addedTranslation ? !!root.addedTranslation.completed : false
                }

                actions: [
                    RowLayout
                    {
                        id: actionRow

                        Layout.fillWidth: false
                        visible: actionRow.children.length > 0
                        spacing: AppMetrics.gapSmall
                    },
                    Item
                    {
                        id: inlineActions

                        Layout.fillWidth: entryHeader.stacked
                        visible: root.showAdd && root.showWordActions
                        implicitWidth: wordActions.implicitWidth
                        implicitHeight: wordActions.implicitHeight
                    }
                ]

                status: [
                    DesktopIcon
                    {
                        visible: root.showAdd && root.addedTranslation !== null
                        name: "check"
                        width: AppMetrics.iconSizeSmall
                        height: AppMetrics.iconSizeSmall
                        color: AppTheme.colourCorrect
                    },
                    DesktopLabel
                    {
                        visible: root.showAdd && root.addedTranslation !== null
                        Layout.rightMargin: AppMetrics.gapSmall
                        text: qsTr("Added")
                        font.pixelSize: AppMetrics.fontSmall
                        color: AppTheme.colourCorrect
                    }
                ]
            }

            Flow
            {
                id: formFlow

                objectName: "entry_matched_forms"

                Layout.fillWidth: true
                Layout.topMargin: AppMetrics.gapSmall
                visible: root.formRows.length > 0
                spacing: AppMetrics.gapSmall

                Repeater
                {
                    model: formRowValues.value

                    delegate: Rectangle
                    {
                        id: formChip

                        required property var modelData
                        required property int index

                        readonly property string translation: root.formTranslation(modelData)

                        objectName: "entry_form_" + index

                        width: Math.min(chipContent.implicitWidth + AppMetrics.gapCompact * 2, formFlow.width)
                        height: chipContent.implicitHeight + AppMetrics.gapSmall * 2
                        radius: AppMetrics.radiusMedium
                        color: chipArea.containsMouse ? AppTheme.colourHover : AppTheme.colourWell
                        border.width: AppMetrics.borderWidth
                        border.color: chipArea.containsMouse ? AppTheme.colourOutline : AppTheme.colourBorder

                        Accessible.role: Accessible.Button
                        Accessible.name: formChip.modelData.form

                        MouseArea
                        {
                            id: chipArea

                            z: 1
                            anchors.fill: parent
                            hoverEnabled: !AppMetrics.touchInput
                            cursorShape: Qt.PointingHandCursor

                            onClicked: root.controller.speak(formChip.modelData.form)
                        }

                        ColumnLayout
                        {
                            id: chipContent

                            anchors.fill: parent
                            anchors.leftMargin: AppMetrics.gapCompact
                            anchors.rightMargin: AppMetrics.gapCompact
                            anchors.topMargin: AppMetrics.gapSmall
                            anchors.bottomMargin: AppMetrics.gapSmall
                            spacing: 0

                            RowLayout
                            {
                                Layout.fillWidth: true
                                spacing: AppMetrics.gapSmall

                                Text
                                {
                                    text: root.lowerFirst(formChip.modelData.form)
                                    textFormat: Text.PlainText
                                    color: root.formTint
                                    font.family: AppMetrics.fontFamily
                                    font.pixelSize: AppMetrics.fontSubtitle
                                    font.weight: Font.DemiBold
                                }

                                Text
                                {
                                    Layout.fillWidth: true
                                    visible: formChip.translation.length > 0
                                    text: "- " + formChip.translation
                                    textFormat: Text.PlainText
                                    color: AppTheme.colourText
                                    font.family: AppMetrics.fontFamily
                                    font.pixelSize: AppMetrics.fontSubtitle
                                    elide: Text.ElideRight

                                    Accessible.name: formChip.translation
                                }
                            }

                            RowLayout
                            {
                                Layout.fillWidth: true
                                spacing: AppMetrics.gapSmall

                                DesktopLabel
                                {
                                    visible: text.length > 0
                                    text: root.formTenses(formChip.modelData)
                                    font.pixelSize: AppMetrics.fontSmall
                                    font.weight: Font.Medium
                                    color: root.formTint
                                }

                                Rectangle
                                {
                                    visible: pronouns.visible
                                    Layout.preferredHeight: pronouns.implicitHeight * 0.7
                                    implicitWidth: AppMetrics.borderWidth
                                    color: AppTheme.faded(root.formTint, AppTheme.alphaMedium)
                                }

                                DesktopLabel
                                {
                                    id: pronouns

                                    Layout.fillWidth: true
                                    visible: text.length > 0
                                    text: root.formPronouns(formChip.modelData)
                                    font.pixelSize: AppMetrics.fontSmall
                                    color: AppTheme.colourMuted
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }

            DesktopLabel
            {
                Layout.fillWidth: true
                visible: root.entry === null || !root.entry.inDictionary
                text: qsTr("No dictionary entry for this word.")
                color: AppTheme.colourMuted
            }
        }

        Item
        {
            Layout.fillWidth: true
            implicitHeight: tabRow.implicitHeight
            visible: root.controller.readings.length > 0

            Accessible.role: Accessible.PageTabList
            Accessible.name: qsTr("Parts of speech")

            Rectangle
            {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: AppMetrics.borderWidth
                color: AppTheme.colourBorder
            }

            Row
            {
                id: tabRow

                spacing: AppMetrics.gapLarge

                Repeater
                {
                    model: readingRows.value

                    delegate: DesktopTab
                    {
                        id: readingTab

                        required property var modelData
                        required property int index

                        readonly property var reading: root.marked(modelData, root.controller.readings[index])

                        text: modelData.label
                        selected: root.entry !== null && modelData.partOfSpeech === root.entry.partOfSpeech
                        stage: readingTab.reading.stage
                        completed: readingTab.reading.completed

                        onClicked: root.selectPartOfSpeech(modelData.partOfSpeech)
                    }
                }
            }
        }

        ColumnLayout
        {
            Layout.fillWidth: true
            spacing: AppMetrics.gapCompact
            visible: root.hasMeanings

            DesktopSectionLabel { text: qsTr("Meanings") }

            Repeater
            {
                model: meaningRows.value

                delegate: DesktopDictionaryMeaning
                {
                    id: meaningCard

                    required property var modelData
                    required property int index

                    objectName: "dictionary_meaning_" + index

                    meaning: root.marked(modelData, root.meanings[index])
                    number: index + 1
                    stageCount: root.stageCount
                    showActions: root.showWordActions
                    collapsible: root.meanings.length >= 3
                    expanded: !collapsible || index === 0
                    columns: page.columnWidth >= AppMetrics.twoColumnMinimumWidth ? 3 : 2
                    translations: modelData.translations.map(Text => root.findTranslationRow(Text))

                    onAddRequested: root.addWordRequested(root.headword, modelData.translations[0] || "",
                                                          root.shownPartOfSpeech, modelData.gist)
                    onEditRequested: root.editWordRequested(meaningCard.meaning.cardId, root.headword,
                                                            meaningCard.meaning.cardTranslation,
                                                            meaningCard.meaning.cardGender, root.shownPartOfSpeech,
                                                            meaningCard.meaning.learnedStage)
                    onTranslationPicked: function(translation) { root.pickTranslation(translation, modelData.gist) }
                    onWordClicked: function(word) { root.wordClicked(word) }
                }
            }
        }

        ColumnLayout
        {
            Layout.fillWidth: true
            spacing: AppMetrics.gapCompact
            visible: root.otherTranslations.length > 0

            DesktopSectionLabel { text: root.hasMeanings ? qsTr("Other translations") : qsTr("Translations") }

            Flow
            {
                id: otherTranslationFlow

                readonly property int columns: page.columnWidth >= AppMetrics.twoColumnMinimumWidth ? 2 : 1
                readonly property real cellWidth: Math.floor((otherTranslationFlow.width
                                                              - (otherTranslationFlow.columns - 1) * otherTranslationFlow.spacing)
                                                             / otherTranslationFlow.columns)

                Layout.fillWidth: true
                spacing: AppMetrics.gapSmall

                Repeater
                {
                    model: otherTranslationRows.value

                    delegate: DesktopTranslationChip
                    {
                        id: otherChip

                        required property var modelData
                        required property int index

                        readonly property var translation: root.marked(modelData, root.otherTranslations[index])

                        width: implicitWidth > otherTranslationFlow.cellWidth ? otherTranslationFlow.width : otherTranslationFlow.cellWidth
                        text: modelData.text
                        relative: modelData.relative
                        hasProbability: modelData.hasProbability
                        learnedStage: otherChip.translation.learnedStage

                        onClicked: root.pickTranslation(otherChip.translation, "")
                    }
                }
            }
        }

        ColumnLayout
        {
            Layout.fillWidth: true
            spacing: AppMetrics.gapCompact
            visible: !root.hasMeanings && root.entry !== null && root.entry.senses.length > 0

            DesktopSectionLabel { text: qsTr("Meanings") }

            Repeater
            {
                model: senseRows.value

                delegate: RowLayout
                {
                    id: sense

                    required property var modelData
                    required property int index

                    Layout.fillWidth: true
                    spacing: AppMetrics.gapCompact

                    DesktopLabel
                    {
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: AppMetrics.listMarkerWidth
                        text: sense.index + 1
                        font.pixelSize: AppMetrics.dictionaryFontBody
                        font.weight: Font.Bold
                        color: AppTheme.colourMuted
                    }

                    ColumnLayout
                    {
                        Layout.fillWidth: true
                        spacing: AppMetrics.gapTight

                        DesktopLabel
                        {
                            Layout.fillWidth: true
                            textFormat: Text.RichText
                            text: (sense.modelData.gender.length > 0 ? "<b>" + sense.modelData.gender + ".</b> " : "")
                                + sense.modelData.text
                            font.pixelSize: AppMetrics.dictionaryFontBody
                            wrapMode: Text.WordWrap
                        }

                        DesktopLabel
                        {
                            Layout.fillWidth: true
                            visible: sense.modelData.translations.length > 0
                            text: sense.modelData.translations.join(", ")
                            font.pixelSize: AppMetrics.fontBody
                            color: AppTheme.colourMuted
                            wrapMode: Text.WordWrap
                        }
                    }
                }
            }
        }

        DesktopDictionaryForms
        {
            id: conjugation
            mobileLayout: root.mobileForms
            conjugationUrl: root.entry ? root.entry.conjugationUrl || "" : ""
            synonymsUrl: root.entry && root.entry.forms.language && root.entry.headword
                ? "https://synonyms.reverso.net/synonyme/" + encodeURIComponent(root.entry.forms.language)
                    + "/" + encodeURIComponent(root.entry.headword)
                : ""
            forms: formsValue.value

            onFormSpeakRequested: function(form) { root.controller.speak(form) }
            onTensePickRequested: root.tensePickRequested()
            onTrainRequested: function(kind, headword, tense) { root.wordTrainingRequested(kind, headword, tense) }
        }

        ColumnLayout
        {
            Layout.fillWidth: true
            spacing: AppMetrics.gapCompact
            visible: root.entry !== null && root.entry.examples.length > 0

            DesktopSectionLabel { text: qsTr("Examples") }

            GridLayout
            {
                Layout.fillWidth: true
                columns: page.columnWidth >= AppMetrics.twoColumnMinimumWidth ? 2 : 1
                uniformCellWidths: true
                columnSpacing: AppMetrics.gapLarge
                rowSpacing: AppMetrics.gapCompact

                Repeater
                {
                    model: exampleRows.value

                    delegate: Item
                    {
                        id: example

                        required property var modelData

                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        implicitHeight: exampleColumn.implicitHeight

                        Rectangle
                        {
                            width: AppMetrics.focusRingWidth
                            height: parent.height
                            radius: width / 2
                            color: AppTheme.colourBorder
                        }

                        ColumnLayout
                        {
                            id: exampleColumn

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: AppMetrics.gapMedium
                            spacing: AppMetrics.gapTight

                            DesktopSentenceText
                            {
                                sentence: example.modelData.text
                                maximumSize: AppMetrics.dictionaryFontBody
                                font.weight: Font.Normal
                                horizontalAlignment: Text.AlignLeft
                                verticalAlignment: Text.AlignTop

                                onWordClicked: function(word) { root.wordClicked(word) }
                            }

                            DesktopLabel
                            {
                                Layout.fillWidth: true
                                visible: text.length > 0
                                text: example.modelData.translation
                                font.italic: true
                                color: AppTheme.colourSubtle
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }
            }
        }
    }

    RowLayout
    {
        id: wordActions

        readonly property bool stretch: entryHeader.stacked

        parent: inlineActions
        anchors.fill: parent
        spacing: AppMetrics.gapSmall

        DesktopButton
        {
            id: editButton

            objectName: "entry_edit"
            Layout.fillWidth: wordActions.stretch
            Layout.preferredWidth: wordActions.stretch ? 1 : -1
            visible: root.controller.cards.length > 0
            iconName: "edit"
            text: qsTr("Edit")

            onClicked: root.editCards()

            DesktopMenu
            {
                id: cardMenu

                y: editButton.height

                Instantiator
                {
                    model: root.controller.cards

                    delegate: DesktopMenuItem
                    {
                        required property var modelData

                        text: modelData.translation
                        stage: modelData.stage
                        completed: modelData.completed

                        onTriggered: root.editCard(modelData)
                    }

                    onObjectAdded: function(index, object) { cardMenu.insertItem(index, object) }
                    onObjectRemoved: function(index, object) { cardMenu.removeItem(object) }
                }
            }
        }

        DesktopButton
        {
            Layout.fillWidth: wordActions.stretch
            Layout.preferredWidth: wordActions.stretch ? 1 : -1
            tone: root.addedTranslation ? "secondary" : "primary"
            iconName: "plus"
            text: qsTr("Add word")

            onClicked: root.addWord()
        }
    }
}
