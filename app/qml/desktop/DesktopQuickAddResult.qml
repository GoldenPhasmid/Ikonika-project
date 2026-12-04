import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../MeaningPicks.js" as MeaningPicks

ColumnLayout
{
    id: root

    required property DictionaryController lookup
    required property var store
    property string term: ""
    property bool reverse: false
    property bool foreignDefinitions: false
    property alias downloadTone: download.tone

    property bool searching: false
    property string pickedGist: ""
    property string meaningTranslation: ""
    property string selectedGist: ""

    signal foreignDefinitionsChosen(bool foreign)
    signal dictionaryRequested()

    readonly property var entry: !root.reverse && root.term.length > 0 && !!root.lookup.entry.headword ? root.lookup.entry : null
    readonly property var meanings: root.entry ? (root.entry.meanings || []) : []
    readonly property bool hasMeanings: root.meanings.length > 0
    readonly property var pickedTranslations: MeaningPicks.parts(root.meaningTranslation)
    readonly property var pickedMeaning: root.meanings.find(Meaning => Meaning.gist === root.pickedGist) || null
    readonly property string headword: root.entry ? (root.entry.displayHeadword || root.entry.headword) : ""
    readonly property int headwordGender: root.pickedMeaning && root.pickedMeaning.gender >= 0
        ? root.pickedMeaning.gender
        : (root.entry ? root.entry.headwordGender : -1)
    readonly property color headwordColour: root.entry
        ? (AppTheme.verbGroupColours[root.entry.verbGroup || ""] ?? AppTheme.genderColours[root.headwordGender] ?? AppTheme.colourText)
        : AppTheme.colourText
    readonly property var orderedResults: root.lookup.results.filter(Row => Row.exact)
        .concat(root.lookup.results.filter(Row => !Row.exact))
    readonly property int resultLimit: 10
    readonly property var listedResults:
    {
        const listed = root.orderedResults.slice(0, root.resultLimit)
        const current = root.entry ? root.orderedResults.findIndex(Row => Row.word === root.entry.headword) : -1

        if (current >= root.resultLimit)
        {
            listed[root.resultLimit - 1] = root.orderedResults[current]
        }

        return listed
    }
    readonly property int unlistedCount: root.orderedResults.length - root.listedResults.length
    readonly property int resultIndex: root.entry ? root.listedResults.findIndex(Row => Row.word === root.entry.headword) : -1
    readonly property real headwordSpace: root.width - AppMetrics.gapTight * 2
    readonly property real moreSpace: moreProbe.implicitWidth + headwordRow.spacing
    readonly property var shownIndices:
    {
        const rows = root.listedResults
        const current = root.resultIndex
        const widths = rows.map(Row => root.headwordWidth(Row))
        const shown = []
        let used = current >= 0 ? widths[current] : 0

        for (let Index = 0; Index < rows.length; ++Index)
        {
            if (Index === current)
            {
                continue
            }

            const count = shown.length + (current >= 0 ? 1 : 0)
            const next = used + (count > 0 ? headwordRow.spacing : 0) + widths[Index]
            const hidden = rows.length - count - 1

            if (next + (hidden > 0 ? root.moreSpace : 0) > root.headwordSpace)
            {
                break
            }

            used = next
            shown.push(Index)
        }

        if (current >= 0)
        {
            shown.push(current)
        }

        return shown.sort((Left, Right) => Left - Right)
    }
    readonly property var headwordRows: root.resultIndex >= 0
        ? root.shownIndices.map(Index => root.listedResults[Index]).filter(Row => Row !== undefined)
        : (root.entry ? [{ word: root.entry.headword, partOfSpeech: root.entry.partOfSpeech }] : [])
    readonly property var hiddenRows: root.resultIndex >= 0
        ? root.listedResults.filter((Row, Index) => root.shownIndices.indexOf(Index) < 0)
        : []
    readonly property var headwordWidths:
    {
        const natural = root.headwordRows.map(Row => root.headwordWidth(Row))
        const others = natural.reduce((Sum, Width) => Sum + Width, 0) + headwordRow.spacing * Math.max(0, natural.length - 1)
        const room = root.headwordSpace - (root.hiddenRows.length > 0 ? root.moreSpace : 0)

        return natural.map((Width, Index) => root.entry !== null && root.headwordRows[Index].word === root.entry.headword
            ? Math.max(0, Math.min(Width, room - (others - Width)))
            : Width)
    }
    readonly property int readingIndex: root.entry ? root.lookup.readings.findIndex(Reading => Reading.partOfSpeech === root.entry.partOfSpeech) : -1
    readonly property string formText:
    {
        if (!root.entry || !root.entry.forms)
        {
            return ""
        }

        const forms = root.entry.forms
        const row = (forms.matchedForms || [])[0]
            || ((forms.matchedText || "").length > 0 ? { form: forms.matchedText, readings: forms.matchedReadings || [] } : null)

        if (!row || row.form.toLowerCase() === root.entry.headword.toLowerCase())
        {
            return ""
        }

        const readings = row.readings || []

        return readings.length > 0 ? qsTr("%1 · %2").arg(row.form).arg(readings[0]) : row.form
    }

    readonly property bool translationShown: !root.reverse && root.term.length > 0 && !root.searching
                                             && root.lookup.results.length === 0
    readonly property bool translated: root.translationShown && !root.lookup.translating
                                       && root.lookup.machineTranslation.length > 0
    readonly property bool downloadShown: root.translationShown && !root.lookup.translating && !root.translated
                                          && root.lookup.machinePack.offered
    readonly property bool addShown: root.entry !== null || root.translated
    readonly property bool canAdd: root.entry !== null ? root.meaningTranslation.length > 0 : root.translated
    readonly property string addLabel: !root.canAdd ? ""
        : root.entry !== null ? qsTr("%1 — %2").arg(root.headword).arg(root.meaningTranslation)
        : qsTr("%1 — %2").arg(root.term).arg(root.lookup.machineTranslation)

    readonly property string addShortLabel: root.entry === null && root.wordCount(root.term) > 1 ? qsTr("Add sentence")
                                                                                                 : qsTr("Add word")

    function headwordWidth(row)
    {
        const label = root.entry !== null && row.word === root.entry.headword ? root.headword : (row.displayWord || row.word)

        return Math.ceil(headwordMetrics.advanceWidth(label)) + AppMetrics.borderWidth
    }

    function wordCount(text)
    {
        return text.split(/\s+/).filter(Part => Part.length > 0).length
    }

    function search()
    {
        root.resetPicks()

        if (root.term.length === 0)
        {
            root.searching = false
            root.lookup.clear()
            root.lookup.openEntry("", "")

            return
        }

        root.searching = true
        root.lookup.search(root.term)
    }

    function resetPicks()
    {
        root.pickedGist = ""
        root.meaningTranslation = ""
        root.selectedGist = ""
    }

    function pickDefault()
    {
        root.resetPicks()

        if (!root.entry)
        {
            return
        }

        if (root.hasMeanings)
        {
            const first = root.meanings.find(Meaning => Meaning.learnedStage < 0 && Meaning.translations.length > 0)

            if (first)
            {
                root.selectMeaning(first)
            }

            return
        }

        const free = root.lookup.allTranslations.find(Translation => Translation.learnedStage < 0)

        if (free)
        {
            root.pickTranslation("", free.text)
        }
    }

    function selectMeaning(meaning)
    {
        root.selectedGist = meaning.gist
        root.pickedGist = meaning.gist
        root.meaningTranslation = meaning.translations.length > 0 ? meaning.translations[0] : ""
    }

    function pickTranslation(gist, text)
    {
        const picks = MeaningPicks.toggle(root.pickedGist, root.meaningTranslation, gist, text)

        root.pickedGist = picks.gist
        root.meaningTranslation = picks.text
    }

    function openHeadword(row)
    {
        console.info("Quick Add opened another dictionary word")

        root.lookup.openEntry(row.word, row.partOfSpeech, root.term)
    }

    function add(vocabulary, hint)
    {
        if (!root.canAdd)
        {
            return false
        }

        if (root.entry === null)
        {
            const added = vocabulary.addCard(root.term, root.lookup.machineTranslation,
                                             root.wordCount(root.term) > 1 ? "phrase" : "", -1, false, "", hint,
                                             root.lookup.language)

            console.info("Quick Add", added ? "added" : "could not add", "a machine-translated phrase")

            return added
        }

        const meaning = root.pickedMeaning
        const gender = meaning ? meaning.gender : root.entry.headwordGender
        const headword = root.entry.headword
        const partOfSpeech = root.entry.partOfSpeech

        if (!vocabulary.addCard(headword, root.meaningTranslation, partOfSpeech, gender, gender >= 0, root.pickedGist, hint,
                                root.lookup.language))
        {
            return false
        }

        console.info("Quick Add added a meaning of", headword)
        root.lookup.openEntry(headword, partOfSpeech, root.term)

        return true
    }

    spacing: AppMetrics.gapMedium

    Connections
    {
        target: root.lookup

        function onResultsChanged()
        {
            if (!root.searching)
            {
                return
            }

            root.searching = false

            if (root.reverse)
            {
                return
            }

            const row = root.lookup.results.find(Row => Row.exact) || root.lookup.results[0]

            if (!row)
            {
                console.info("Quick Add found nothing in the dictionary, translating")
            }

            root.lookup.openEntry(row ? row.word : "", row ? row.partOfSpeech : "", root.term)
        }

        function onEntryChanged() { Qt.callLater(root.pickDefault) }
    }

    RowLayout
    {
        Layout.fillWidth: true
        Layout.leftMargin: AppMetrics.gapTight
        visible: root.translationShown && !root.downloadShown
        spacing: AppMetrics.gapSmall

        DesktopLabel
        {
            objectName: "quick_add_translation"

            Layout.fillWidth: true
            text: root.lookup.translating ? qsTr("Translating")
                : root.translated ? root.lookup.machineTranslation
                : qsTr("No translation available")
            color: root.translated ? AppTheme.colourText : AppTheme.colourMuted
            font.pixelSize: AppMetrics.fontLead
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
        }

        DesktopIconButton
        {
            objectName: "quick_add_copy"

            Layout.alignment: Qt.AlignTop
            visible: root.translated
            focusPolicy: Qt.NoFocus
            iconName: "copy"
            iconColour: AppTheme.colourMuted
            text: qsTr("Copy translation")

            onClicked: root.lookup.copyToClipboard(root.lookup.machineTranslation)
        }
    }

    DesktopTranslationDownload
    {
        id: download

        Layout.fillWidth: true
        visible: root.downloadShown
        source: root.lookup.machinePack
        buttonName: "quick_add_download"
    }

    ColumnLayout
    {
        Layout.fillWidth: true
        Layout.leftMargin: AppMetrics.gapTight
        Layout.rightMargin: AppMetrics.gapTight
        visible: root.entry !== null
        spacing: AppMetrics.gapSmall

        RowLayout
        {
            id: headwordRow

            objectName: "quick_add_headwords"

            Layout.fillWidth: true
            Layout.topMargin: Math.max(0, Math.ceil((AppMetrics.chipHeight - headwordMetrics.height) / 2))
            spacing: AppMetrics.gapWide

            Accessible.role: Accessible.PageTabList
            Accessible.name: qsTr("Dictionary results")

            Repeater
            {
                model: root.headwordRows

                delegate: AbstractButton
                {
                    id: headwordTab

                    required property var modelData
                    required property int index

                    readonly property bool current: root.entry !== null && modelData.word === root.entry.headword
                    readonly property bool several: root.headwordRows.length + root.hiddenRows.length > 1

                    objectName: "quick_add_headword_" + modelData.word

                    Layout.minimumWidth: 0
                    Layout.preferredWidth: root.headwordWidths[index] ?? implicitWidth
                    Layout.maximumWidth: Layout.preferredWidth
                    Layout.alignment: Qt.AlignBottom
                    implicitWidth: headwordLabel.implicitWidth
                    implicitHeight: headwordLabel.implicitHeight + (headwordTab.several ? AppMetrics.gapSmall : 0)
                    enabled: !headwordTab.current
                    hoverEnabled: !AppMetrics.touchInput
                    focusPolicy: Qt.NoFocus

                    Accessible.role: Accessible.PageTab
                    Accessible.name: modelData.word
                    Accessible.selected: headwordTab.current

                    contentItem: DesktopLabel
                    {
                        id: headwordLabel

                        text: headwordTab.current ? root.headword : (headwordTab.modelData.displayWord || headwordTab.modelData.word)
                        font.pixelSize: AppMetrics.fontTitle
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignTop
                        color: headwordTab.current ? root.headwordColour
                            : (headwordTab.hovered ? AppTheme.colourSubtle : AppTheme.colourMuted)

                        Behavior on color { ColorAnimation { duration: AppMetrics.motionFast } }
                    }

                    background: Item
                    {
                        Rectangle
                        {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: AppMetrics.tabIndicatorHeight
                            radius: height / 2
                            color: AppTheme.colourAccent
                            visible: headwordTab.current && headwordTab.several
                        }
                    }

                    onClicked: root.openHeadword(modelData)

                    HoverHandler
                    {
                        enabled: !headwordTab.current
                        cursorShape: Qt.PointingHandCursor
                    }
                }
            }

            Item
            {
                Layout.fillWidth: true
            }

            Item
            {
                id: moreAnchor

                Layout.alignment: Qt.AlignTop
                implicitWidth: moreButton.implicitWidth
                implicitHeight: headwordMetrics.height
                visible: root.hiddenRows.length > 0

                FontMetrics
                {
                    id: headwordMetrics

                    font.family: AppMetrics.fontFamily
                    font.pixelSize: AppMetrics.fontTitle
                    font.weight: Font.DemiBold
                }

                DesktopButton
                {
                    id: moreProbe

                    visible: false
                    implicitHeight: AppMetrics.chipHeight
                    text: qsTr("+%1").arg(root.listedResults.length)
                }

                DesktopButton
                {
                    id: moreButton

                    objectName: "quick_add_more_headwords"

                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: parent.right
                    implicitHeight: AppMetrics.chipHeight
                    focusPolicy: Qt.NoFocus
                    text: qsTr("+%1").arg(root.hiddenRows.length)

                    Accessible.name: qsTr("%n more dictionary results", "", root.hiddenRows.length)

                    onClicked: moreMenu.visible ? moreMenu.close() : moreMenu.open()
                }

                DesktopPopover
                {
                    id: moreMenu

                    y: moreButton.y + moreButton.height + AppMetrics.gapTight

                    Repeater
                    {
                        model: root.hiddenRows

                        delegate: DesktopPopoverRow
                        {
                            required property var modelData

                            objectName: "quick_add_more_" + modelData.word

                            text: modelData.displayWord || modelData.word
                            description: modelData.translation || ""

                            onClicked:
                            {
                                moreMenu.close()
                                root.openHeadword(modelData)
                            }
                        }
                    }

                    DesktopPopoverRow
                    {
                        objectName: "quick_add_more_dictionary"

                        visible: root.unlistedCount > 0
                        iconName: "nav_words"
                        text: qsTr("See all %n dictionary results", "", root.orderedResults.length)

                        onClicked:
                        {
                            moreMenu.close()
                            root.dictionaryRequested()
                        }
                    }
                }
            }
        }

        RowLayout
        {
            Layout.fillWidth: true
            spacing: AppMetrics.gapCompact

            DesktopSegmentedPill
            {
                objectName: "quick_add_parts"

                Layout.fillWidth: true
                Layout.minimumWidth: options.length * AppMetrics.buttonHeight
                Layout.maximumWidth: implicitWidth
                visible: root.lookup.readings.length > 1
                compact: true
                accessibleName: qsTr("Parts of speech")
                options: root.lookup.readings.map(Reading => Reading.label)
                currentIndex: root.readingIndex

                onChosen: function(index)
                {
                    console.info("Quick Add opened another part of speech")
                    root.lookup.openEntry(root.entry.headword, root.lookup.readings[index].partOfSpeech, root.term)
                }
            }

            DesktopLabel
            {
                visible: root.lookup.readings.length === 1
                text: root.lookup.readings.length === 1 ? root.lookup.readings[0].label : ""
                font.pixelSize: AppMetrics.fontSmall
                color: AppTheme.colourMuted
            }

            Item
            {
                Layout.fillWidth: true
            }

            DesktopSegmentedPill
            {
                objectName: "quick_add_definition_language"

                visible: root.hasMeanings
                compact: true
                accessibleName: qsTr("Definition language")
                options: [root.lookup.nativeLanguageCode, root.lookup.targetLanguageCode]
                currentIndex: root.foreignDefinitions ? 1 : 0

                onChosen: function(index) { root.foreignDefinitionsChosen(index === 1) }
            }
        }

        DesktopLabel
        {
            objectName: "quick_add_form"

            Layout.fillWidth: true
            visible: text.length > 0
            text: root.formText
            font.pixelSize: AppMetrics.fontSmall
            color: AppTheme.colourMuted
            elide: Text.ElideRight
        }
    }

    ColumnLayout
    {
        Layout.fillWidth: true
        visible: root.hasMeanings
        spacing: 0

        Repeater
        {
            model: root.meanings

            delegate: DesktopQuickAddMeaning
            {
                required property var modelData
                required property int index

                objectName: "quick_add_meaning_" + index

                Layout.fillWidth: true
                meaning: modelData
                translations: modelData.translations
                picked: root.pickedGist === modelData.gist ? root.pickedTranslations : []
                selected: root.selectedGist === modelData.gist
                foreignDefinitions: root.foreignDefinitions
                divided: index > 0 && !selected && root.meanings[index - 1].gist !== root.selectedGist

                onSelectRequested: root.selectMeaning(modelData)
                onTranslationPicked: function(text) { root.pickTranslation(modelData.gist, text) }
            }
        }
    }

    Flow
    {
        id: optionFlow

        Layout.fillWidth: true
        visible: root.entry !== null && !root.hasMeanings
        spacing: AppMetrics.gapSmall

        Repeater
        {
            model: root.entry !== null && !root.hasMeanings ? root.lookup.allTranslations : []

            delegate: DesktopTranslationChip
            {
                required property var modelData

                width: Math.min(implicitWidth, optionFlow.width)
                implicitHeight: AppMetrics.buttonHeight
                leftPadding: AppMetrics.gapCompact
                rightPadding: AppMetrics.gapCompact
                text: modelData.text
                hasProbability: false
                learnedStage: modelData.learnedStage
                inUse: root.pickedTranslations.indexOf(modelData.text.trim().toLowerCase()) >= 0
                accentInUse: true
                enabled: modelData.learnedStage < 0
                focusPolicy: Qt.NoFocus

                onClicked: root.pickTranslation("", modelData.text)
            }
        }
    }
}
