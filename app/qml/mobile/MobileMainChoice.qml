import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileMultipleChoiceScreen
{
    store: window.store

    Binding on controller
    {
        value: window.exerciseLauncher.activeController
        when: window.exerciseLauncher.activeController instanceof MultipleChoiceController
        restoreMode: Binding.RestoreNone
    }

    onDone:
    {
        AppReminder.syncDailyProgress()
        window.popScreen()
    }
}
