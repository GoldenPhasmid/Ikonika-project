import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileCardDetailsScreen
{
    dictionary: window.controllers.dictionary("addWord")

    anchors.fill: parent

    controller: vocabularyMobile.vocabulary
    store: window.store

    onDone: window.popScreen()
    onAdded: vocabularyMobile.refresh()
    onRemoved: function(cardId) { window.forgetRemovedCard(cardId) }
    onDictionaryRequested: function(word, partOfSpeech) { window.openDictionaryWord(word, partOfSpeech) }
}
