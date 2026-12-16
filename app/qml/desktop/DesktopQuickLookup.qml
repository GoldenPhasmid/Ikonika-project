import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Window

Window
{
    id: root

    required property DictionaryController wordLookup
    required property DictionaryController lookup
    required property QtObject service
    required property VocabularyController vocabulary
    required property var store

    signal openEntryRequested(string word, string partOfSpeech)
    signal lookUpRequested(string text)

    property real baseWidth: AppMetrics.quickAddWidth
    property real baseHeight: AppMetrics.quickAddHeight
    property bool wasActive: false
    property bool pinned: false
    property string pickedWord: ""
    property int pickedPosition: -1
    property bool revealWord: false
    property string errorText: ""

    readonly property TextArea input: queryArea.input
    readonly property string text: root.input.text.trim()
    readonly property bool reverse: root.lookup.nativeSearch
    readonly property bool wordShown: mainResult.translationShown && root.pickedWord.length > 0
    readonly property DesktopQuickAddResult target: root.wordShown ? wordResult : mainResult
    readonly property string speechText: root.reverse ? ""
        : (root.input.selectedText.trim() || (mainResult.entry ? mainResult.entry.headword : root.text))

    readonly property real fixedHeight: header.height + inputBlock.implicitHeight + footer.implicitHeight + AppMetrics.borderWidth * 2
    readonly property real fittedHeight: root.fixedHeight + mainResult.implicitHeight + AppMetrics.gapMedium * 2
    readonly property real targetHeight: mainResult.translationShown
        ? Math.max(root.baseHeight, Math.min(root.service.availableHeight(root), root.fittedHeight))
        : root.baseHeight

    function wordCount(text)
    {
        return text.split(/\s+/).filter(Part => Part.length > 0).length
    }

    function showSelection(text)
    {
        console.info("Quick Add shows a copied selection of", root.wordCount(text), "words")

        root.prepare(text)
    }

    function showTyping()
    {
        console.info("Quick Add opened empty for typing")

        root.prepare("")
    }

    function prepare(text)
    {
        root.lookup.nativeSearch = false
        root.input.text = text
        root.input.cursorPosition = root.input.length
        root.refresh()
        focusGrace.restart()

        if (root.visible && root.pinned)
        {
            root.service.releaseAnchor()
            root.raise()
            root.requestActivate()
        }
        else
        {
            root.service.present(root)
        }

        root.input.forceActiveFocus()
    }

    function closeLookup(restoreFocus)
    {
        console.info("Quick Add closed")

        root.service.saveSize(Math.round(root.baseWidth), Math.round(root.baseHeight))
        root.wasActive = false
        root.pinned = false
        focusGrace.stop()
        searchDelay.stop()
        languageSwitch.close()
        nativeSwitch.close()
        root.service.dismiss(root, restoreFocus)
        root.input.clear()
        root.pickedWord = ""
        mainResult.search()
        wordResult.search()
    }

    function refresh()
    {
        searchDelay.stop()
        root.errorText = ""
        root.pickedWord = ""
        root.pickedPosition = -1
        root.revealWord = false
        bodyArea.contentY = 0
        mainResult.search()
        wordResult.search()
    }

    function openForeign(word)
    {
        console.info("Quick Add opened", word, "in the language learned")

        root.lookup.nativeSearch = false
        root.input.text = word
        root.input.cursorPosition = root.input.length
        root.refresh()
    }

    function pickFromSelection()
    {
        if (!mainResult.translationShown)
        {
            return
        }

        const picked = root.input.selectedText.trim()
        const words = root.wordCount(picked)

        if (words === 0 || words > AppMetrics.readerLookupWordLimit || picked === root.pickedWord || picked === root.text)
        {
            return
        }

        root.pickedWord = picked
        root.pickedPosition = root.input.selectionStart
        root.revealWord = true
        wordResult.search()
    }

    function showWord()
    {
        if (!root.revealWord || !root.wordShown || wordResult.searching)
        {
            return
        }

        if (wordDivider.y > bodyArea.height / 2)
        {
            bodyArea.contentY = Math.max(0, Math.min(wordDivider.y, bodyArea.contentHeight - bodyArea.height))
        }

        root.revealWord = wordResult.entry === null && !wordResult.translationShown
    }

    function add()
    {
        const hint = root.wordShown ? root.lookup.sentenceAt(root.input.text, Math.max(0, root.pickedPosition)) : ""

        root.errorText = root.target.add(root.vocabulary, hint) ? "" : qsTr("Couldn't add this word.")
    }

    function accept()
    {
        if (root.target.canAdd)
        {
            root.add()

            return
        }

        root.refresh()
    }

    function speak()
    {
        if (root.speechText.length > 0)
        {
            speakButton.speak()
        }
    }

    function openInApp()
    {
        const entry = root.target.entry
        const text = root.wordShown ? root.pickedWord : root.text

        root.closeLookup(false)

        if (entry)
        {
            root.openEntryRequested(entry.headword, entry.partOfSpeech)

            return
        }

        root.lookUpRequested(text)
    }

    function searchInApp(text)
    {
        console.info("Quick Add opened every dictionary result in Words")

        root.closeLookup(false)
        root.lookUpRequested(text)
    }

    title: qsTr("Ikonika Quick Add")
    width: root.baseWidth
    height: root.targetHeight
    minimumWidth: AppMetrics.quickAddMinimumWidth
    minimumHeight: AppMetrics.quickAddMinimumHeight
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    transientParent: null
    color: "transparent"

    Component.onCompleted:
    {
        const saved = root.service.savedSize()

        if (saved.width > 0 && saved.height > 0)
        {
            root.baseWidth = Math.max(AppMetrics.quickAddMinimumWidth, saved.width)
            root.baseHeight = Math.max(AppMetrics.quickAddMinimumHeight, saved.height)
        }
    }

    function restoreSize()
    {
        root.width = Qt.binding(() => root.baseWidth)
        root.height = Qt.binding(() => root.targetHeight)
    }

    onWidthChanged:
    {
        if (Math.round(root.width) < root.minimumWidth)
        {
            root.baseWidth = root.minimumWidth
            Qt.callLater(root.restoreSize)

            return
        }

        if (Math.round(root.width) !== Math.round(root.baseWidth))
        {
            root.baseWidth = root.width
        }
    }

    onHeightChanged:
    {
        if (Math.round(root.height) < root.minimumHeight)
        {
            root.baseHeight = root.minimumHeight
            Qt.callLater(root.restoreSize)

            return
        }

        if (Math.round(root.height) !== Math.round(root.targetHeight))
        {
            root.baseHeight = root.height

            return
        }

        if (root.visible)
        {
            Qt.callLater(root.service.keepOnScreen, root)
        }
    }

    onClosing: function(event)
    {
        event.accepted = false
        root.closeLookup(true)
    }

    onActiveChanged:
    {
        if (focusGrace.running)
        {
            return
        }

        if (root.active)
        {
            root.wasActive = true

            return
        }

        if (root.wasActive && !root.pinned && !languageSwitch.visible && !nativeSwitch.visible)
        {
            root.closeLookup(false)
        }
    }

    Binding
    {
        target: root.lookup
        property: "language"
        value: root.service.language
    }

    Binding
    {
        target: root.wordLookup
        property: "language"
        value: root.service.language
    }

    Shortcut
    {
        sequence: "Ctrl+Space"
        onActivated: root.speak()
    }

    Shortcut
    {
        sequence: "Ctrl+P"
        onActivated:
        {
            root.pinned = !root.pinned
            console.info("Quick Add", root.pinned ? "pinned" : "unpinned", "by shortcut")
        }
    }

    Connections
    {
        target: root.service

        function onLookupRequested(text) { root.showSelection(text) }
        function onTypedLookupRequested() { root.showTyping() }

        function onEnabledChanged()
        {
            if (root.visible && !root.service.enabled)
            {
                root.closeLookup(false)
            }
        }
    }

    Connections
    {
        target: root.input

        function onTextChanged()
        {
            if (root.visible)
            {
                searchDelay.restart()
            }
        }

        function onSelectedTextChanged() { root.pickFromSelection() }
    }

    Connections
    {
        target: root.lookup

        function onNativeSearchChanged()
        {
            if (root.visible)
            {
                console.info("Quick Add searches in", root.lookup.nativeSearch ? "the native language" : "the language learned")
                root.refresh()
            }
        }

        function onLanguagesChanged()
        {
            if (root.visible)
            {
                console.info("Quick Add follows the language switch")
                root.refresh()
            }
        }
    }

    Timer
    {
        id: focusGrace

        interval: AppMetrics.quickAddFocusGrace
        onTriggered: root.wasActive = root.active
    }

    Timer
    {
        id: searchDelay

        interval: AppMetrics.quickAddSearchDelay
        onTriggered: root.refresh()
    }

    Rectangle
    {
        anchors.fill: parent
        radius: AppMetrics.radiusLarge
        color: AppTheme.colourPanel
        border.width: AppMetrics.borderWidth
        border.color: AppTheme.colourBorder

        Accessible.role: Accessible.Pane
        Accessible.name: root.title

        Keys.onEscapePressed: root.closeLookup(true)

        DesktopResizeFrame
        {
            window: root
        }

        ColumnLayout
        {
            anchors.fill: parent
            anchors.margins: AppMetrics.borderWidth
            spacing: 0

            Item
            {
                id: header

                Layout.fillWidth: true
                implicitHeight: AppMetrics.topBarHeight

                MouseArea
                {
                    anchors.fill: parent

                    onPressed:
                    {
                        root.service.releaseAnchor()
                        root.startSystemMove()
                    }
                }

                RowLayout
                {
                    anchors.fill: parent
                    anchors.leftMargin: AppMetrics.gapSmall
                    anchors.rightMargin: AppMetrics.gapSmall
                    spacing: AppMetrics.gapTight

                    DesktopFlagButton
                    {
                        id: languageButton

                        objectName: "quick_add_language"

                        focusPolicy: Qt.NoFocus
                        code: root.lookup.targetLanguageCode

                        Accessible.name: root.lookup.targetLanguageCode
                        Accessible.description: qsTr("Change Quick Add's learning language")

                        onClicked: languageSwitch.visible ? languageSwitch.close() : languageSwitch.open()

                        DesktopLanguagePopover
                        {
                            id: languageSwitch

                            store: root.store
                            installedOnly: true
                            heading: qsTr("Search in")
                            switchesActive: false
                            selectedCode: root.service.language || root.store.targetLanguageCode
                            onChosen: function(code) { root.service.language = code }
                            y: languageButton.height + AppMetrics.gapTight
                            width: AppMetrics.settingsControlWidth
                        }
                    }

                    DesktopIconButton
                    {
                        objectName: "quick_add_swap"

                        focusPolicy: Qt.NoFocus
                        iconName: root.reverse ? "arrow_left" : "arrow_right"
                        iconColour: AppTheme.colourMuted
                        text: qsTr("Swap languages")

                        onClicked: root.lookup.nativeSearch = !root.lookup.nativeSearch
                    }

                    DesktopLabel
                    {
                        Layout.leftMargin: AppMetrics.gapTight
                        visible: root.store.nativeLanguageCodes.length < 2
                        text: root.lookup.nativeLanguageCode
                        font.weight: Font.DemiBold
                        color: AppTheme.colourMuted
                    }

                    DesktopFlagButton
                    {
                        id: nativeButton

                        objectName: "quick_add_native_language"

                        visible: root.store.nativeLanguageCodes.length > 1
                        focusPolicy: Qt.NoFocus
                        code: root.lookup.nativeLanguageCode

                        Accessible.name: root.store.nativeLanguageName
                        Accessible.description: qsTr("Change your language")

                        onClicked: nativeSwitch.visible ? nativeSwitch.close() : nativeSwitch.open()

                        DesktopNativeLanguagePopover
                        {
                            id: nativeSwitch

                            store: root.store
                            y: nativeButton.height + AppMetrics.gapTight
                            width: AppMetrics.settingsControlWidth
                        }
                    }

                    Item
                    {
                        Layout.fillWidth: true
                    }

                    DesktopIconButton
                    {
                        objectName: "quick_add_app"

                        focusPolicy: Qt.NoFocus
                        iconName: "nav_words"
                        iconColour: AppTheme.colourMuted
                        text: qsTr("Open in Ikonika")

                        onClicked: root.openInApp()
                    }

                    DesktopSpeakButton
                    {
                        id: speakButton

                        objectName: "quick_add_listen"

                        focusPolicy: Qt.NoFocus
                        enabled: root.speechText.length > 0
                        iconColour: AppTheme.colourMuted
                        text: qsTr("Listen (Ctrl+Space)")

                        onSpeakRequested: root.lookup.speak(root.speechText)
                    }

                    DesktopIconButton
                    {
                        objectName: "quick_add_pin"

                        focusPolicy: Qt.NoFocus
                        iconName: root.pinned ? "pin_filled" : "pin"
                        iconFilled: root.pinned
                        iconColour: AppTheme.colourMuted
                        active: root.pinned
                        text: root.pinned ? qsTr("Unpin (Ctrl+P)") : qsTr("Pin (Ctrl+P)")

                        Accessible.description: qsTr("Keep Quick Add open when you click elsewhere")

                        onClicked: root.pinned = !root.pinned
                    }

                    DesktopIconButton
                    {
                        objectName: "quick_add_close"

                        focusPolicy: Qt.NoFocus
                        iconName: "close"
                        text: qsTr("Close")

                        onClicked: root.closeLookup(true)
                    }
                }

                DesktopDivider
                {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                }
            }

            Item
            {
                id: inputBlock

                Layout.fillWidth: true
                implicitHeight: queryArea.Layout.preferredHeight + AppMetrics.gapCompact * 2

                DesktopTextArea
                {
                    id: queryArea

                    objectName: "quick_add_text"

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: AppMetrics.gapCompact
                    height: Layout.preferredHeight

                    growing: true
                    submitOnReturn: true
                    fontSize: AppMetrics.fontLabel
                    accessibleName: qsTr("Word or sentence")
                    placeholderText: qsTr("Type a word or sentence")
                    Layout.preferredHeight: Math.min(queryArea.input.implicitHeight,
                                                     root.service.availableHeight(root) * AppMetrics.quickAddInputShare)

                    onAccepted: root.accept()

                    Component.onCompleted: queryArea.input.persistentSelection = true
                }
            }

            Item
            {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Flickable
                {
                    id: bodyArea

                    anchors.fill: parent
                    anchors.leftMargin: AppMetrics.gapCompact
                    anchors.rightMargin: AppMetrics.gapCompact
                    contentWidth: width
                    contentHeight: bodyColumn.implicitHeight + AppMetrics.gapMedium
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    onMovementStarted: root.revealWord = false

                    ScrollBar.vertical: bodyScrollBar

                    ColumnLayout
                    {
                        id: bodyColumn

                        width: parent.width
                        spacing: AppMetrics.gapMedium

                        DesktopLabel
                        {
                            Layout.fillWidth: true
                            Layout.leftMargin: AppMetrics.gapCompact
                            Layout.rightMargin: AppMetrics.gapCompact
                            visible: root.errorText.length > 0
                            text: root.errorText
                            color: AppTheme.colourWrong
                            wrapMode: Text.WordWrap
                        }

                        DesktopQuickAddResult
                        {
                            id: mainResult

                            Layout.fillWidth: true
                            visible: !root.reverse
                            lookup: root.lookup
                            store: root.store
                            term: root.text
                            reverse: root.reverse
                            foreignDefinitions: root.service.foreignDefinitions
                            downloadTone: root.target.addShown ? "secondary" : "primary"

                            onForeignDefinitionsChosen: function(foreign) { root.service.foreignDefinitions = foreign }
                            onDictionaryRequested: root.searchInApp(root.text)
                        }

                        DesktopDivider
                        {
                            id: wordDivider

                            Layout.fillWidth: true
                            visible: root.wordShown
                        }

                        DesktopQuickAddResult
                        {
                            id: wordResult

                            Layout.fillWidth: true
                            visible: root.wordShown
                            lookup: root.wordLookup
                            store: root.store
                            term: root.pickedWord
                            foreignDefinitions: root.service.foreignDefinitions
                            downloadTone: "secondary"

                            onForeignDefinitionsChosen: function(foreign) { root.service.foreignDefinitions = foreign }
                            onDictionaryRequested: root.searchInApp(root.pickedWord)
                            onImplicitHeightChanged: Qt.callLater(root.showWord)
                        }

                        ColumnLayout
                        {
                            Layout.fillWidth: true
                            visible: root.reverse && root.text.length > 0
                            spacing: 0

                            DesktopLabel
                            {
                                Layout.fillWidth: true
                                Layout.leftMargin: AppMetrics.gapCompact
                                visible: !mainResult.searching && root.lookup.results.length === 0
                                text: qsTr("No results found")
                                color: AppTheme.colourMuted
                            }

                            Repeater
                            {
                                model: root.reverse ? root.lookup.results : []

                                delegate: DesktopWordRow
                                {
                                    required property var modelData

                                    Layout.fillWidth: true
                                    width: bodyColumn.width
                                    word: modelData.displayWord || modelData.word
                                    translation: modelData.translation || ""
                                    verbGroup: modelData.verbGroup || ""
                                    cefrLevel: modelData.cefrLevel || ""
                                    stage: modelData.stage !== undefined ? modelData.stage : -1
                                    progress: modelData.progress ?? 0
                                    completed: !!modelData.completed

                                    onClicked: root.openForeign(modelData.word)
                                }
                            }
                        }
                    }
                }

                DesktopScrollBar
                {
                    id: bodyScrollBar

                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                }
            }

            Item
            {
                id: footer

                Layout.fillWidth: true
                implicitHeight: root.target.addShown ? addButton.implicitHeight + AppMetrics.gapCompact * 2 : 0
                visible: root.target.addShown

                DesktopButton
                {
                    id: addButton

                    objectName: "quick_add_add"

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: AppMetrics.gapCompact
                    anchors.rightMargin: AppMetrics.gapCompact
                    enabled: root.target.canAdd
                    tone: "primary"
                    large: true
                    alignHintRight: true
                    focusPolicy: Qt.NoFocus
                    iconName: "plus"
                    keyHint: qsTr("Enter")
                    text: root.target.canAdd ? qsTr("Add %1").arg(root.target.addLabel) : qsTr("Add")
                    shortText: root.target.canAdd ? root.target.addShortLabel : ""

                    Accessible.description: qsTr("Add to My Vocabulary (Enter)")

                    onClicked: root.add()
                }
            }
        }
    }
}
