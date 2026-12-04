import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileDictionaryWordScreen
{
    controller: window.controllers.dictionary("wordEntry")

    anchors.fill: parent

    stageCount: window.store.stageCount
    onDone: window.popScreen()

    onAddWordRequested: function(word, translation, partOfSpeech, meaningGist)
    {
        dictionaryAddWordDialogMobile.openWith(word, translation, partOfSpeech, meaningGist, dictionaryWordMobile.sourceHint,
                                               dictionaryWordMobile.sourceLanguage)
        window.pushScreen("dictionaryaddword")
    }

    onEditWordRequested: function(cardId, word, translation, gender, partOfSpeech, box)
    {
        dictionaryAddWordDialogMobile.openForEdit(
            cardId, word, translation, gender, partOfSpeech, box, dictionaryWordMobile.sourceLanguage)
        window.pushScreen("dictionaryaddword")
    }

    onSearchRequested: window.lookUpWord("")

    onDeckOpenRequested: function(deckId, word, partOfSpeech)
    {
        deckMobile.open(deckId, word)
        window.pushScreen("deck")
    }

    onWordTrainingRequested: function(kind, headword, tense) { window.startWordTraining(kind, headword, tense) }
}
