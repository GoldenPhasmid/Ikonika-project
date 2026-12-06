import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileTriageScreen
{
    id: triageScreen

    controller: window.triage

    anchors.fill: parent

    store: window.store

    onDone: window.popScreen()
    onWordTapped: function(word, sentence, place) { window.openLookup(word, sentence, place) }

    onCompleted:
    {
        todayMobile.refresh()

        if (triageScreen.controller.deckMode)
        {
            deckMobile.refresh()
            decksMobile.refresh()
            window.popScreen()

            return
        }

        window.startCollectedTraining()
    }
}
