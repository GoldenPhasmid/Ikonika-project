import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileIntensiveLearningScreen
{
    controller: window.training
    store: window.store

    onDone: intensiveMobile.done()
    onEditCardRequested: function(exercise) { window.editSessionCard(exercise) }
    onLookupRequested: function(word, sentence, place) { window.openLookup(word, sentence, place) }
}
