import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileOnboardingSignInScreen
{
    onContinued: AppOnboarding.next()
}
