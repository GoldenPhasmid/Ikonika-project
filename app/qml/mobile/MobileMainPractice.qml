import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobilePracticeScreen
{
    id: practiceScreen

    anchors.fill: parent

    vocabulary: practiceScreen.userDeckId.length > 0 && deckMobile.item ? deckMobile.item.vocabulary : vocabularyMobile.vocabulary
    daily: window.daily
    intensive: intensiveMobile

    onDone: window.popScreen()
    onFormsTrainingRequested: function(training) { window.startFormsTraining(training) }

    onExerciseRequested: function(exercise, reverse, cardCount, repetitionCount, filterKeys)
    {
        window.startExercise(exercise, reverse, cardCount, repetitionCount, filterKeys, practiceScreen.userDeckId)
    }

    onTabSelected: function(key)
    {
        window.resetTo(key)
    }
}
