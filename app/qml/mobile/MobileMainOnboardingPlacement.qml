import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileOnboardingPlacementScreen
{
    controller: window.placementTest
    targetLanguage: AppOnboarding.chosenLanguage
    nativeLanguage: AppOnboarding.chosenNative
    showsBack: AppOnboarding.canGoBack

    onFinished: AppOnboarding.next()
    onBackRequested: AppOnboarding.back()
}
