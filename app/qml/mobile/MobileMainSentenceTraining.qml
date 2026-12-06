import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileSentenceTrainingScreen
{
    anchors.fill: parent

    controller: window.sentenceTraining

    onDone: window.popScreen()

    onExerciseRequested: function(exercise)
    {
        if (window.sentenceTraining.start(exercise))
        {
            window.pushScreen("sentencesession")
        }
    }

    onTabSelected: function(key)
    {
        window.resetTo(key)
    }
}
