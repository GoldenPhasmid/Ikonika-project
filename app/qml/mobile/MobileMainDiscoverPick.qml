import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileDiscoverPickScreen
{
    anchors.fill: parent

    controller: window.discovery

    onStartRequested: function(deckIds) { window.startDiscoveryDecks(deckIds) }
    onDone: window.popScreen()
}
