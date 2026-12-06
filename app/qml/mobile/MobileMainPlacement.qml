import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileOnboardingPlacementScreen
{
    anchors.fill: parent

    controller: window.placementTest
    targetLanguage: window.store.targetLanguageCode
    retake: window.placementRetake

    onFinished:
    {
        if (window.placementRetake)
        {
            window.popScreen()

            return
        }

        window.resetTo("today")
    }
}
