import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileDictionaryScreen
{
    controller: window.controllers.dictionary("words")

    anchors.fill: parent

    store: window.store

    onDone: window.popScreen()

    onAddWordRequested: function(word, translation, partOfSpeech, customAdd)
    {
        dictionaryAddWordDialogMobile.openWith(word, translation, partOfSpeech, "", "", "", customAdd)
        window.pushScreen("dictionaryaddword")
    }

    onEntryOpened: function(headword, partOfSpeech, searchText)
    {
        dictionaryWordMobile.open(headword, partOfSpeech, searchText)
        window.pushScreen("dictionaryword")
    }

    onTabSelected: function(key)
    {
        window.resetTo(key)
    }
}
