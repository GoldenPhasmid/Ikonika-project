import QtQuick

Item
{
    id: root

    required property DictionaryController controller

    readonly property alias word: entry.word
    readonly property alias partOfSpeech: entry.partOfSpeech
    property int stageCount: 1
    property bool pickingTense: false

    signal done()
    signal addWordRequested(string word, string translation, string partOfSpeech, string meaningGist)
    signal editWordRequested(string cardId, string word, string translation, int gender,
                             string partOfSpeech, int box)
    signal searchRequested()
    signal deckOpenRequested(int deckId, string word, string partOfSpeech)

    function open(headword, pos, query)
    {
        entry.open(headword, pos, true, query || "")
        root.controller.speakAutomatically(headword)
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
        showSearch: true
        showTabBar: false

        onBackRequested: root.done()
        onSearchRequested: root.searchRequested()

        DesktopDictionaryEntry
        {
            id: entry

            anchors.fill: parent

            controller: root.controller
            stageCount: root.stageCount
            pinWordActions: root.height > root.width
            mobileForms: true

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
            onDeckOpenRequested: function(deckId, word, partOfSpeech) { root.deckOpenRequested(deckId, word, partOfSpeech) }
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
