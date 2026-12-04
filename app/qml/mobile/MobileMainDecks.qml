import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileDecksScreen
{
    onDeckOpened: function(deckId)
    {
        deckMobile.open(deckId)
        window.pushScreen("deck")
    }

    onUserDeckOpened: function(deckId)
    {
        deckMobile.openUser(deckId)
        window.pushScreen("deck")
    }

    onMessageRequested: function(message) { toast.show(message) }
    onTabSelected: function(key) { window.resetTo(key) }
}
