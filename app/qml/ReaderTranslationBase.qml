import QtQuick
import "ReaderTranslationMatches.js" as Matches
import "MissingDictionary.js" as MissingDictionary

Item
{
    id: root

    required property DictionaryController contextLookup
    required property var lookup
    property var geometry: null
    property string text: ""
    property string sentence: ""
    property int maxStage: 1
    property bool readAloudOffered: false
    property bool knownOffered: false
    property real contentWidth: root.width
    property real wordWidth: 0
    property var store: null

    property bool open: false
    property bool searching: false

    Binding
    {
        target: root.lookup
        property: "separatePartsOfSpeech"
        value: true
    }

    signal addWordRequested(string word, string translation, string partOfSpeech, string hint)
    signal dictionaryRequested(string word)
    signal readAloudRequested()
    signal knownMarkChanged()
    signal shown()

    readonly property int words: Matches.wordCount(root.text)
    readonly property bool brief: root.words > 0 && root.words <= AppMetrics.readerLookupWordLimit
    readonly property var matches: root.open && root.brief && !root.searching ? Matches.findMatches(root.lookup.results) : []
    readonly property var shownMatches: Matches.rankMatches(root.matches, root.contextLookup.machineTranslation)
    readonly property var match: root.shownMatches.length > 0 ? root.shownMatches[0] : null
    readonly property bool cardShown: root.match !== null
    readonly property string plainWord: root.open && !root.searching && root.match === null && root.words === 1
                                        ? root.text.trim().toLowerCase() : ""
    readonly property bool knowable: knownMark.knowable
    readonly property bool known: knownMark.known
    readonly property bool translated: !root.lookup.translating && root.lookup.machineTranslation.length > 0
    readonly property var missingLanguage: root.store !== null
        ? MissingDictionary.entryFor(AppCatalog.languages, root.lookup.language) : null
    readonly property bool dictionaryDownloadShown: root.missingLanguage !== null && !root.cardShown
                                                    && !root.lookup.translating && !root.translated
    readonly property bool downloadShown: !root.cardShown && !root.lookup.translating && !root.translated
                                          && !root.dictionaryDownloadShown && root.lookup.machinePack.offered
    readonly property bool actionsShown: !root.downloadShown && !root.lookup.translating
                                         && (root.cardShown || root.translated || root.brief)
    readonly property bool onScreen: root.geometry !== null && root.geometry.endY >= 0 && root.geometry.endY <= root.height

    readonly property real popupWidth: Math.min(root.width - AppMetrics.gapMedium * 2,
        Math.max(root.brief ? root.wordWidth : root.contentWidth * AppMetrics.readerTranslationWidthShare,
                 root.brief || !root.geometry ? 0 : root.geometry.width))

    function openFor(term, sourceSentence)
    {
        root.sentence = sourceSentence || ""
        root.text = term
        root.show()
    }

    function show()
    {
        root.shown()
        console.info("Learner asked to translate", root.words, "words selected in the book")

        root.open = true

        if (!root.brief)
        {
            root.lookup.translate(root.text)

            return
        }

        root.searching = true
        root.lookup.search(root.text)
    }

    function refreshMatches()
    {
        if (root.open && root.cardShown)
        {
            root.lookup.search(root.text)
        }
    }

    function dismiss()
    {
        if (!root.open)
        {
            return false
        }

        root.open = false

        return true
    }

    function closeOnBack()
    {
        return root.dismiss()
    }

    function addMatch(row)
    {
        root.addWordRequested(row.word, (row.translation || "").split(", ")[0], row.partOfSpeech || "", root.sentence)
    }

    function toggleKnown()
    {
        knownMark.toggle()
    }

    function addWord()
    {
        if (root.match !== null)
        {
            root.addMatch(root.match)

            return
        }

        const phrase = root.text.trim()

        root.addWordRequested(phrase, root.lookup.machineTranslation, root.words > 1 ? "phrase" : "",
                              root.sentence.trim() === phrase ? "" : root.sentence)
    }

    function translateAfterDownload()
    {
        if (!root.open || root.searching || root.cardShown || root.lookup.translating || root.translated)
        {
            return
        }

        console.info("Translating the book selection once the translation model arrived")

        root.lookup.translate(root.text)
    }

    function translateContext()
    {
        root.contextLookup.translate("")

        if (root.matches.length > 1 && root.sentence.trim().length > 0)
        {
            console.info("Translating the sentence to rank", root.matches.length, "dictionary matches")
            root.contextLookup.translate(root.sentence)
        }
    }

    onTextChanged:
    {
        root.open = false
        root.searching = false
        root.contextLookup.translate("")
    }
    onGeometryChanged: if (root.geometry === null) root.open = false
    onMissingLanguageChanged:
    {
        if (root.missingLanguage !== null || !root.open || root.text.length === 0)
        {
            return
        }

        console.info("Reader popup looks up the selection again now that", root.lookup.language, "has a dictionary")
        root.show()
    }

    ReaderKnownMark
    {
        id: knownMark

        lookup: root.lookup
        match: root.match
        plainWord: root.plainWord
        offered: root.knownOffered

        onMarkChanged: root.knownMarkChanged()
    }

    Connections
    {
        target: root.lookup.machinePack

        function onChanged()
        {
            if (root.lookup.machinePack.installed)
            {
                root.translateAfterDownload()
            }
        }
    }

    Connections
    {
        target: root.lookup
        enabled: root.searching

        function onResultsChanged()
        {
            root.searching = false

            if (root.lookup.results.length > 0 && Matches.findMatches(root.lookup.results).length === 0)
            {
                root.lookup.translate(root.text)

                return
            }

            root.translateContext()
        }
    }
}
