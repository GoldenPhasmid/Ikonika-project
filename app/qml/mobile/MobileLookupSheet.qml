import QtQuick
import QtQuick.Layouts
import "../ReaderTranslationMatches.js" as Matches
import "../MissingDictionary.js" as MissingDictionary

MobileBottomSheet
{
    id: root

    required property DictionaryController lookup
    required property int stageCount

    property bool shown: false
    property bool pending: false
    property bool focusWanted: false
    property bool readerMode: false

    readonly property string term: (lookupField.text + lookupField.preeditText).trim()
    readonly property DictionaryController dictionary: root.lookup
    readonly property bool hasFormTranslation: AppMachineTranslation.enabled
        && root.dictionary.results.length > 0 && root.dictionary.formTerm.length > 0
    readonly property bool singleWord: root.term.length > 0 && root.term.indexOf(" ") < 0

    property string sourceSentence: ""
    property bool readAloudOffered: false
    property var store: null

    readonly property var missingLanguage: root.readerMode && root.store !== null
        ? MissingDictionary.entryFor(AppCatalog.languages, root.lookup.language) : null

    onMissingLanguageChanged:
    {
        if (root.missingLanguage !== null || !root.shown || root.term.length === 0)
        {
            return
        }

        console.info("Reader lookup searches again now that", root.lookup.language, "has a dictionary")
        root.lookup.search(root.term)
    }

    readonly property var match: Matches.findMatches(root.lookup.results)[0] ?? null
    readonly property int words: Matches.wordCount(root.term)

    signal addWordRequested(string word, string translation, string partOfSpeech, string hint, bool customAdd)
    signal knownMarkChanged()
    signal entryOpened(string headword, string partOfSpeech, string hint)
    signal readAloudRequested()

    function openFor(word, focusField, sentence)
    {
        root.sourceSentence = sentence || ""
        root.focusWanted = focusField
        root.pending = true

        lookupField.text = word
        if (!focusField)
        {
            lookupField.cursorPosition = 0
        }
        root.lookup.search(word)
    }

    function close()
    {
        root.pending = false
        lookupField.focus = false
        root.shown = false
    }

    function addShownWord()
    {
        const match = root.match
        const typed = root.term

        root.close()

        if (match !== null)
        {
            root.addWordRequested(match.word, (match.translation || "").split(", ")[0] || "", match.partOfSpeech || "",
                                  root.sourceSentence, false)

            return
        }

        root.addWordRequested(typed, root.lookup.machineTranslation, root.words > 1 ? "phrase" : "",
                              root.sourceSentence.trim() === typed ? "" : root.sourceSentence, true)
    }

    function reveal()
    {
        root.pending = false
        root.shown = true
        grace.restart()

        if (root.focusWanted)
        {
            lookupField.forceActiveFocus()
        }
    }

    z: 50
    visible: root.shown

    heading: root.readerMode ? "" : qsTr("Dictionary")
    showClose: !root.readerMode
    bottomInset: root.SafeArea.margins.bottom
    enabled: !grace.running

    onDismissed: root.close()

    Connections
    {
        target: root.lookup

        function onResultsChanged() { if (root.pending) root.reveal() }
    }

    Timer
    {
        id: grace

        interval: Qt.styleHints.mouseDoubleClickInterval
    }

    Component
    {
        id: machineTranslationResult

        MobileMachineTranslation
        {
            lookup: root.dictionary
            term: root.term

            onAddRequested: function(word, translation)
            {
                root.close()
                root.addWordRequested(word, translation, "", root.sourceSentence, true)
            }
        }
    }

    Component
    {
        id: machineTranslationHeader

        Item
        {
            width: ListView.view.width
            height: translationLoader.height + AppMetrics.gapCompact

            Loader
            {
                id: translationLoader

                width: parent.width
                sourceComponent: machineTranslationResult
            }
        }
    }

    ReaderKnownMark
    {
        id: knownMark

        lookup: root.lookup
        offered: root.readerMode && root.shown
        match: root.match
        plainWord: root.readerMode && root.shown && root.match === null && root.singleWord
                   ? root.term.toLowerCase() : ""

        onMarkChanged: root.knownMarkChanged()
    }

    footer: [
        MobileWideButton
        {
            objectName: "lookup_add_own"

            Layout.fillWidth: true
            visible: !root.readerMode && root.term.length > 0
            filled: false
            label: qsTr("Add a custom word")

            onClicked:
            {
                const typed = root.term
                console.info("Learner adds", typed, "as a custom word from the lookup sheet")
                root.close()
                root.addWordRequested(typed, "", "", root.sourceSentence, true)
            }
        },

        MobileReaderLookupActions
        {
            Layout.fillWidth: true
            Layout.preferredHeight: AppMetrics.buttonHeightLarge
            large: true
            visible: root.readerMode && root.term.length > 0 && !root.lookup.translating

            match: root.match
            brief: root.words > 0 && root.words <= AppMetrics.readerLookupWordLimit
            translated: root.lookup.machineTranslation.length > 0
            readAloudOffered: root.readAloudOffered
            knowable: knownMark.knowable
            known: knownMark.known

            onListenRequested: root.lookup.speak(root.match !== null ? root.match.word : root.term)
            onReadAloudRequested: root.readAloudRequested()
            onCopyRequested: root.lookup.copyToClipboard(root.lookup.machineTranslation)
            onDictionaryRequested:
            {
                const word = root.match.word
                root.close()
                root.entryOpened(word, "", root.sourceSentence)
            }
            onAddRequested: root.addShownWord()
            onKnownToggled: knownMark.toggle()
        }
    ]

    MobileSearchField
    {
        id: lookupField

        onTextChanged: root.lookup.search((lookupField.text + lookupField.preeditText).trim())
        onPreeditTextChanged: root.lookup.search((lookupField.text + lookupField.preeditText).trim())
    }

    Item
    {
        readonly property real rowHeight: 56
        readonly property int matchCount: root.lookup.results.length
        readonly property real matchListHeight: root.readerMode
            ? Math.min(rowHeight * 3.2 + AppMetrics.gapCompact * 3,
                       rowHeight * matchCount + AppMetrics.gapCompact * Math.max(0, matchCount - 1) + matches.headerHeight)
            : rowHeight * 2 + AppMetrics.gapCompact
        readonly property real resultsHeight: matchCount > 0 ? matchListHeight
            : root.readerMode ? emptyResults.implicitHeight : Math.max(matchListHeight, emptyResults.implicitHeight)

        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(resultsHeight,
            Math.max(0, root.maximumBodyHeight - lookupField.Layout.preferredHeight - AppMetrics.gapWide))

        Loader
        {
            id: formTranslation

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top

            active: !root.readerMode && root.hasFormTranslation
            visible: active
            sourceComponent: machineTranslationResult
        }

        MobileWordCardList
        {
            id: matches

            anchors.fill: parent
            anchors.topMargin: formTranslation.visible ? formTranslation.height + AppMetrics.gapSmall : 0
            visible: root.lookup.results.length > 0

            model: root.lookup.results
            maxStage: root.stageCount
            header: root.readerMode && root.hasFormTranslation ? machineTranslationHeader : null

            showAddAction: true
            showEditAction: false
            showDeleteAction: false

            onWordClicked: function(index)
            {
                const row = root.lookup.results[index]
                root.close()
                root.entryOpened(row.word, "", root.sourceSentence)
            }

            onVoicePlayRequested: function(index)
            {
                root.lookup.speak(root.lookup.results[index].word)
            }

            onAddRequested: function(index)
            {
                const row = root.lookup.results[index]
                root.close()
                root.addWordRequested(row.word, row.translation.split(", ")[0] || "", row.partOfSpeech, root.sourceSentence, false)
            }
        }

        Flickable
        {
            anchors.fill: parent
            visible: root.lookup.results.length === 0
            contentWidth: width
            contentHeight: emptyResults.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout
            {
                id: emptyResults

                width: parent.width
                spacing: AppMetrics.gapWide

                Loader
                {
                    Layout.fillWidth: true
                    Layout.preferredHeight: AppMetrics.buttonHeightLarge
                    active: root.missingLanguage !== null
                    visible: active
                    sourceComponent: MobileDictionaryDownload
                    {
                        entry: root.missingLanguage
                        store: root.store
                    }
                }

                Loader
                {
                    Layout.fillWidth: true
                    active: AppMachineTranslation.enabled && root.lookup.results.length === 0 && root.term.length > 0
                    visible: active
                    sourceComponent: machineTranslationResult
                }
            }
        }
    }
}
