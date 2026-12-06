import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileCardDetailsScreen
{
    id: addWordDialog

    dictionary: window.controllers.dictionary("dictionaryAddWord")

    anchors.fill: parent

    store: window.store
    controller: vocabularyMobile.vocabulary

    onDone: window.popScreen()
    onRemoved: function(cardId) { window.forgetRemovedCard(cardId) }
    onDictionaryRequested: function(word, partOfSpeech) { window.openDictionaryWord(word, partOfSpeech) }

    onAdded:
    {
        if (addWordDialog.controller !== vocabularyMobile.vocabulary)
        {
            vocabularyMobile.refresh()
        }

        deckMobile.refresh()
        dictionaryMobile.refreshLearnedMarks()
        dictionaryWordMobile.refreshLearnedMarks()
    }
}
