import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileOnboardingDownloadScreen
{
    store: window.store

    onDone:
    {
        AppOnboarding.finish()
        window.resetTo("today")
    }
}
