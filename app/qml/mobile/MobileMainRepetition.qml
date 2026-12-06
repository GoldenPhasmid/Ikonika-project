import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileRepetitionScreen
{
    controller: window.review
    store: window.store

    onDone: repetitionMobile.done()
    onEditCardRequested: function(exercise) { window.editSessionCard(exercise) }
    onLookupRequested: function(word, sentence, place) { window.openLookup(word, sentence, place) }
}
