import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

Rectangle
{
    readonly property alias screen: vocabularySplitScreen
    readonly property alias cardPicker: vocabularyCardPicker

    color: AppTheme.colourPanel

    ColumnLayout
    {
        anchors.fill: parent
        spacing: 0

        DesktopVocabularyScreen
        {
            id: vocabularySplitScreen

            Layout.fillWidth: true
            Layout.fillHeight: true

            cardDictionary: window.controllers.dictionary("vocabularyCard")
            controller: window.controllers.vocabulary
            store: window.store
            compact: true
            cardPicker: vocabularyCardPicker

            onAddCardRequested: window.lookUpWord("")
            onDictionaryRequested: function(word, partOfSpeech) { window.openDictionaryWord(word, partOfSpeech) }
            onRemoveCardRequested: function(cardId, word) { vocabularySplitScreen.removeCard(cardId) }
            onCardRemoved: function(cardId) { window.forgetRemovedCard(cardId) }
            onCardActionsRequested: vocabularyActions.open = true
        }

        MobileBottomTabBar
        {
            Layout.bottomMargin: parent.SafeArea.margins.bottom

            activeTab: "vocabulary"

            onTabSelected: function(key) { window.resetTo(key) }
        }
    }

    MobileSheetLoader
    {
        id: vocabularyActions

        anchors.fill: parent
        z: 10

        sourceComponent: MobileCardActionsSheet
        {
            pane: vocabularySplitScreen.pane

            onDismissed: vocabularyActions.open = false
        }
    }

    MobileSettingsPicker
    {
        id: vocabularyCardPicker

        anchors.fill: parent
        z: 10
    }
}
