import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileWordListScreen
{
    controller: window.controllers.wordList

    anchors.fill: parent

    store: window.store

    onDone: window.popScreen()

    onWordOpened: function(headword, partOfSpeech)
    {
        dictionaryWordMobile.open(headword, partOfSpeech)
        window.pushScreen("dictionaryword")
    }

    onTabSelected: function(key)
    {
        window.resetTo(key)
    }
}
