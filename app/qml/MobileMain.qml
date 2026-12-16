import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts

Page
{
    id: window

    anchors.fill: parent
    focus: true

    topPadding: window.SafeArea.margins.top
    bottomPadding: window.SafeArea.margins.bottom
    leftPadding: window.SafeArea.margins.left
    rightPadding: window.SafeArea.margins.right

    /** The dictionary update is offered once a run, so a catalog reread does not raise it again. */
    property bool offeredDictionaryUpdate: false

    palette.window: AppTheme.colourPanel
    palette.windowText: AppTheme.colourText
    palette.base: AppTheme.colourPanel
    palette.text: AppTheme.colourText
    palette.button: AppTheme.colourBorder
    palette.buttonText: AppTheme.colourText
    palette.highlight: AppTheme.colourAccent
    palette.highlightedText: AppTheme.colourAccentText
    palette.mid: AppTheme.colourBorder
    palette.dark: AppTheme.colourBorder
    palette.light: AppTheme.colourMuted

    required property AppControllers controllers
    property var layoutState: ({})

    readonly property DailySessionController daily: window.controllers.daily
    readonly property TriageController triage: window.controllers.triage
    readonly property ExerciseLauncherController exerciseLauncher: window.controllers.launcher
    readonly property SentenceTrainingController sentenceTraining: window.controllers.sentenceTraining
    readonly property DiscoveryController discovery: window.controllers.discovery
    readonly property PlacementTestController placementTest: window.controllers.placementTest
    readonly property IntensiveLearningController training: window.controllers.training
    readonly property RepetitionController review: window.controllers.review

    Binding
    {
        target: window.Window.window
        when: window.Window.window !== null
        property: "color"
        value: AppTheme.colourPanel
    }

    function handleClose()
    {
        if (Qt.platform.os === "android")
        {
            if (!window.androidBack())
            {
                AppReminder.moveToBackground()
            }

            return false
        }

        if (!AppReminder.trayAvailable)
        {
            return true
        }

        window.Window.window.hide()

        return false
    }

    function androidBack()
    {
        if (lookupMobile.shown || lookupMobile.pending)
        {
            lookupMobile.close()
            return true
        }

        if (window.closeTopOverlay(window))
        {
            return true
        }

        if (window.screen === "onboarding")
        {
            const placementIntro = window.onboardingStep !== "placement"
                || (onboardingPlacement.item && onboardingPlacement.item.phase === "intro")

            if (AppOnboarding.canGoBack && placementIntro)
            {
                AppOnboarding.back()
            }

            return true
        }

        if (window.screen === "reader" && readerMobile.dismissSheet())
        {
            return true
        }

        if (window.screen === "reader" && readerMobile.reading)
        {
            readerMobile.closeBook()

            return true
        }

        if (window.screen === "decks" && decksMobile.dismissSheet())
        {
            return true
        }

        if (window.screen === "deck" && deckMobile.item && deckMobile.item.dismissSheet())
        {
            return true
        }

        if (window.screen === "dictionaryaddword" && dictionaryAddWordDialogMobile.item?.dismissSheet())
        {
            return true
        }

        if (window.screen === "addword" && addWordDialogMobile.item?.dismissSheet())
        {
            return true
        }

        if (window.screen === "vocabulary" && window.splitLayout && vocabularySplit.item?.cardPicker.visible)
        {
            vocabularySplit.item.cardPicker.close()

            return true
        }

        if (window.screen === "settings" && settingsMobile.item && settingsMobile.item.closeCategory())
        {
            return true
        }

        return window.popScreen()
    }

    function closeTopOverlay(item)
    {
        const layers = []

        for (let index = 0; index < item.children.length; ++index)
        {
            layers.push({ child: item.children[index], index: index })
        }

        layers.sort(function(first, second) { return first.child.z - second.child.z || first.index - second.index })

        for (let position = layers.length - 1; position >= 0; --position)
        {
            const child = layers[position].child

            if (!child.visible)
            {
                continue
            }

            if (window.closeTopOverlay(child))
            {
                return true
            }

            if (typeof child.closeOnBack === "function" && child.closeOnBack())
            {
                console.info("Android Back closed the overlay", child)

                return true
            }
        }

        return false
    }

    property var screenStack: [screenWalk.requested
        ? screenWalk.screens[0]
        : (AppOnboarding.required ? "onboarding" : "today")]

    readonly property string screen: window.screenStack.length > 0
        ? window.screenStack[window.screenStack.length - 1] : ""

    onScreenStackChanged:
    {
        if (window.training && !window.screenStack.includes("intensive"))
        {
            window.training.endWordSession()
        }
    }

    property int transitionDirection: 0

    readonly property bool splitLayout: AppMetrics.tabletScreen && window.availableWidth > window.availableHeight

    onSplitLayoutChanged:
    {
        const query = window.controllers.dictionary("words").query

        if (!window.splitLayout)
        {
            if (dictionaryMobile.item)
            {
                dictionaryMobile.item.searchTerm(query)
            }

            return
        }

        if (window.screen === "addword" && window.screenBelow() === "deck" && addWordDialogMobile.item
            && addWordDialogMobile.item.card)
        {
            const cardId = addWordDialogMobile.item.card.id

            console.info("Tablet turned to landscape, selecting card", cardId, "in the deck split")

            window.transitionDirection = 0
            window.screenStack = window.screenStack.slice(0, -1)
            deckMobile.item.reselect(cardId)

            return
        }

        if (window.screen === "addword" && window.screenBelow() === "vocabulary" && addWordDialogMobile.item
            && addWordDialogMobile.item.card)
        {
            const cardId = addWordDialogMobile.item.card.id

            console.info("Tablet turned to landscape, selecting card", cardId, "in the vocabulary split")

            window.transitionDirection = 0
            window.screenStack = window.screenStack.slice(0, -1)
            vocabularySplit.active = true
            vocabularySplit.item.screen.reselect(cardId)
            vocabularySplit.item.screen.select(vocabularySplit.item.screen.selectedIndex)

            return
        }

        if (window.screen === "dictionaryword" && window.screenBelow() === "dictionary" && dictionaryWordMobile.item)
        {
            const word = dictionaryWordMobile.item.word
            const partOfSpeech = dictionaryWordMobile.item.partOfSpeech

            console.info("Tablet turned to landscape, showing", word, "in the dictionary split")

            window.transitionDirection = 0
            window.screenStack = window.screenStack.slice(0, -1)
            dictionarySplit.active = true
            dictionarySplit.item.words.showWord(word, partOfSpeech)

            return
        }

        if (dictionarySplit.item)
        {
            dictionarySplit.item.words.searchTerm(query)
        }
    }

    function pushScreen(name)
    {
        window.transitionDirection = 1
        window.screenStack = window.screenStack.concat([name])
    }

    function showScreen(name)
    {
        if (window.screen !== name)
        {
            window.pushScreen(name)
        }
    }

    function replaceScreen(name)
    {
        window.transitionDirection = 0
        window.screenStack = window.screenStack.slice(0, -1).concat([name])
    }

    property bool deckLeftOpen: false

    function resetTo(name)
    {
        console.info("Tab", name, "selected from", window.screenStack.join("/"))

        if (window.screenStack[0] === "decks" && name !== "decks")
        {
            window.deckLeftOpen = window.screenStack.indexOf("deck") >= 0
        }

        if (name === "vocabulary")
        {
            window.openVocabulary("")

            return
        }

        window.transitionDirection = 0

        if (name === "decks" && window.screenStack[0] !== "decks" && window.deckLeftOpen)
        {
            console.info("Decks tab returns to the deck left open")

            window.screenStack = ["decks", "deck"]

            return
        }

        if (name === "decks")
        {
            window.deckLeftOpen = false
        }

        window.screenStack = [name]
    }

    readonly property string peekScreen: window.tabScreen(MobileTabSwipe.toTab)

    function tabScreen(name)
    {
        if (name === "decks" && window.screenStack[0] !== "decks" && window.deckLeftOpen)
        {
            return "deck"
        }

        return name
    }

    onPeekScreenChanged:
    {
        if (window.peekScreen === "dictionary" && !window.splitLayout)
        {
            dictionaryMobile.reset()

            return
        }

        if (window.peekScreen === "vocabulary")
        {
            vocabularyMobile.resetView()

            if (vocabularySplit.item)
            {
                vocabularySplit.item.screen.resetView()
            }
        }
    }

    function screenBelow()
    {
        return window.screenStack.length >= 2
            ? window.screenStack[window.screenStack.length - 2] : ""
    }

    function openLookup(word, sentence, place)
    {
        Qt.inputMethod.hide()

        const asPopup = AppMetrics.tabletScreen && place !== undefined && place !== null

        console.info("Lookup opens as", asPopup ? "popup" : "sheet")

        if (asPopup)
        {
            const origin = lookupPopupMobile.mapFromItem(null, place.left, place.top)

            lookupPopupMobile.geometry = { top: origin.y, bottom: origin.y + place.bottom - place.top, left: origin.x,
                                           right: origin.x + place.right - place.left, endX: origin.x + place.endX - place.left,
                                           endY: origin.y + place.endY - place.top, width: place.width }
            lookupPopupMobile.openFor(word, sentence)

            return
        }

        lookupMobile.openFor(word, false, sentence)
    }

    function openPendingText()
    {
        if (AppOnboarding.required)
        {
            return
        }

        const text = AppTextIntake.takePending()
        if (text.length === 0)
        {
            return
        }

        welcome.shown = false
        window.openLookup(text, "")
    }

    function captureLayoutState()
    {
        const tab = window.screenStack.length > 0 ? window.screenStack[0] : ""

        if (AppOnboarding.required || tab === "onboarding")
        {
            return {}
        }

        if (readerMobile.item)
        {
            readerMobile.item.savePosition()
        }

        const sessions = {
            intensive: "training",
            repetition: "review",
            discovery: "discovery",
            sentencesession: "sentences",
            triage: "triage",
            placement: "placement",
            flashcards: "practice",
            flip: "practice",
            correctincorrect: "practice",
            choice: "practice",
            written: "practice",
            audio: "practice",
            speedmatch: "practice"
        }
        const open = window.screenStack.filter(Screen => sessions[Screen] !== undefined)

        return {
            place: tab === "dictionary" ? "words" : tab,
            session: open.length > 0 ? sessions[open[open.length - 1]] : ""
        }
    }

    function restoreLayoutState(state)
    {
        if (AppOnboarding.required || !state.place)
        {
            return
        }

        console.info("Layout switch: restoring", state.place, state.session)

        welcome.shown = false
        if (state.place === "words")
        {
            window.dictionaryAlreadyFresh = true
            dictionaryMobile.active = true
        }

        window.resetTo(state.place === "words" ? "dictionary" : state.place)

        const exercise = window.exerciseLauncher.exercise
        const screens = {
            training: "intensive",
            review: "repetition",
            discovery: "discovery",
            sentences: "sentencesession",
            triage: "triage",
            placement: "placement",
            practice: exercise === "gap" ? "written" : exercise
        }
        const screen = screens[state.session]

        if (!screen)
        {
            return
        }

        if (screen === "triage")
        {
            triageMobile.active = true
        }

        window.pushScreen(screen)
    }

    function popScreen()
    {
        if (window.screenStack.length > 1)
        {
            window.transitionDirection = -1
            window.screenStack = window.screenStack.slice(0, -1)

            return true
        }

        if (window.screen === "today")
        {
            return false
        }

        window.resetTo("today")

        return true
    }

    property int walksRequested: (screenWalk.requested ? 1 : 0) + (navigationWalk.requested ? 1 : 0)
    property int walksFinished: 0

    onWalksFinishedChanged:
    {
        if (window.walksRequested > 0 && window.walksFinished >= window.walksRequested)
        {
            Qt.quit()
        }
    }

    ScreenWalk
    {
        id: screenWalk

        window: window

        onFinished: window.walksFinished = window.walksFinished + 1
    }

    NavigationWalk
    {
        id: navigationWalk

        window: window

        onFinished: window.walksFinished = window.walksFinished + 1
    }

    property bool vocabularyAlreadyFresh: false

    property string previousScreen: ""
    property bool dictionaryAlreadyFresh: false
    property bool deckAlreadyFresh: false

    onScreenChanged:
    {
        lookupPopupMobile.dismiss()
        window.contentItem.forceActiveFocus()

        window.refreshCurrentScreen()
        window.focusTypedScreen()

        window.previousScreen = window.screen
    }

    function focusTypedScreen()
    {
        switch (window.screen)
        {
        case "written": if (writtenMobile.item) writtenMobile.item.focusAnswer(); return
        case "audio": if (audioMobile.item) audioMobile.item.focusAnswer(); return
        }
    }

    function openDictionaryWord(word, partOfSpeech)
    {
        if (!window.splitLayout)
        {
            dictionaryWordMobile.open(word, partOfSpeech)
            window.pushScreen("dictionaryword")

            return
        }

        window.resetTo("dictionary")
        dictionarySplit.active = true
        dictionarySplit.item.words.showWord(word, partOfSpeech)
    }

    function forgetRemovedCard(cardId)
    {
        dictionaryMobile.refreshLearnedMarks()
        dictionaryWordMobile.refreshLearnedMarks()
    }

    function openVocabulary(filterKey)
    {
        vocabularyMobile.resetView()

        if (vocabularySplit.item)
        {
            vocabularySplit.item.screen.resetView()
        }

        if (filterKey.length > 0)
        {
            vocabularyMobile.vocabulary.filterKeys = [filterKey]
        }

        window.transitionDirection = 0
        window.screenStack = ["vocabulary"]
    }

    readonly property var refreshableScreens: ({
        "today": todayMobile,
        "vocabulary": vocabularyMobile,
        "decks": decksMobile,
        "deck": deckMobile,
        "dictionary": dictionaryMobile,
        "wordlist": wordListMobile,
        "reader": readerMobile
    })

    readonly property var testHooks: ({
        todayMobile: todayMobile,
        vocabularyMobile: vocabularyMobile,
        flashcardsMobile: flashcardsMobile,
        triageMobile: triageMobile,
        intensiveMobile: intensiveMobile,
        repetitionMobile: repetitionMobile,
        dictionaryMobile: dictionaryMobile,
        settingsMobile: settingsMobile,
        dictionaryWordMobile: dictionaryWordMobile,
        wordListMobile: wordListMobile,
        practiceMobile: practiceMobile,
        addWordDialogMobile: addWordDialogMobile,
        dictionaryAddWordDialogMobile: dictionaryAddWordDialogMobile
    })

    function refreshCurrentScreen()
    {
        window.store.clearLastError()

        window.daily.refresh()

        if (window.screen === "vocabulary" && window.vocabularyAlreadyFresh)
        {
            window.vocabularyAlreadyFresh = false

            return
        }

        if (window.screen === "dictionary" && window.dictionaryAlreadyFresh)
        {
            window.dictionaryAlreadyFresh = false

            return
        }

        if (window.screen === "deck" && window.deckAlreadyFresh)
        {
            window.deckAlreadyFresh = false

            return
        }

        if (window.screen === "dictionary" && window.previousScreen !== "dictionaryword"
            && window.previousScreen !== "dictionaryaddword")
        {
            dictionaryMobile.reset()

            return
        }

        const target = window.refreshableScreens[window.screen]

        if (target && typeof target.refresh === "function")
        {
            target.refresh()
        }
    }

    Component.onCompleted:
    {
        if (!window.layoutState.place && window.screen === "today")
        {
            if (repetitionMobile.hasActiveSession)
            {
                window.pushScreen("repetition")
            }
            else
            {
                const sessionKey = intensiveMobile.controller.lastActiveKey()

                if (sessionKey.length > 0 && intensiveMobile.resume(sessionKey))
                {
                    window.pushScreen("intensive")
                }
            }
        }

        window.refreshCurrentScreen()
        screenWalk.start()
        navigationWalk.start()

        const snapshotDirectory = snapshotProbe.environmentVariable("IKONIKA_SNAPSHOT_DIR")

        if (snapshotDirectory.length > 0)
        {
            snapshotProbe.serveSnapshots(window.contentItem, snapshotDirectory)
        }

        if (window.screen === "today" && window.walksRequested === 0)
        {
            welcome.shown = true
            welcome.forceActiveFocus()
        }

        if (window.layoutState.place)
        {
            window.restoreLayoutState(window.layoutState)
        }

        Qt.callLater(window.openPendingText)
    }

    readonly property SettingsStore store: SettingsStore {}

    function lookUpWord(term)
    {
        if (window.screen !== "dictionary")
        {
            window.dictionaryAlreadyFresh = true
        }

        dictionaryMobile.searchTerm(term)

        window.resetTo("dictionary")
    }

    property bool placementRetake: false

    function startTraining()
    {
        if (intensiveMobile.resume(intensiveMobile.controller.vocabularyKey))
        {
            window.pushScreen("intensive")
            return
        }

        if (window.daily.shortfall() > 0)
        {
            console.info("Train: not enough words in My Vocabulary, opening Discover")
            window.startDiscovery()

            return
        }

        if (intensiveMobile.start())
        {
            window.pushScreen("intensive")
        }
    }

    function editSessionCard(exercise)
    {
        const card = exercise ? exercise.currentCard : null

        if (!card || !card.id)
        {
            console.warn("Edit card asked with no card on screen")

            return
        }

        dictionaryAddWordDialogMobile.openForCard(exercise, card.id, card.targetWord, card.translation,
                                                  card.gender, card.partOfSpeech, card.box)
        window.pushScreen("dictionaryaddword")
    }

    property string tenseSheetTraining: ""
    property var tenseSheetTenses: []
    property var tenseSheetGroups: []

    function startFormsTraining(training)
    {
        const trainingId = window.daily.formsTrainingId(training)

        if (trainingId.length === 0)
        {
            return
        }

        if (intensiveMobile.resume(trainingId))
        {
            window.pushScreen("intensive")

            return
        }

        const tenses = window.daily.formsTenses(trainingId)

        if (tenses.length > 1)
        {
            window.tenseSheetTenses = tenses
            window.tenseSheetGroups = window.daily.verbGroups()
            window.tenseSheetTraining = trainingId

            return
        }

        window.startTenseTraining(trainingId, "present")
    }

    function refreshTenseSheet()
    {
        const tenses = window.daily.formsTenses(window.tenseSheetTraining)

        if (tenses.length > 0)
        {
            window.tenseSheetTenses = tenses
        }
    }

    Connections
    {
        target: window.daily
        enabled: window.tenseSheetTraining.length > 0

        function onFormsCountsChanged() { window.refreshTenseSheet() }
    }

    function startTenseTraining(trainingId, tense)
    {
        const cards = tense === "present" ? window.daily.collectFormsCards(trainingId)
                                          : window.daily.collectTenseCards(trainingId, tense)

        if (intensiveMobile.startWithCards(trainingId, cards))
        {
            window.pushScreen("intensive")
        }
    }

    function startWordTraining(kind, headword, tense)
    {
        const trainingId = window.daily.wordTrainingId(kind, headword, tense)

        if (trainingId.length === 0)
        {
            console.warn("No forms training for", kind, headword, tense)

            return
        }

        if (intensiveMobile.startWithCards(trainingId, window.daily.collectWordCards(kind, headword, tense)))
        {
            window.pushScreen("intensive")
        }
    }

    function startDeckTraining(userDeckId)
    {
        const key = UserDecksController.sessionKey(userDeckId)

        if (intensiveMobile.startWithCards(key, UserDecksController.collectSessionCards(userDeckId)))
        {
            window.pushScreen("intensive")

            return
        }

        toast.show(qsTr("Add more words to start a session."))
    }

    function openPractice(userDeckId)
    {
        practiceMobile.active = true
        practiceMobile.item.userDeckId = userDeckId
        window.pushScreen("practice")
    }

    function startCollectedTraining()
    {
        if (intensiveMobile.start())
        {
            window.replaceScreen("intensive")

            return
        }

        window.popScreen()
    }

    readonly property var shellScreens:
        ["today", "vocabulary", "decks", "deck", "dictionary", "wordlist", "settings", "reader"]

    readonly property bool inShell: window.shellScreens.indexOf(window.screen) >= 0

    Connections
    {
        target: AppSyncController

        function onDataMerged()
        {
            window.refreshCurrentScreen()

            AppOnboarding.refresh()
        }

        function onLocalDataChanged(replaced)
        {
            if (intensiveMobile.hasActiveSession)
            {
                intensiveMobile.controller.endSession()
            }

            if (repetitionMobile.hasActiveSession)
            {
                repetitionMobile.controller.endSession()
            }

            if (window.screen === "intensive" || window.screen === "repetition")
            {
                window.resetTo("today")
            }

            window.refreshCurrentScreen()

            AppOnboarding.refresh()
        }
    }

    Connections
    {
        target: AppOnboarding

        function onRequiredChanged()
        {
            if (!AppOnboarding.required)
            {
                if (window.screen === "onboarding")
                {
                    window.resetTo("today")
                }

                Qt.callLater(window.openPendingText)

                return
            }

            window.resetTo("onboarding")
        }
    }

    Connections
    {
        target: window.store

        function onDebugTimeChanged()
        {
            window.daily.refresh()
            todayMobile.refresh()
            vocabularyMobile.refresh()
        }

        function onLanguagesChanged()
        {
            if (intensiveMobile.hasActiveSession)
            {
                intensiveMobile.controller.endSession()
            }

            window.sentenceTraining.forgetSessions()

            if (window.screen === "intensive" || window.screen === "sentencesession" || window.screen === "discovery"
                || window.screen === "discoverpick")
            {
                window.resetTo("today")
            }
            else
            {
                window.refreshCurrentScreen()
            }

            if (window.screen === "onboarding" || window.screen === "placement")
            {
                return
            }

            if (window.placementTest.isOffered(window.store.targetLanguageCode, ""))
            {
                window.placementRetake = false
                window.pushScreen("placement")

                return
            }

            AppOnboarding.markLanguageSetUp(window.store.targetLanguageCode)
        }
    }

    Connections
    {
        target: AppLocalization

        function onLanguageChanged()
        {
            window.refreshCurrentScreen()
        }
    }

    function startExercise(exercise, reverse, cardCount, repetitionCount, filterKeys, userDeckId)
    {
        if (window.exerciseLauncher.startExercise(exercise, !!reverse,
            cardCount === undefined ? -1 : cardCount,
            repetitionCount === undefined ? -1 : repetitionCount,
            filterKeys === undefined ? [] : filterKeys,
            userDeckId === undefined ? "" : userDeckId))
        {
            window.pushScreen(exercise === "gap" ? "written" : exercise)
        }
    }

    MobileTodayScreen
    {
        id: todayMobile

        daily: window.daily
        lufiActive: window.screen === "today" && !welcome.shown

        anchors.fill: parent
        visible: false

        store: window.store
        repetition: repetitionMobile
        intensive: intensiveMobile
        sentences: window.sentenceTraining
        discovery: window.discovery
        reader: window.controllers.reader

        onIntensiveRequested: window.startTraining()
        onDiscoverRequested: window.startDiscovery()

        onRepetitionRequested:
        {
            if (repetitionMobile.startDueToday())
            {
                window.pushScreen("repetition")
            }
        }

        onSentencesRequested: window.pushScreen("sentences")
        onPracticeRequested: window.openPractice("")
        onMessageRequested: function(message) { toast.show(message) }

        onBookRequested: function(book)
        {
            console.info("Today: opening book", book.id)
            window.controllers.reader.openDocument(book.id)
            window.resetTo("reader")
        }

        onFreeBookRequested: function(book)
        {
            if (book.local)
            {
                console.info("Today: opening free book", book.id)
                window.controllers.reader.openDocument(book.id)
                window.resetTo("reader")

                return
            }

            if (window.controllers.reader.freeTransfers[book.freeId] !== undefined)
            {
                return
            }

            console.info("Today: downloading free book", book.freeId)
            window.controllers.reader.downloadFreeBook(book.freeId)
        }

        onDictionaryRequested: window.pushScreen("dictionary")
        onSettingsRequested: window.pushScreen("settings")

        onWordListRequested: function(source)
        {
            wordListMobile.open(source)
            window.pushScreen("wordlist")
        }

        onWordLookupRequested: function(term)
        {
            window.lookUpWord(term)
        }

        onTabSelected: function(key)
        {
            window.resetTo(key)
        }
    }

    Loader
    {
        id: wordListMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: false
        source: "mobile/MobileMainWordList.qml"

        function open(source)
        {
            wordListMobile.active = true
            wordListMobile.item.open(source)
        }

        function refresh()
        {
            if (wordListMobile.item)
            {
                wordListMobile.item.refresh()
            }
        }
    }

    MobileScreenLoader
    {
        id: settingsMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: true
        source: "mobile/MobileMainSettings.qml"

        onVisibleChanged: if (visible) active = true

        function refresh()
        {
            if (settingsMobile.item)
            {
                settingsMobile.item.refresh()
            }
        }
    }

    Item
    {
        id: dictionaryHost

        anchors.fill: parent
        visible: false

        Loader
        {
            id: dictionarySplit

            anchors.fill: parent
            visible: window.splitLayout
            active: false
            asynchronous: false
            source: "mobile/MobileMainDictionarySplit.qml"

            onVisibleChanged: if (visible) active = true
        }

        Loader
        {
            id: dictionaryMobile

            anchors.fill: parent
            visible: !window.splitLayout
            active: false
            asynchronous: false
            source: "mobile/MobileMainDictionary.qml"

            function reset()
            {
                dictionaryMobile.active = true
                dictionaryMobile.item.reset()

                if (dictionarySplit.item)
                {
                    dictionarySplit.item.words.openList(dictionarySplit.item.words.source)
                }
            }

            function searchTerm(term)
            {
                dictionaryMobile.active = true
                dictionaryMobile.item.searchTerm(term)

                if (dictionarySplit.item)
                {
                    dictionarySplit.item.words.searchTerm(term)
                }
            }

            function refresh()
            {
                dictionaryMobile.refreshLearnedMarks()
            }

            function refreshLearnedMarks()
            {
                if (dictionaryMobile.item)
                {
                    dictionaryMobile.item.refreshLearnedMarks()
                }

                if (dictionarySplit.item)
                {
                    dictionarySplit.item.words.refresh()
                }
            }
        }
    }

    function openWidgetSession()
    {
        if (AppOnboarding.required)
        {
            return
        }

        const session = AppHomeWidget.takePendingSession()

        if (session === "review")
        {
            window.resetTo("today")

            if (repetitionMobile.startDueToday())
            {
                window.pushScreen("repetition")
            }
        }
        else if (session === "learn")
        {
            window.resetTo("today")
            todayMobile.startFromPool()
        }
    }

    Connections
    {
        target: AppHomeWidget

        function onSessionRequested()
        {
            window.openWidgetSession()
        }
    }

    Connections
    {
        target: AppTextIntake

        function onTextArrived()
        {
            window.openPendingText()
        }
    }

    Connections
    {
        target: AppReaderIntake

        function onBookArrived()
        {
            if (AppOnboarding.required)
            {
                return
            }

            const book = AppReaderIntake.takePending()

            if (!book.path)
            {
                return
            }

            readerMobile.pendingBook = book
            window.resetTo("reader")
            readerMobile.active = true
            readerMobile.openPendingBook()
        }
    }

    Binding
    {
        target: AppReaderIntake
        property: "bookOpen"
        value: window.controllers.reader.reading
    }

    Connections
    {
        target: vocabularyMobile.vocabulary

        function onCardAdded(cardId)
        {
            if (window.screenStack[0] === "reader" && readerMobile.item)
            {
                readerMobile.item.recordAddedCard(cardId)
            }
        }
    }

    MobileScreenLoader
    {
        id: readerMobile

        anchors.fill: parent
        anchors.topMargin: readerMobile.status === Loader.Ready ? -window.topPadding : 0
        anchors.bottomMargin: readerMobile.status === Loader.Ready ? -window.bottomPadding : 0
        anchors.leftMargin: readerMobile.status === Loader.Ready ? -window.leftPadding : 0
        anchors.rightMargin: readerMobile.status === Loader.Ready ? -window.rightPadding : 0
        visible: false
        active: false
        asynchronous: true
        source: "mobile/MobileMainReader.qml"

        onVisibleChanged: if (visible) active = true

        readonly property bool reading: readerMobile.item ? readerMobile.item.reading : false

        property var pendingBook: null

        onLoaded: readerMobile.openPendingBook()

        function openPendingBook()
        {
            if (!readerMobile.item || readerMobile.pendingBook === null)
            {
                return
            }

            const book = readerMobile.pendingBook
            readerMobile.pendingBook = null
            readerMobile.item.openExternal(book.path, book.name)
        }

        function dismissSheet()
        {
            return readerMobile.item ? readerMobile.item.dismissSheet() : false
        }

        function closeBook()
        {
            if (readerMobile.item)
            {
                readerMobile.item.closeBook()
            }
        }

        function refresh()
        {
            if (readerMobile.item)
            {
                readerMobile.item.refresh()
            }
        }
    }

    Loader
    {
        id: practiceMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: false
        source: "mobile/MobileMainPractice.qml"

        onVisibleChanged:
        {
            if (practiceMobile.visible)
            {
                practiceMobile.active = true
            }
        }
    }

    Loader
    {
        id: dictionaryWordMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: false
        source: "mobile/MobileMainDictionaryWord.qml"

        property string sourceHint: ""
        property string sourceLanguage: ""

        function open(headword, partOfSpeech, searchText, hint, language)
        {
            dictionaryWordMobile.sourceHint = hint || ""
            dictionaryWordMobile.sourceLanguage = language || ""
            dictionaryWordMobile.active = true
            dictionaryWordMobile.item.controller.language = dictionaryWordMobile.sourceLanguage
            dictionaryWordMobile.item.open(headword, partOfSpeech, searchText || "")
        }

        function refreshLearnedMarks()
        {
            if (dictionaryWordMobile.item)
            {
                dictionaryWordMobile.item.refreshLearnedMarks()
            }
        }
    }

    Item
    {
        id: vocabularyHost

        anchors.fill: parent
        visible: false

        Loader
        {
            id: vocabularySplit

            anchors.fill: parent
            visible: window.splitLayout
            active: false
            asynchronous: false
            source: "mobile/MobileMainVocabularySplit.qml"

            onVisibleChanged: if (visible) active = true
            onLoaded: item.screen.resetView()
        }

        MobileVocabularyScreen
        {
            id: vocabularyMobile

            controller: window.controllers.vocabulary

            anchors.fill: parent
            visible: !window.splitLayout

            store: window.store

            onPracticeRequested: window.openPractice("")

            onAddWordRequested: window.lookUpWord("")
            onSearchRequested: window.lookUpWord("")

            onWordOpened: function(word, partOfSpeech)
            {
                dictionaryWordMobile.open(word, partOfSpeech)
                window.pushScreen("dictionaryword")
            }

            onEditWordRequested: function(cardId, word, translation, gender, partOfSpeech, box)
            {
                addWordDialogMobile.openForEdit(cardId, word, translation, gender, partOfSpeech, box)
                window.pushScreen("addword")
            }

            onCardRemoved: function(cardId) { window.forgetRemovedCard(cardId) }

            onTabSelected: function(key)
            {
                window.resetTo(key)
            }
        }
    }

    MobileScreenLoader
    {
        id: decksMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: true
        source: "mobile/MobileMainDecks.qml"

        onVisibleChanged: if (visible) active = true

        function refresh()
        {
            if (decksMobile.item)
            {
                decksMobile.item.refresh()

                return
            }

            DecksController.refresh()
            UserDecksController.refresh()
        }

        function dismissSheet()
        {
            return decksMobile.item ? decksMobile.item.dismissSheet() : false
        }
    }

    Loader
    {
        id: deckMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: false
        source: "mobile/MobileMainDeck.qml"

        function open(deckId, word)
        {
            deckMobile.active = true

            if (deckMobile.item.deckId === deckId && deckMobile.item.userDeckId.length === 0)
            {
                deckMobile.item.resetView()
                deckMobile.item.focusEntry(word ?? "")

                return
            }

            deckMobile.item.userDeckId = ""
            deckMobile.item.deckId = deckId
            deckMobile.item.focusEntry(word ?? "")
            window.deckAlreadyFresh = true
        }

        function openUser(userDeckId)
        {
            deckMobile.active = true

            if (deckMobile.item.userDeckId === userDeckId)
            {
                deckMobile.item.resetView()

                return
            }

            deckMobile.item.deckId = 0
            deckMobile.item.userDeckId = userDeckId
            window.deckAlreadyFresh = true
        }

        function refresh()
        {
            if (deckMobile.item)
            {
                deckMobile.item.refresh()
            }
        }
    }

    Loader
    {
        id: triageMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: false
        source: "mobile/MobileMainTriage.qml"

        function start(wantedCount)
        {
            triageMobile.active = true

            return triageMobile.item.start(wantedCount)
        }

        function startDeck(deckId)
        {
            triageMobile.active = true

            return triageMobile.item.controller.startDeck(deckId)
        }
    }

    // A session starts on the controller; the screen is built only once it is shown.
    Loader
    {
        id: repetitionMobile

        readonly property RepetitionController controller: window.review
        readonly property bool hasActiveSession: window.review.hasActiveSession

        signal done()

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: false
        source: "mobile/MobileMainRepetition.qml"

        onVisibleChanged: if (visible) active = true

        onDone:
        {
            AppReminder.syncDailyProgress()
            vocabularyMobile.refresh()
            window.popScreen()
        }

        function startDueToday()
        {
            return window.review.startDueToday()
        }
    }

    Loader
    {
        id: addWordDialogMobile

        anchors.fill: parent
        visible: false
        z: 50
        active: false
        asynchronous: false
        source: "mobile/MobileMainAddWordDialog.qml"

        function openForEdit(cardId, word, translation, gender, partOfSpeech, box)
        {
            addWordDialogMobile.active = true
            addWordDialogMobile.item.openForEdit(cardId, word, translation, gender, partOfSpeech, box)
        }
    }

    Loader
    {
        id: dictionaryAddWordDialogMobile

        anchors.fill: parent
        visible: false
        z: 50
        active: false
        asynchronous: false
        source: "mobile/MobileMainDictionaryAddWordDialog.qml"

        function openWith(word, translation, partOfSpeech, meaningGist, hint, language, customAdd)
        {
            dictionaryAddWordDialogMobile.active = true
            dictionaryAddWordDialogMobile.item.controller = vocabularyMobile.vocabulary
            dictionaryAddWordDialogMobile.item.openWith(word, translation, partOfSpeech || "", meaningGist || "", hint || "",
                                                        language || "", !!customAdd)
        }

        function openInDeck()
        {
            dictionaryAddWordDialogMobile.active = true
            dictionaryAddWordDialogMobile.item.controller = deckMobile.item.vocabulary
            dictionaryAddWordDialogMobile.item.openWith("", "", "", "", "", "")
            window.pushScreen("dictionaryaddword")
        }

        function openDeckWord(card)
        {
            dictionaryAddWordDialogMobile.active = true
            dictionaryAddWordDialogMobile.item.controller = deckMobile.item.vocabulary
            dictionaryAddWordDialogMobile.item.openWith(card.targetWord, card.translation, card.partOfSpeech, card.gist || "", "", "")
            window.pushScreen("dictionaryaddword")
        }

        function openForCard(exercise, cardId, word, translation, gender, partOfSpeech, box)
        {
            dictionaryAddWordDialogMobile.active = true
            dictionaryAddWordDialogMobile.item.controller = exercise
            dictionaryAddWordDialogMobile.item.openForEdit(
                cardId, word, translation, gender, partOfSpeech, box)
        }

        function openForEdit(cardId, word, translation, gender, partOfSpeech, box, language)
        {
            dictionaryAddWordDialogMobile.active = true
            dictionaryAddWordDialogMobile.item.controller = vocabularyMobile.vocabulary
            dictionaryAddWordDialogMobile.item.openForEdit(
                cardId, word, translation, gender, partOfSpeech, box, language)
        }
    }

    MobileScreenLoader
    {
        id: flashcardsMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: true
        source: "mobile/MobileMainFlashcards.qml"

        onVisibleChanged: if (visible) active = true
    }

    MobileScreenLoader
    {
        id: flipMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: true
        source: "mobile/MobileMainFlip.qml"

        onVisibleChanged: if (visible) active = true
    }

    MobileScreenLoader
    {
        id: correctIncorrectMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: true
        source: "mobile/MobileMainCorrectIncorrect.qml"

        onVisibleChanged: if (visible) active = true
    }

    MobileScreenLoader
    {
        id: choiceMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: true
        source: "mobile/MobileMainChoice.qml"

        onVisibleChanged: if (visible) active = true
    }

    MobileScreenLoader
    {
        id: writtenMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: true
        source: "mobile/MobileMainWritten.qml"

        onVisibleChanged:
        {
            if (!visible)
            {
                return
            }

            active = true

            if (item)
            {
                item.focusAnswer()
            }
        }

        onLoaded: if (writtenMobile.visible) item.focusAnswer()
    }

    MobileScreenLoader
    {
        id: audioMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: true
        source: "mobile/MobileMainAudio.qml"

        onVisibleChanged:
        {
            if (!visible)
            {
                return
            }

            active = true

            if (item)
            {
                item.focusAnswer()
            }
        }

        onLoaded: if (audioMobile.visible) item.focusAnswer()
    }

    MobileScreenLoader
    {
        id: speedmatchMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: true
        source: "mobile/MobileMainSpeedmatch.qml"

        onVisibleChanged: if (visible) active = true
    }

    function startDiscovery()
    {
        if (!DecksController.categorised)
        {
            console.info("Discover: blocked,", DecksController.discoverBlockedReason)
            toast.show(DecksController.discoverBlockedReason)

            return
        }

        if (window.discovery.hasActiveSession)
        {
            console.info("Discover: continuing the unfinished round")
            window.pushScreen("discovery")

            return
        }

        window.pushScreen("discoverpick")
    }

    function startDiscoveryDecks(deckIds)
    {
        window.discovery.saveDecks(deckIds)

        if (!window.discovery.startDecks(deckIds))
        {
            toast.show(qsTr("You've already saved or marked as known every word in these decks."))

            return
        }

        window.replaceScreen("discovery")
    }

    function startDeckDiscovery(deckId)
    {
        if (!window.discovery.startDeck(deckId))
        {
            toast.show(qsTr("You've already saved or marked as known every word in this deck."))

            return
        }

        window.pushScreen("discovery")
    }

    Loader
    {
        id: discoverPickMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: false
        source: "mobile/MobileMainDiscoverPick.qml"

        onVisibleChanged:
        {
            if (!visible)
            {
                return
            }

            active = true
            discoverPickMobile.item.restoreSaved()
        }
    }

    Loader
    {
        id: discoveryMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: false
        source: "mobile/MobileMainDiscovery.qml"

        onVisibleChanged: if (visible) active = true
    }

    Loader
    {
        id: sentenceTrainingMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: false
        source: "mobile/MobileMainSentenceTraining.qml"

        onVisibleChanged: if (visible) active = true
    }

    Loader
    {
        id: sentenceSessionMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: false
        source: "mobile/MobileMainSentenceSession.qml"

        onVisibleChanged: if (visible) active = true
    }

    // A session starts on the controller; the screen is built only once it is shown.
    Loader
    {
        id: intensiveMobile

        readonly property IntensiveLearningController controller: window.training
        readonly property bool hasActiveSession: window.training.hasActiveSession

        signal done()

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: false
        source: "mobile/MobileMainIntensive.qml"

        onVisibleChanged: if (visible) active = true

        onDone:
        {
            AppReminder.syncDailyProgress()
            vocabularyMobile.refresh()

            window.popScreen()
        }

        function resume(sessionKey)
        {
            return window.training.resume(sessionKey)
        }

        function start()
        {
            if (window.training.resume(window.training.vocabularyKey))
            {
                return true
            }

            return window.training.startCards(window.training.vocabularyKey, window.daily.collectSessionCards())
        }

        function startWithCards(sessionKey, cardIds)
        {
            if (window.training.resume(sessionKey))
            {
                return true
            }

            return window.training.startCards(sessionKey, cardIds)
        }
    }

    MobileScreenMotion { target: todayMobile; screenName: "today"; router: window; peeking: window.peekScreen === "today" }
    MobileScreenMotion { target: wordListMobile; screenName: "wordlist"; router: window }
    MobileScreenMotion { target: settingsMobile; screenName: "settings"; router: window }
    MobileScreenMotion { target: dictionaryHost; screenName: "dictionary"; router: window; peeking: window.peekScreen === "dictionary" }
    MobileScreenMotion { target: readerMobile; screenName: "reader"; router: window; peeking: window.peekScreen === "reader" }

    readonly property var studySessions: ({
        intensive: window.training,
        repetition: window.review,
        sentencesession: window.sentenceTraining,
        discovery: window.discovery,
        triage: window.triage,
        placement: null,
        flashcards: window.exerciseLauncher.activeController,
        flip: window.exerciseLauncher.activeController,
        correctincorrect: window.exerciseLauncher.activeController,
        choice: window.exerciseLauncher.activeController,
        written: window.exerciseLauncher.activeController,
        audio: window.exerciseLauncher.activeController,
        speedmatch: window.exerciseLauncher.activeController
    })

    StudyActivity
    {
        active: window.studySessions[window.screen] !== undefined
        session: window.studySessions[window.screen] || null
    }

    StudyActivity
    {
        active: window.screen === "reader" && readerMobile.reading
        idleLimit: 180
    }
    MobileScreenMotion { target: practiceMobile; screenName: "practice"; router: window }
    MobileScreenMotion { target: dictionaryWordMobile; screenName: "dictionaryword"; router: window }
    MobileScreenMotion { target: vocabularyHost; screenName: "vocabulary"; router: window; peeking: window.peekScreen === "vocabulary" }
    MobileScreenMotion { target: decksMobile; screenName: "decks"; router: window; peeking: window.peekScreen === "decks" }
    MobileScreenMotion { target: deckMobile; screenName: "deck"; router: window; peeking: window.peekScreen === "deck" }
    MobileScreenMotion { target: triageMobile; screenName: "triage"; router: window }
    MobileScreenMotion { target: discoverPickMobile; screenName: "discoverpick"; router: window }
    MobileScreenMotion { target: discoveryMobile; screenName: "discovery"; router: window }
    MobileScreenMotion { target: repetitionMobile; screenName: "repetition"; router: window }
    MobileScreenMotion { target: addWordDialogMobile; screenName: "addword"; router: window }
    MobileScreenMotion { target: dictionaryAddWordDialogMobile; screenName: "dictionaryaddword"; router: window }
    MobileScreenMotion { target: flashcardsMobile; screenName: "flashcards"; router: window }
    MobileScreenMotion { target: flipMobile; screenName: "flip"; router: window }
    MobileScreenMotion { target: correctIncorrectMobile; screenName: "correctincorrect"; router: window }
    MobileScreenMotion { target: choiceMobile; screenName: "choice"; router: window }
    MobileScreenMotion { target: writtenMobile; screenName: "written"; router: window }
    MobileScreenMotion { target: audioMobile; screenName: "audio"; router: window }
    MobileScreenMotion { target: speedmatchMobile; screenName: "speedmatch"; router: window }
    MobileScreenMotion { target: sentenceTrainingMobile; screenName: "sentences"; router: window }
    MobileScreenMotion { target: sentenceSessionMobile; screenName: "sentencesession"; router: window }
    MobileScreenMotion { target: intensiveMobile; screenName: "intensive"; router: window }
    MobileScreenMotion { target: placementMobile; screenName: "placement"; router: window }

    UiProbe
    {
        id: snapshotProbe
    }

    Loader
    {
        id: placementMobile

        anchors.fill: parent
        visible: false
        active: false
        asynchronous: false
        source: "mobile/MobileMainPlacement.qml"

        onVisibleChanged: if (visible) active = true
    }

    readonly property bool onboardingActive: window.screen === "onboarding"
    readonly property string onboardingStep: AppSyncController.restoring ? "restore" : AppOnboarding.step

    Loader
    {
        anchors.fill: parent
        z: 60
        active: false
        visible: window.onboardingActive && window.onboardingStep === "speak"
        source: "mobile/MobileMainOnboardingSpeak.qml"

        onVisibleChanged: if (visible) active = true
        Component.onCompleted: if (visible) active = true
    }

    Loader
    {
        anchors.fill: parent
        z: 60
        active: false
        visible: window.onboardingActive && window.onboardingStep === "signin"
        source: "mobile/MobileMainOnboardingSignIn.qml"

        onVisibleChanged: if (visible) active = true
        Component.onCompleted: if (visible) active = true
    }

    Loader
    {
        anchors.fill: parent
        z: 60
        active: false
        visible: window.onboardingActive && window.onboardingStep === "learn"
        source: "mobile/MobileMainOnboardingLearn.qml"

        onVisibleChanged: if (visible) active = true
        Component.onCompleted: if (visible) active = true
    }

    Loader
    {
        anchors.fill: parent
        z: 60
        active: false
        visible: window.onboardingActive && window.onboardingStep === "daily"
        source: "mobile/MobileMainOnboardingDaily.qml"

        onVisibleChanged: if (visible) active = true
        Component.onCompleted: if (visible) active = true
    }

    Loader
    {
        anchors.fill: parent
        z: 60
        active: false
        visible: window.onboardingActive && window.onboardingStep === "intensity"
        source: "mobile/MobileMainOnboardingIntensity.qml"

        onVisibleChanged: if (visible) active = true
        Component.onCompleted: if (visible) active = true
    }

    Loader
    {
        id: onboardingPlacement

        anchors.fill: parent
        z: 60
        active: false
        visible: window.onboardingActive && window.onboardingStep === "placement"
        source: "mobile/MobileMainOnboardingPlacement.qml"

        onVisibleChanged: if (visible) active = true
        Component.onCompleted: if (visible) active = true
    }

    Loader
    {
        anchors.fill: parent
        z: 60
        active: visible
        visible: window.onboardingActive && window.onboardingStep === "restore"

        sourceComponent: MobileOnboardingRestoreScreen {}
    }

    Loader
    {
        anchors.fill: parent
        z: 60
        active: false
        visible: window.onboardingActive && window.onboardingStep === "download"
        source: "mobile/MobileMainOnboardingDownload.qml"

        onVisibleChanged: if (visible) active = true
        Component.onCompleted: if (visible) active = true
    }

    MobileSheetLoader
    {
        anchors.fill: parent
        z: 70
        open: window.tenseSheetTraining.length > 0

        sourceComponent: MobileTenseSheet
        {
            tenses: window.tenseSheetTenses
            groups: window.tenseSheetGroups

            onDismissed: window.tenseSheetTraining = ""

            onGroupToggled: function(group, selected)
            {
                window.daily.setVerbGroupSelected(group, selected)
                window.tenseSheetGroups = window.daily.verbGroups()
                window.refreshTenseSheet()
            }

            onChosen: function(tense)
            {
                const trainingId = window.tenseSheetTraining

                window.tenseSheetTraining = ""
                window.startTenseTraining(trainingId, tense)
            }
        }
    }

    Loader
    {
        id: dictionaryUpdateSheet

        anchors.fill: parent
        z: 70
        active: false
        asynchronous: false
        source: "mobile/MobileMainDictionaryUpdateSheet.qml"

        function offer()
        {
            dictionaryUpdateSheet.active = true
            dictionaryUpdateSheet.item.offer()
        }
    }

    Connections
    {
        target: AppCatalog

        function onCatalogChanged()
        {
            if (window.screen === "onboarding" || window.offeredDictionaryUpdate)
            {
                return
            }

            if (Object.keys(AppCatalog.dictionaryUpdate).length === 0)
            {
                return
            }

            window.offeredDictionaryUpdate = true

            dictionaryUpdateSheet.offer()
        }
    }

    WelcomeScreen
    {
        id: welcome

        objectName: "welcome"

        anchors.fill: parent
        z: 90
        shown: false

        name: AppSyncController.accountName.split(" ")[0] || ""
        reviewCount: todayMobile.dueCount
        newCount: todayMobile.wordsLeftForGoal

        onFinished: console.info("Welcome screen finished")
    }

    MobileLookupSheet
    {
        id: lookupMobile

        lookup: window.controllers.dictionary("lookup")

        anchors.fill: parent

        onAddWordRequested: function(word, translation, partOfSpeech, hint, customAdd)
        {
            dictionaryAddWordDialogMobile.openWith(word, translation, partOfSpeech, "", hint, "", customAdd)
            window.showScreen("dictionaryaddword")
        }

        onEntryOpened: function(headword, partOfSpeech, hint)
        {
            dictionaryWordMobile.open(headword, partOfSpeech, "", hint)
            window.showScreen("dictionaryword")
        }
    }

    MouseArea
    {
        anchors.fill: parent
        z: 54
        enabled: lookupPopupMobile.open
        visible: lookupPopupMobile.open

        onClicked: lookupPopupMobile.dismiss()
    }

    MobileReaderTranslation
    {
        id: lookupPopupMobile

        anchors.fill: parent
        z: 55

        contextLookup: window.controllers.dictionary("lookupContext")
        lookup: window.controllers.dictionary("lookupTranslation")

        onAddWordRequested: function(word, translation, partOfSpeech, hint)
        {
            lookupPopupMobile.dismiss()
            dictionaryAddWordDialogMobile.openWith(word, translation, partOfSpeech, "", hint)
            window.showScreen("dictionaryaddword")
        }

        onDictionaryRequested: function(word)
        {
            lookupPopupMobile.dismiss()
            dictionaryWordMobile.open(word, "", "", lookupPopupMobile.sentence)
            window.showScreen("dictionaryword")
        }
    }

    MobileToast
    {
        id: toast

        anchors.bottomMargin: AppMetrics.buttonHeightLarge + (AppMetrics.contentPadding * 3)
        duration: 6000
        z: 100
    }

    Connections
    {
        target: AppPackageDownloader

        function onPackageInstalled(id)
        {
            if (window.screen === "onboarding")
            {
                return
            }

            toast.show(qsTr("%1 is ready.").arg(AppCatalog.describePackage(id)))
        }

        function onPackageFailed(id, error)
        {
            if (window.screen === "onboarding")
            {
                return
            }

            toast.show(qsTr("Couldn't install %1.").arg(AppCatalog.describePackage(id)))
        }
    }

}
