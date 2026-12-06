import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

MobileReaderScreen
{
    lookupDictionary: window.controllers.dictionary("readerLookup")
    translationDictionary: window.controllers.dictionary("readerTranslation")
    contextDictionary: window.controllers.dictionary("readerContext")

    reader: window.controllers.reader
    store: window.store
    stageCount: window.store.stageCount

    anchors.fill: parent

    onAddWordRequested: function(word, translation, partOfSpeech, hint, customAdd)
    {
        dictionaryAddWordDialogMobile.openWith(word, translation, partOfSpeech, "", hint,
                                               window.controllers.reader.bookLanguage.code, customAdd)
        window.pushScreen("dictionaryaddword")
    }

    onEntryOpened: function(headword, partOfSpeech, hint)
    {
        dictionaryWordMobile.open(headword, partOfSpeech, "", hint, window.controllers.reader.bookLanguage.code)
        window.pushScreen("dictionaryword")
    }

    onTabSelected: function(key)
    {
        window.resetTo(key)
    }
}
