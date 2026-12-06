import QtQuick
import QtQuick.Layouts

Item
{
    id: root

    required property DictionaryController controller

    readonly property alias word: entry.word
    readonly property alias partOfSpeech: entry.partOfSpeech
    property int stageCount: 1
    property bool pickingTense: false
    property bool pickingCard: false

    signal done()
    signal addWordRequested(string word, string translation, string partOfSpeech, string meaningGist)
    signal editWordRequested(string cardId, string word, string translation, int gender,
                             string partOfSpeech, int box)
    signal deckOpenRequested(int deckId, string word, string partOfSpeech)
    signal wordTrainingRequested(string kind, string headword, string tense)

    function open(headword, pos, query)
    {
        entry.open(headword, pos, true, query || "")
        root.controller.speakAutomatically(headword)
    }

    function editCards()
    {
        if (root.controller.cards.length === 1)
        {
            entry.editCard(root.controller.cards[0])

            return
        }

        root.pickingCard = true
    }

    function refreshLearnedMarks()
    {
        entry.refresh()
    }

    MobileShell
    {
        id: shell

        anchors.fill: parent

        activeTab: "dictionary"
        headerTitle: ""
        showBack: true
        showTabBar: false

        onBackRequested: root.done()

        headerStatus: RowLayout
        {
            Layout.fillWidth: false
            visible: entry.word.length > 0
            spacing: 0

            DesktopSpeakButton
            {
                objectName: "entry_speak"
                text: qsTr("Pronounce")

                onSpeakRequested: entry.speak()
            }

            MobileIconButton
            {
                objectName: "entry_web"
                iconName: "external_link"
                text: qsTr("Search the web")

                onClicked: entry.searchWeb()
            }

            MobileIconButton
            {
                objectName: "entry_edit"

                visible: entry.word.length > 0 && root.controller.cards.length > 0
                iconName: "edit"
                text: qsTr("Edit")

                onClicked: root.editCards()
            }

            MobileIconButton
            {
                objectName: "entry_add"

                visible: entry.word.length > 0
                iconName: "plus"
                text: qsTr("Add word")

                onClicked: entry.addWord()
            }
        }

        DesktopDictionaryEntry
        {
            id: entry

            anchors.fill: parent

            controller: root.controller
            stageCount: root.stageCount
            showWordActions: false
            mobileForms: true
            shellHeader: true

            onAddWordRequested: function(word, translation, partOfSpeech, meaningGist)
            {
                root.addWordRequested(word, translation, partOfSpeech, meaningGist)
            }

            onEditWordRequested: function(cardId, word, translation, gender, partOfSpeech, box)
            {
                root.editWordRequested(cardId, word, translation, gender, partOfSpeech, box)
            }

            onWordClicked: function(word) { root.open(word, "", "") }
            onTensePickRequested: root.pickingTense = true
            onWordTrainingRequested: function(kind, headword, tense) { root.wordTrainingRequested(kind, headword, tense) }
            onDeckOpenRequested: function(deckId, word, partOfSpeech) { root.deckOpenRequested(deckId, word, partOfSpeech) }
        }
    }

    MobileSheetLoader
    {
        anchors.fill: parent
        z: 70
        open: root.pickingCard

        sourceComponent: MobileWordCardsSheet
        {
            heading: entry.word
            cards: root.controller.cards
            stageCount: root.stageCount

            onDismissed: root.pickingCard = false

            onChosen: function(card)
            {
                root.pickingCard = false
                entry.editCard(card)
            }
        }
    }

    MobileSheetLoader
    {
        anchors.fill: parent
        z: 70
        open: root.pickingTense

        sourceComponent: MobileTenseSheet
        {
            tenses: entry.tenseChoices

            onDismissed: root.pickingTense = false

            onChosen: function(tense)
            {
                root.pickingTense = false
                entry.chooseTense(tense)
            }
        }
    }
}
