import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileSentenceSessionScreen
{
    explainLookup: window.controllers.dictionary("sentenceExplain")
    store: window.store
    controller: window.sentenceTraining

    onDone: window.popScreen()
    onLookupRequested: function(word, sentence, place) { window.openLookup(word, sentence, place) }
}
