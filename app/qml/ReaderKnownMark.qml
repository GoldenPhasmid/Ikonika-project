import QtQuick

QtObject
{
    id: root

    required property var lookup
    property var match: null
    property string plainWord: ""
    property bool offered: false

    property bool plainKnown: false
    readonly property bool knowable: root.offered && (root.match !== null
                                                      ? (root.match.stage ?? -1) < 0 && !root.match.completed
                                                      : root.plainWord.length > 0)
    readonly property bool known: root.match !== null ? !!root.match.known : root.plainKnown

    signal markChanged()

    function toggle()
    {
        if (!root.knowable)
        {
            return
        }

        const word = root.match !== null ? root.match.word : root.plainWord
        const partOfSpeech = root.match !== null ? root.match.partOfSpeech : ""
        const changed = root.known ? root.lookup.unmarkKnown(word, partOfSpeech)
                                   : root.lookup.markKnown(word, partOfSpeech)

        if (!changed)
        {
            return
        }

        if (root.match === null)
        {
            console.info("Learner marked a word with no dictionary entry as", root.plainKnown ? "unknown" : "known")
            root.plainKnown = !root.plainKnown
        }

        root.markChanged()
    }

    onPlainWordChanged: root.plainKnown = root.plainWord.length > 0 && root.lookup.isMarkedKnown(root.plainWord, "")
}
