import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileSettingsScreen
{
    anchors.fill: parent

    store: window.store
    triageController: window.triage
    progressController: window.controllers.progress

    onDone: window.popScreen()

    onTabSelected: function(key)
    {
        window.resetTo(key)
    }

    onPlacementRequested:
    {
        window.placementRetake = true
        window.pushScreen("placement")
    }
}
