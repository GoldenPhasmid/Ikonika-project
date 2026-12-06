import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileWrittenProductionScreen
{
    store: window.store

    Binding on controller
    {
        value: window.exerciseLauncher.activeController
        when: window.exerciseLauncher.activeController instanceof WrittenProductionController
        restoreMode: Binding.RestoreNone
    }

    onDone:
    {
        AppReminder.syncDailyProgress()
        window.popScreen()
    }

    onWordTapped: function(word, sentence, place) { window.openLookup(word, sentence, place) }
}
