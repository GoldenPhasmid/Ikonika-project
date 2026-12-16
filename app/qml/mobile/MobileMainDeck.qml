import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileDeckScreen
{
    controller: window.controllers.deckVocabulary
    cardDictionary: window.controllers.dictionary("deckCard")
    store: window.store
    splitLayout: window.splitLayout

    anchors.fill: parent

    onBackRequested: window.popScreen()
    onTabSelected: function(key) { window.resetTo(key) }
    onSearchRequested: window.lookUpWord("")
    onDiscoverRequested: function(deckId) { window.startDeckDiscovery(deckId) }
    onLearnRequested: function(userDeckId) { window.startDeckTraining(userDeckId) }
    onPracticeRequested: function(userDeckId) { window.openPractice(userDeckId) }
    onAddCardRequested: dictionaryAddWordDialogMobile.openInDeck()
    onDeckWordAddRequested: function(card) { dictionaryAddWordDialogMobile.openDeckWord(card) }
    onMessageRequested: function(message) { toast.show(message) }
    onDictionaryRequested: function(word, partOfSpeech) { window.openDictionaryWord(word, partOfSpeech) }

    onWordOpened: function(word, partOfSpeech)
    {
        dictionaryWordMobile.open(word, partOfSpeech)
        window.pushScreen("dictionaryword")
    }

    onEditWordRequested: function(cardId, word, translation, gender, partOfSpeech, box)
    {
        addWordDialogMobile.openForEdit(cardId, word, translation, gender, partOfSpeech, box)
        window.pushScreen("addword")
    }

    onCardRemoved: function(cardId) { window.forgetRemovedCard(cardId) }

    onDeckDeleted:
    {
        decksMobile.refresh()
        window.popScreen()
    }
}
