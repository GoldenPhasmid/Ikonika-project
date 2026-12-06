import QtQuick
import QtQuick.Layouts

Item
{
    id: root

    required property var store

    required property VocabularyController controller

    property var deckId: 0
    property string userDeckId: ""
    readonly property bool deckMode: root.deckId > 0 || root.userDeckId.length > 0

    property Component deckHeader: null

    readonly property var vocabulary: root.controller

    property real pendingScrollPosition: -1

    signal practiceRequested()
    signal addWordRequested()
    signal cardRemoved(string cardId)
    signal editWordRequested(string cardId, string word, string translation, int gender,
                             string partOfSpeech, int box)
    signal wordOpened(string word, string partOfSpeech)
    signal tabSelected(string key)
    signal searchRequested()
    signal backRequested()
    signal optionsRequested()

    function resetView()
    {
        root.controller.resetView()
        searchFilterBar.searchText = ""
    }

    function focusEntry(word)
    {
        if (word.length === 0)
        {
            return
        }

        searchFilterBar.searchText = word
    }

    function refresh()
    {
        const scrollPosition = root.pendingScrollPosition >= 0
            ? root.pendingScrollPosition : wordList.contentY

        root.pendingScrollPosition = -1

        root.controller.refresh()
        Qt.callLater(function() { wordList.contentY = scrollPosition })
    }

    Binding
    {
        target: root.controller
        property: "deckId"
        value: root.deckId
    }

    Binding
    {
        target: root.controller
        property: "userDeckId"
        value: root.userDeckId
    }

    readonly property var filterOptions: [
        { key: "notlearned", label: qsTr("Not yet learned") },
        { key: "learning", label: qsTr("Learning") },
        { key: "completed", label: qsTr("Learned") }
    ]

    readonly property string selectedFilterKey: root.controller.filterKeys.length === 1 ? root.controller.filterKeys[0] : ""

    property bool filterSheetOpen: false

    readonly property string filterLabel:
    {
        if (root.controller.filterKeys.length === 0)
        {
            return qsTr("All")
        }

        if (root.controller.filterKeys.length === 1)
        {
            for (const option of root.filterOptions)
            {
                if (option.key === root.controller.filterKeys[0])
                {
                    return option.label
                }
            }
        }

        return qsTr("%n selected", "", root.controller.filterKeys.length)
    }

    function toggleFilterKey(key)
    {
        const next = root.controller.filterKeys.slice()
        const index = next.indexOf(key)

        if (index >= 0)
        {
            next.splice(index, 1)
        }
        else
        {
            next.push(key)
        }

        root.controller.filterKeys = next
    }

    readonly property var sortOptions: root.deckMode ? [
        { key: "deck", primary: qsTr("Deck order"), inverted: qsTr("Reverse deck order") },
        { key: "word", primary: qsTr("A-Z"), inverted: qsTr("Z-A") }
    ] : [
        { key: "word", primary: qsTr("A-Z"), inverted: qsTr("Z-A") },
        { key: "created", primary: qsTr("Recently added"), inverted: qsTr("First added") },
        { key: "lastupdated", primary: qsTr("Recently changed"), inverted: qsTr("Oldest changes first") },
        { key: "due", primary: qsTr("Soonest due first"), inverted: qsTr("Latest due first") }
    ]

    property bool sortSheetOpen: false
    property bool actionsSheetOpen: false

    readonly property bool anySheetOpen: root.filterSheetOpen || root.sortSheetOpen || root.actionsSheetOpen

    readonly property string sortLabel:
    {
        for (const option of root.sortOptions)
        {
            if (option.key === root.controller.sortKey)
            {
                return root.controller.sortDescending ? option.inverted : option.primary
            }
        }

        return ""
    }

    readonly property var wordCardModel:
    {
        const rows = []

        for (const card of root.controller.visibleCards)
        {
            const row = {
                word: card.word,
                translation: card.translation,
                gender: card.gender,
                stage: card.inVocabulary ? card.box : -1,
                completed: card.completed
            }

            if (!card.inVocabulary)
            {
                row.showEditAction = false
                row.showDeleteAction = false
                row.showCompleteAction = false
                row.showResetAction = false
            }

            rows.push(row)
        }

        return rows
    }

    property var shownCardModel: []

    function adoptCardModel()
    {
        if (root.visible)
        {
            root.shownCardModel = root.wordCardModel
        }
    }

    onWordCardModelChanged: root.adoptCardModel()
    onVisibleChanged: root.adoptCardModel()
    Component.onCompleted: root.adoptCardModel()

    MobileShell
    {
        id: shell

        anchors.fill: parent

        activeTab: root.deckMode ? "decks" : "vocabulary"
        contentMaximumWidth: root.deckMode ? Number.POSITIVE_INFINITY : AppMetrics.shellMaximumWidth
        headerTitle: root.deckMode ? root.controller.deckName : qsTr("My Vocabulary")
        showBack: root.deckMode
        showSearch: true
        showOptions: true
        showTabBar: !root.deckMode

        readonly property real bottomInset: showTabBar ? 0 : SafeArea.margins.bottom

        onTabSelected: function(key) { root.tabSelected(key) }
        onSearchRequested: root.searchRequested()
        onBackRequested: root.backRequested()
        onOptionsRequested: root.deckMode ? root.optionsRequested() : root.actionsSheetOpen = true

        ColumnLayout
        {
            id: content

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: actionRow.visible ? actionRow.top : parent.bottom
            anchors.bottomMargin: actionRow.visible ? AppMetrics.gapSmall : AppMetrics.contentPadding + shell.bottomInset
            anchors.margins: AppMetrics.contentPadding
            spacing: AppMetrics.gapWide
            enabled: !root.anySheetOpen

            Loader
            {
                Layout.fillWidth: true
                active: root.deckHeader !== null
                visible: active
                sourceComponent: root.deckHeader
            }

            MobileSearchFilterBar
            {
                id: searchFilterBar

                Layout.fillWidth: true

                searchPlaceholder: qsTr("Search words")
                filterLabel: root.filterLabel
                showFilter: false
                sortLabel: root.sortLabel
                counterText: qsTr("%n words", "", root.controller.filteredCount)

                onSearchTextChanged: root.controller.search = searchText + searchPreeditText
                onSearchPreeditTextChanged: root.controller.search = searchText + searchPreeditText
                onFilterRequested: root.filterSheetOpen = true
                onSortRequested: root.sortSheetOpen = true

                MobileVocabularyBar
                {
                    notStartedCount: root.controller.notLearnedCount
                    learningCount: root.controller.learningCount
                    learnedCount: root.controller.learnedCount
                    selectedKey: root.selectedFilterKey

                    onStageOpened: function(filterKey)
                    {
                        root.controller.filterKeys = filterKey === root.selectedFilterKey ? [] : [filterKey]
                    }
                }

                Connections
                {
                    target: root.controller

                    function onVocabularyChanged() { searchFilterBar.searchText = root.controller.search }
                }
            }

            MobileWordCardList
            {
                id: wordList

                Layout.fillWidth: true
                Layout.fillHeight: true

                model: root.shownCardModel
                bottomInset: 0
                maxStage: root.store.stageCount
                showCompleteAction: true
                showResetAction: true
                showLookAction: true
                showEditAction: false

                onWordClicked: function(index)
                {
                    const card = root.controller.visibleCards[index]

                    if (!card.inVocabulary)
                    {
                        root.wordOpened(card.targetWord, card.partOfSpeech)

                        return
                    }

                    root.pendingScrollPosition = wordList.contentY
                    root.editWordRequested(card.id, card.targetWord, card.translation,
                                           card.gender, card.partOfSpeech, card.box)
                }

                onLookRequested: function(index)
                {
                    const card = root.controller.visibleCards[index]
                    root.wordOpened(card.targetWord, card.partOfSpeech)
                }

                onVoicePlayRequested: function(index)
                {
                    root.controller.speakWord(root.controller.visibleCards[index].word)
                }

                onEditRequested: function(index)
                {
                    const card = root.controller.visibleCards[index]
                    root.pendingScrollPosition = wordList.contentY
                    root.editWordRequested(card.id, card.targetWord, card.translation,
                                           card.gender, card.partOfSpeech, card.box)
                }

                onDeleteRequested: function(index)
                {
                    const card = root.controller.visibleCards[index]
                    const scrollPosition = wordList.contentY

                    if (root.controller.removeCard(card.id))
                    {
                        root.cardRemoved(card.id)
                        Qt.callLater(function() { wordList.contentY = scrollPosition })
                    }
                }

                onCompleteRequested: function(index)
                {
                    const scrollPosition = wordList.contentY

                    root.controller.completeCardProgress(root.controller.visibleCards[index].id)
                    Qt.callLater(function() { wordList.contentY = scrollPosition })
                }

                onResetRequested: function(index)
                {
                    const scrollPosition = wordList.contentY

                    root.controller.resetCardProgress(root.controller.visibleCards[index].id)
                    Qt.callLater(function() { wordList.contentY = scrollPosition })
                }
            }
        }

        MobileWideButtonRow
        {
            id: actionRow

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: AppMetrics.contentPadding
            anchors.bottomMargin: AppMetrics.contentPadding + shell.bottomInset
            visible: root.userDeckId.length > 0
            enabled: !root.anySheetOpen

            MobileWideButton
            {
                objectName: "deck_add_word"

                label: qsTr("Add word")

                onClicked: root.addWordRequested()
            }
        }

        MobileSheetLoader
        {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: shell.width
            z: 10
            open: root.filterSheetOpen

            sourceComponent: MobileFilterSheet
            {
                model: root.filterOptions
                selectedKeys: root.controller.filterKeys

                onDismissed: root.filterSheetOpen = false
                onToggled: function(key) { root.toggleFilterKey(key) }
                onCleared: root.controller.filterKeys = []
            }
        }

        MobileSheetLoader
        {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: shell.width
            z: 10
            open: root.sortSheetOpen

            sourceComponent: MobileSortSheet
            {
                model: root.sortOptions
                currentKey: root.controller.sortKey
                descending: root.controller.sortDescending

                onDismissed: root.sortSheetOpen = false

                onChosen: function(key, desc)
                {
                    root.controller.sortKey = key
                    root.controller.sortDescending = desc
                }
            }
        }

        MobileSheetLoader
        {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: shell.width
            z: 10
            open: root.actionsSheetOpen

            sourceComponent: MobileVocabularyActionsSheet
            {
                onDismissed: root.actionsSheetOpen = false
                onPracticeRequested: root.practiceRequested()
                onAddWordRequested: root.addWordRequested()
            }
        }
    }
}
