import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

Rectangle
{
    readonly property alias words: wordsSplit

    color: AppTheme.colourPanel

    ColumnLayout
    {
        anchors.fill: parent
        spacing: 0

        DesktopWordsScreen
        {
            id: wordsSplit

            Layout.fillWidth: true
            Layout.fillHeight: true

            dictionary: window.controllers.dictionary("words")
            entryDictionary: window.controllers.dictionary("wordEntry")
            translationLookup: window.controllers.dictionary("wordsTranslation")
            contextLookup: window.controllers.dictionary("wordsContext")
            wordList: window.controllers.wordList
            store: window.store

            onAddWordRequested: function(word, translation, partOfSpeech, meaningGist, hint)
            {
                dictionaryAddWordDialogMobile.openWith(word, translation, partOfSpeech, meaningGist, hint)
                window.pushScreen("dictionaryaddword")
            }

            onDeckOpenRequested: function(deckId, word, partOfSpeech)
            {
                deckMobile.open(deckId, word)
                window.pushScreen("deck")
            }

            onEditWordRequested: function(cardId, word, translation, gender, partOfSpeech, box)
            {
                dictionaryAddWordDialogMobile.openForEdit(cardId, word, translation, gender, partOfSpeech, box,
                                                          window.controllers.dictionary("wordEntry").language)
                window.pushScreen("dictionaryaddword")
            }
        }

        MobileBottomTabBar
        {
            Layout.bottomMargin: parent.SafeArea.margins.bottom

            activeTab: "dictionary"

            onTabSelected: function(key) { window.resetTo(key) }
        }
    }
}
