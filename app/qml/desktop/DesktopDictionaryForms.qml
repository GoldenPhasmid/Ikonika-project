import QtQuick
import QtQuick.Layouts
import "../DictionaryTenseNames.js" as TenseNames

ColumnLayout
{
    id: root

    property var forms: ({ kind: "none" })
    property string chosenKey: ""
    property string conjugationUrl: ""
    property string synonymsUrl: ""
    property bool mobileLayout: false

    signal formSpeakRequested(string form)
    signal tensePickRequested()
    signal trainRequested(string kind, string headword, string tense, Item source)

    onFormsChanged: root.chosenKey = root.forms.matchedKey || ""

    readonly property string matchDescription:
    {
        if (!root.forms.matchedText)
        {
            return ""
        }
        const names = root.tenses.filter(tense => tense.matched).map(tense => tense.description)
        for (const form of root.participles)
        {
            if (form.matched)
            {
                names.push(form.label)
            }
        }
        return root.forms.matchedText + " · " + names.join(" / ")
    }

    readonly property bool verb: root.forms.kind === "verb"
    readonly property var principalParts: root.verb ? root.forms.principalParts || [] : []
    readonly property bool principal: root.principalParts.length > 0
    readonly property var cues: root.forms.cues || []

    readonly property string longestTenseName:
    {
        const labels = []

        for (const mood of root.forms.moods || [])
        {
            for (const tense of mood.tenses || [])
            {
                if (tense.label)
                {
                    labels.push(tense.label)
                }
            }
        }

        return labels.length > 0 ? labels.reduce((longest, label) => label.length > longest.length ? label : longest, "")
                                 : TenseNames.longest(root.forms.language)
    }

    readonly property int tenseColumns: root.width >=
        (tenseLabelMetrics.advanceWidth + AppMetrics.gapCompact * 2) * 4 + AppMetrics.gapSmall * 3 ? 4 : 2

    TextMetrics
    {
        id: tenseLabelMetrics
        text: root.longestTenseName
        font.family: AppMetrics.fontFamily
        font.pixelSize: AppMetrics.fontSmall
        font.weight: Font.Medium
    }

    readonly property var nonfiniteNames: ["", "", "", "", "", "", qsTr("Gerund"), qsTr("Present participle"),
        qsTr("Past participle")]

    readonly property var tenses:
    {
        if (!root.verb)
        {
            return []
        }

        const listed = []
        let place = 0

        for (const mood of root.forms.moods)
        {
            for (const tense of mood.tenses)
            {
                const name = tense.label || root.nameOf(mood.mood, tense.tense)

                listed.push({ key: mood.mood + "-" + tense.tense, label: name, name: tense.name || "", tense: tense.tense,
                              marked: tense.marked, matches: tense.matches || [], matched: !!tense.matched,
                              description: name, row: Math.floor(place / root.tenseColumns),
                              column: place % root.tenseColumns })
                ++place
            }

            if (mood.mood === 1)
            {
                place = Math.ceil(place / root.tenseColumns) * root.tenseColumns
            }
        }

        return listed
    }

    readonly property var tenseChoices: root.tenses.map(tense => ({
        key: tense.key, label: tense.label, enabled: true, count: 0, wanted: 0, fromTriage: false,
        description: tense.matched ? qsTr("Matches the form you searched for") : ""
    }))

    readonly property var shownTense: root.tenses.find(Tense => Tense.key === root.chosenKey) || root.tenses[0] || null

    readonly property var rows:
    {
        if (root.principal)
        {
            return [{ cells: root.principalParts.map(part => root.cell(-1, part.text, part.matched)) }]
        }

        if (root.verb)
        {
            if (!root.shownTense)
            {
                return []
            }

            const perNumber = root.shownTense.marked.length / 2
            const listed = []

            for (let person = 0; person < perNumber; ++person)
            {
                listed.push({ cells: [root.cell(person, root.shownTense.marked[person], root.shownTense.matches[person]),
                                      root.cell(person + perNumber, root.shownTense.marked[person + perNumber], root.shownTense.matches[person + perNumber])] })
            }

            return listed
        }

        if (root.forms.kind !== "agreement")
        {
            return []
        }

        const listed = []

        for (let gender = 0; gender < root.forms.marked.length; ++gender)
        {
            const marked = root.forms.marked[gender]

            if (marked[0].length > 0 || marked[1].length > 0)
            {
                listed.push({ cells: [root.cell(gender, marked[0]), root.cell(gender + 2, marked[1])] })
            }
        }

        return listed
    }

    readonly property var participles:
    {
        if (!root.verb)
        {
            return []
        }

        const listed = []

        for (const form of root.forms.nonfinite)
        {
            const name = root.nonfiniteNames[form.tense] || ""
            const repeated = listed.find(Listed => Listed.text === form.text)

            if (name.length === 0)
            {
                continue
            }

            if (repeated)
            {
                repeated.label = name

                continue
            }

            listed.push({ label: name, text: form.text, matched: !!form.matched })
        }

        return listed
    }

    readonly property var participleRows:
    {
        if (!root.verb || root.principal || !root.shownTense || root.shownTense.tense !== root.compoundTense)
        {
            return []
        }

        const participle = (root.forms.nonfinite || []).find(form => form.tense === root.pastParticipleTense)

        return participle ? [{ cells: [{ cue: TenseNames.pastParticiple(root.forms.language), form: participle.text,
                                         matched: !!participle.matched }] }]
                          : []
    }

    readonly property bool agreement: root.forms.kind === "agreement"

    readonly property bool trainable: root.agreement ? !!root.forms.trainable
        : root.verb && !root.principal && !!root.shownTense
          && (root.forms.trainableTenses || []).includes(root.shownTense.name)

    readonly property int compoundTense: 9
    readonly property int pastParticipleTense: 8

    function nameOf(mood, tense)
    {
        return TenseNames.name(root.forms.language, mood, tense)
    }

    function cell(cueIndex, form, matched)
    {
        return { cue: root.cues[cueIndex] || "", form: form, matched: !!matched }
    }

    Layout.fillWidth: true
    spacing: AppMetrics.gapCompact
    visible: root.rows.length > 0

    GridLayout
    {
        readonly property bool stacked: width < AppMetrics.twoColumnMinimumWidth

        Layout.fillWidth: true
        columns: stacked ? 1 : 2
        columnSpacing: AppMetrics.gapSmall
        rowSpacing: AppMetrics.gapSmall

        DesktopSectionLabel
        {
            Layout.fillWidth: true
            text: root.verb ? qsTr("Conjugation") : qsTr("Forms")
        }

        GridLayout
        {
            id: formsActions

            readonly property bool stacked: parent.stacked
            readonly property bool linksPaired: synonymsButton.visible && conjugationsButton.visible

            Layout.fillWidth: stacked
            columns: stacked ? 2 : 3
            columnSpacing: AppMetrics.gapSmall
            rowSpacing: AppMetrics.gapSmall

            DesktopButton
            {
                id: synonymsButton

                objectName: "dictionary_synonyms"
                Layout.fillWidth: formsActions.stacked
                Layout.preferredWidth: formsActions.stacked ? 1 : -1
                Layout.columnSpan: formsActions.stacked && !formsActions.linksPaired ? 2 : 1
                visible: root.synonymsUrl.length > 0
                text: qsTr("Synonyms")
                iconName: "external_link"
                Accessible.name: qsTr("See synonyms on Reverso")
                onClicked: Qt.openUrlExternally(root.synonymsUrl)
            }

            DesktopButton
            {
                id: conjugationsButton

                objectName: "dictionary_reverso"
                Layout.fillWidth: formsActions.stacked
                Layout.preferredWidth: formsActions.stacked ? 1 : -1
                Layout.columnSpan: formsActions.stacked && !formsActions.linksPaired ? 2 : 1
                visible: root.verb && root.conjugationUrl.length > 0
                text: qsTr("Conjugations")
                iconName: "external_link"
                Accessible.name: qsTr("See conjugation on Reverso")
                onClicked: Qt.openUrlExternally(root.conjugationUrl)
            }

            DesktopButton
            {
                id: trainButton

                objectName: "dictionary_train_forms"
                Layout.fillWidth: formsActions.stacked
                Layout.columnSpan: formsActions.stacked ? 2 : 1
                tone: "primary"
                iconName: root.agreement ? "session_forms" : "session_conjugation"
                visible: root.trainable
                text: root.agreement ? qsTr("Train forms")
                    : root.shownTense ? qsTr("Train %1").arg(root.shownTense.label) : ""
                onClicked:
                {
                    if (root.agreement)
                    {
                        root.trainRequested(root.forms.wordKind, root.forms.headword, "", trainButton)

                        return
                    }

                    root.trainRequested("verb", root.forms.headword, root.shownTense.name, trainButton)
                }
            }
        }
    }

    DesktopButton
    {
        objectName: "dictionary_tense_picker"
        Layout.fillWidth: true
        Layout.bottomMargin: AppMetrics.gapTight
        visible: root.mobileLayout && !root.principal && root.tenses.length > 1
        text: root.shownTense ? root.shownTense.label : ""
        trailingIconName: "chevron_down"
        Accessible.name: qsTr("Tense")
        onClicked: root.tensePickRequested()
    }

    GridLayout
    {
        Layout.fillWidth: true
        Layout.bottomMargin: AppMetrics.gapTight
        visible: !root.mobileLayout && !root.principal && root.tenses.length > 1
        columns: root.tenseColumns
        rowSpacing: AppMetrics.gapSmall
        columnSpacing: AppMetrics.gapSmall

        Accessible.role: Accessible.PageTabList
        Accessible.name: qsTr("Tenses")

        Repeater
        {
            model: root.tenses

            delegate: DesktopChip
            {
                required property var modelData

                objectName: "dictionary_tense_" + modelData.key

                Layout.row: modelData.row
                Layout.column: modelData.column
                Layout.fillWidth: true
                Layout.preferredWidth: 1

                text: modelData.label
                dotColour: modelData.matched ? AppTheme.colourAccent : "transparent"
                Accessible.description: modelData.matched ? qsTr("Matches the form you searched for") : ""
                selected: !!root.shownTense && root.shownTense.key === modelData.key

                onClicked: root.chosenKey = modelData.key
            }
        }
    }

    DesktopFormsGrid
    {
        Layout.fillWidth: true
        visible: !root.mobileLayout
        forms: root.mobileLayout ? [] : root.rows
        titles: root.principal ? root.principalParts.map(part => part.label) : [qsTr("Singular"), qsTr("Plural")]
        speakable: true

        onFormClicked: function(form) { root.formSpeakRequested(form.replace(/<[^>]+>/g, "").trim()) }
    }

    FormsGrid
    {
        Layout.fillWidth: true
        visible: root.mobileLayout
        forms: root.mobileLayout ? root.rows : []
        titles: root.principal ? root.principalParts.map(part => part.label) : []
        speakable: true

        onFormClicked: function(form) { root.formSpeakRequested(form.replace(/<[^>]+>/g, "").trim()) }
    }

    DesktopFormsGrid
    {
        Layout.fillWidth: true
        visible: !root.mobileLayout && root.participleRows.length > 0
        forms: root.mobileLayout ? [] : root.participleRows
        titles: [""]
        speakable: true

        onFormClicked: function(form) { root.formSpeakRequested(form.replace(/<[^>]+>/g, "").trim()) }
    }

    FormsGrid
    {
        Layout.fillWidth: true
        visible: root.mobileLayout && root.participleRows.length > 0
        forms: root.mobileLayout ? root.participleRows : []
        speakable: true

        onFormClicked: function(form) { root.formSpeakRequested(form.replace(/<[^>]+>/g, "").trim()) }
    }
}
