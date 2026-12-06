import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileDiscoveryScreen
{
    anchors.fill: parent

    controller: window.discovery
    store: window.store

    onWordTapped: function(word, sentence, place) { window.openLookup(word, sentence, place) }

    onEditRequested: function(card)
    {
        dictionaryAddWordDialogMobile.openForCard(window.discovery, card.id, card.targetWord, card.translation,
                                                  card.gender, card.partOfSpeech, card.box)
        window.pushScreen("dictionaryaddword")
    }

    onDone:
    {
        todayMobile.refresh()
        decksMobile.refresh()
        window.popScreen()
    }
}
