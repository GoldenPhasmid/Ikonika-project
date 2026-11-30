import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Window

Page
{
    id: window

    anchors.fill: parent
    focus: true

    readonly property var hostWindow: window.Window.window

    required property AppControllers controllers
    property var layoutState: ({})

    readonly property DailySessionController daily: window.controllers.daily
    readonly property IntensiveLearningController training: window.controllers.training
    readonly property RepetitionController review: window.controllers.review
    readonly property TriageController triage: window.controllers.triage
    readonly property SentenceTrainingController sentenceTraining: window.controllers.sentenceTraining
    readonly property DiscoveryController discovery: window.controllers.discovery
    readonly property PlacementTestController placementTest: window.controllers.placementTest
    readonly property ExerciseLauncherController launcher: window.controllers.launcher

    topPadding: window.immersive ? 0 : window.SafeArea.margins.top
    bottomPadding: window.immersive ? 0 : window.SafeArea.margins.bottom
    leftPadding: window.immersive ? 0 : window.SafeArea.margins.left
    rightPadding: window.immersive ? 0 : window.SafeArea.margins.right

    font.family: AppMetrics.fontFamily
    font.pixelSize: AppMetrics.fontBody

    palette.window: AppTheme.colourPanel
    palette.windowText: AppTheme.colourText
    palette.base: AppTheme.colourPanel
    palette.text: AppTheme.colourText
    palette.button: AppTheme.colourPanel
    palette.buttonText: AppTheme.colourText
    palette.highlight: AppTheme.colourAccent
    palette.highlightedText: AppTheme.colourAccentText
    palette.mid: AppTheme.colourBorder
    palette.dark: AppTheme.colourBorder
    palette.light: AppTheme.colourMuted
    palette.toolTipBase: AppTheme.colourText
    palette.toolTipText: AppTheme.colourPanel
    palette.placeholderText: AppTheme.colourMuted

    Binding
    {
        target: window.hostWindow
        when: window.hostWindow !== null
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

        window.hostWindow.hide()

        return false
    }

    function androidBack()
    {
        if (window.onboarding)
        {
            return false
        }

        if (window.activeMorph.morphing)
        {
            return true
        }

        if (window.inSessionScreen)
        {
            if (sessionScreen.explainOpen)
            {
                sessionScreen.closeExplanation()

                return true
            }

            sessionScreen.askToLeave()

            return true
        }

        if (window.session.length > 0)
        {
            window.leaveSession()

            return true
        }

        if (window.discoverPicking)
        {
            window.showDiscoverPick(false, true)

            return true
        }

        if (window.screen === "reader" && readerScreen.dismiss())
        {
            return true
        }

        if (window.screen === "reader" && readerScreen.reading)
        {
            readerScreen.closeBook()

            return true
        }

        if (window.screen === "decks" && decksScreen.deckOpen)
        {
            decksScreen.closeDeck()

            return true
        }

        return false
    }

    readonly property SettingsStore store: SettingsStore {}

    Loader
    {
        active: quickLookupService !== null

        sourceComponent: Component
        {
            DesktopQuickLookup
            {
                lookup: window.controllers.dictionary("quickLookup")
                wordLookup: window.controllers.dictionary("quickLookupWord")

                service: quickLookupService
                vocabulary: vocabularyScreen.vocabulary
                store: window.store

                onOpenEntryRequested: function(word, partOfSpeech)
                {
                    window.hostWindow.showMaximized()
                    window.hostWindow.raise()
                    window.hostWindow.requestActivate()
                    window.openDictionary(word, partOfSpeech)
                }

                onLookUpRequested: function(text)
                {
                    window.hostWindow.showMaximized()
                    window.hostWindow.raise()
                    window.hostWindow.requestActivate()
                    window.lookUpWord(text)
                }
            }
        }
    }

    property string destination: "today"
    property string session: ""
    property string suspendedSession: ""
    property bool placementRetake: false
    property bool discoverPicking: false
    property real discoverShift: 0
    function openWelcome()
    {
        if (window.onboarding || window.walksRequested !== 0 || dictionaryBenchmark.requested || window.screen !== "today")
        {
            return
        }

        todayScreen.refresh()
        welcome.shown = true
        welcome.forceActiveFocus()
    }

    function captureLayoutState()
    {
        if (window.onboarding)
        {
            return {}
        }

        readerScreen.savePosition()

        return { place: window.destination, session: window.session }
    }

    function restoreLayoutState(state)
    {
        if (window.onboarding || !state.place)
        {
            return
        }

        console.info("Layout switch: restoring", state.place, state.session)

        welcome.shown = false
        window.navigate(state.place)

        if (state.session.length > 0)
        {
            window.enterSession(state.session)
        }
    }

    property string sessionOrigin: ""
    property Item morphSource: null
    property Item morphSurface: null
    property string returnOrigin: ""
    readonly property string deckOrigin: "deck:"

    readonly property bool onboarding: AppOnboarding.required
    readonly property bool focusMode: window.session.length > 0 || window.onboarding
    readonly property bool inSessionScreen: !window.onboarding && window.opensSessionScreen(window.session)
    readonly property bool immersive: window.screen === "reader" && readerScreen.immersive
    readonly property bool readingBook: window.screen === "reader" && readerScreen.readable
    property int visibilityBeforeFullScreen: Window.Windowed

    readonly property var sessions: ({
        "training": window.training,
        "review": window.review,
        "sentences": window.sentenceTraining,
        "practice": practice,
        "discovery": window.discovery
    })

    readonly property var activeSession: window.sessions[window.session] || null

    readonly property DesktopScreenMorph activeMorph: triageScreen.morph.morphing ? triageScreen.morph : sessionScreen.morph

    readonly property string screen: window.focusMode && !window.activeMorph.morphing ? window.session : window.destination

    readonly property var pageOrder: topBar.destinations.map(Item => Item.key).concat(["settings"])
    readonly property bool sliding: slideAnimation.running
    property string shownPage: ""
    property string slideFrom: ""
    property string slideTo: ""
    property real slideFromStart: 0
    property real slideFromEnd: 0
    property real slideToStart: 0
    property real slideProgress: 1

    readonly property var crumbs:
    {
        if (window.destination === "vocabulary")
        {
            return [qsTr("My Vocabulary")]
        }

        if (window.destination === "decks")
        {
            return decksScreen.deckOpen ? [qsTr("Decks"), decksScreen.deckName] : [qsTr("Decks")]
        }

        if (window.destination === "words")
        {
            return window.suspendedSession.length > 0 ? [window.suspendedTitle(), qsTr("Words")] : [qsTr("Words")]
        }

        if (window.destination === "reader")
        {
            return readerScreen.reading ? [qsTr("Library"), readerScreen.currentTitle] : [qsTr("Library")]
        }

        if (window.destination === "settings")
        {
            return [qsTr("Settings")]
        }

        if ((window.discoverPicking || window.activeMorph.morphing && window.discoverShift > 0) && discoverPick.item)
        {
            return discoverPick.item.category.length > 0 ? [qsTr("Today"), qsTr("Discover"), discoverPick.item.category]
                                                         : [qsTr("Today"), qsTr("Discover")]
        }

        return [qsTr("Today")]
    }

    readonly property var testHooks: ({
        today: todayScreen,
        vocabulary: vocabularyScreen,
        decks: decksScreen,
        words: wordsScreen,
        reader: readerScreen,
        settings: settingsScreen,
        session: sessionScreen,
        training: window.training,
        review: window.review,
        triage: triageScreen,
        sentences: window.sentenceTraining,
        practice: practice,
        wordDialog: wordDialog
    })

    function navigate(key)
    {
        if (key === "account")
        {
            window.navigate("settings")
            settingsScreen.open("account")

            return
        }

        window.suspendedSession = ""
        window.showDiscoverPick(false, key === window.destination)
        window.destination = key

        if (key === "vocabulary")
        {
            vocabularyScreen.resetView()
        }

        if (key === "decks")
        {
            decksScreen.closeDeck()
        }

        if (key === "words")
        {
            wordsScreen.setLanguage("")
        }

        window.refreshCurrentScreen()
    }

    function openPendingBook()
    {
        if (window.onboarding)
        {
            return
        }

        const book = AppReaderIntake.takePending()
        if (!book.path)
        {
            return
        }

        window.session = ""
        window.navigate("reader")
        readerScreen.openPath(book.path)
    }

    onOnboardingChanged: Qt.callLater(window.openPendingBook)

    Connections
    {
        target: AppReaderIntake
        function onBookArrived() { window.openPendingBook() }
    }

    Binding
    {
        target: AppReaderIntake
        property: "bookOpen"
        value: window.controllers.reader.reading
    }

    function pageShown(key)
    {
        return window.screen === key || (window.sliding && key === window.slideFrom)
    }

    function pageOffset(key)
    {
        if (!window.sliding)
        {
            return 0
        }

        if (key === window.slideTo)
        {
            return window.slideToStart * (1 - window.slideProgress)
        }

        if (key === window.slideFrom)
        {
            return window.slideFromStart + (window.slideFromEnd - window.slideFromStart) * window.slideProgress
        }

        return 0
    }

    function slidePages()
    {
        const previous = window.shownPage
        const from = window.pageOrder.indexOf(previous)
        const to = window.pageOrder.indexOf(window.screen)

        window.shownPage = window.screen

        if (from < 0 || to < 0 || from === to || AppMetrics.motionPage <= 0)
        {
            slideAnimation.stop()

            return
        }

        const direction = to > from ? 1 : -1
        const fromStart = window.pageOffset(previous)
        const toStart = window.sliding && window.screen === window.slideFrom ? window.pageOffset(window.screen)
                                                                             : direction * pages.width

        slideAnimation.stop()
        window.slideFrom = previous
        window.slideTo = window.screen
        window.slideFromStart = fromStart
        window.slideFromEnd = -direction * pages.width
        window.slideToStart = toStart
        window.slideProgress = 0
        slideAnimation.start()
    }

    onScreenChanged: window.slidePages()

    function resetTo(name)
    {
        window.session = ""
        window.navigate(name === "dictionary" ? "words" : name)
    }

    function openVocabulary(filterKey)
    {
        window.navigate("vocabulary")
        vocabularyScreen.vocabulary.filterKeys = [filterKey]
    }

    function openWordList(source)
    {
        window.navigate("words")
        wordsScreen.openList(source)
    }

    function openDictionaryFromSession(word, partOfSpeech)
    {
        const suspended = window.session

        window.session = ""
        window.navigate("words")
        window.suspendedSession = suspended
        wordsScreen.showWord(word, partOfSpeech)
    }

    function openDictionary(word, partOfSpeech)
    {
        if (window.session.length > 0)
        {
            window.openDictionaryFromSession(word, partOfSpeech)

            return
        }

        if (window.screen !== "words")
        {
            window.navigate("words")
        }

        wordsScreen.showWord(word, partOfSpeech)
    }

    function suspendedTitle()
    {
        switch (window.suspendedSession)
        {
        case "triage": return qsTr("New words")
        case "review": return qsTr("Review")
        case "sentences": return qsTr("Sentences")
        case "practice": return qsTr("Practice")
        }

        return qsTr("Learning")
    }

    function resumeSuspendedSession()
    {
        const suspended = window.suspendedSession

        window.suspendedSession = ""
        window.enterSession(suspended)
    }

    function lookUpWord(term, language)
    {
        window.navigate("words")
        wordsScreen.searchTerm(term, language || "")
        wordsScreen.focusSearch()
    }

    function focusSearch()
    {
        if (window.focusMode)
        {
            return
        }

        if (window.screen === "vocabulary")
        {
            vocabularyScreen.focusSearch()

            return
        }

        if (window.readingBook)
        {
            readerScreen.toggleLookup()

            return
        }

        if (window.screen === "reader" && !readerScreen.reading)
        {
            readerScreen.focusSearch()

            return
        }

        if (window.screen === "decks" && !decksScreen.deckOpen)
        {
            decksScreen.focusSearch()

            return
        }

        window.navigate("words")
        wordsScreen.focusSearch()
    }

    function createItem()
    {
        if (window.focusMode)
        {
            return
        }

        if (window.screen === "vocabulary")
        {
            window.addWordToVocabulary()

            return
        }

        if (window.screen === "decks" && decksScreen.userDeckId.length > 0)
        {
            window.addWordToDeck()

            return
        }

        if (window.screen === "words")
        {
            window.addWord(wordsScreen.term, "", "")

            return
        }

        if (window.screen === "reader" && !readerScreen.reading)
        {
            readerScreen.openBook()
        }
    }

    function addWord(word, translation, partOfSpeech, meaningGist, hint, language)
    {
        wordDialog.controller = vocabularyScreen.vocabulary
        wordDialog.openWith(word, translation, partOfSpeech, meaningGist || "", hint || "", language || "")
    }

    function addWordToVocabulary()
    {
        wordDialog.controller = vocabularyScreen.vocabulary
        wordDialog.openWith("", "", "")
    }

    function addWordToDeck()
    {
        wordDialog.controller = decksScreen.vocabulary
        wordDialog.openWith("", "", "")
    }

    function editWord(controller, cardId, word, translation, gender, partOfSpeech, box, language)
    {
        wordDialog.controller = controller
        wordDialog.openForEdit(cardId, word, translation, gender, partOfSpeech, box, language)
    }

    function refreshCurrentScreen(keepWordsScreen)
    {
        window.store.clearLastError()
        window.daily.refresh()

        if (window.screen === "today")
        {
            todayScreen.refresh()
        }
        else if (window.screen === "vocabulary")
        {
            vocabularyScreen.refresh()
        }
        else if (window.screen === "decks")
        {
            decksScreen.refresh()
        }
        else if (window.screen === "words" && !keepWordsScreen)
        {
            wordsScreen.refresh()
        }
        else if (window.screen === "reader")
        {
            readerScreen.refresh()
        }
    }

    function opensSessionScreen(kind)
    {
        return kind.length > 0 && kind !== "triage" && kind !== "placement"
    }

    function morphFor(kind)
    {
        if (window.opensSessionScreen(kind))
        {
            return sessionScreen.morph
        }

        return kind === "triage" ? triageScreen.morph : null
    }

    function startFrom(origin, source, surface, start)
    {
        window.sessionOrigin = origin
        window.morphSource = source
        window.morphSurface = surface

        start()

        window.sessionOrigin = ""
        window.morphSource = null
        window.morphSurface = null
    }

    function startFromTile(origin, start)
    {
        const tile = todayScreen.sessionTile(origin)

        window.startFrom(origin, tile, tile ? tile.background : null, start)
    }

    function startFromDeck(deckId, face)
    {
        window.startFrom(window.deckOrigin + deckId, face, face, function() { window.startDeckDiscovery(deckId) })
    }

    function returnTarget()
    {
        if (window.destination === "today")
        {
            const tile = todayScreen.sessionTile(window.returnOrigin)

            return tile ? { item: tile, surface: tile.background } : null
        }

        if (window.destination === "decks" && window.returnOrigin.startsWith(window.deckOrigin))
        {
            const face = decksScreen.deckFace(Number(window.returnOrigin.slice(window.deckOrigin.length)))

            return face ? { item: face, surface: face } : null
        }

        return null
    }

    function enterSession(kind)
    {
        window.returnOrigin = window.session === "triage" ? window.returnOrigin : window.sessionOrigin

        const morph = window.morphFor(kind)

        if (morph)
        {
            morph.prepareIn(window.morphSource, window.morphSurface)
        }

        window.session = kind

        if (morph && morph.morphing)
        {
            console.info("Session", kind, "opens from", window.sessionOrigin)
            Qt.callLater(morph.startIn)
        }
    }

    function leaveSession()
    {
        if (window.activeMorph.morphing)
        {
            return
        }

        AppReminder.syncDailyProgress()

        const morph = window.onboarding ? null : window.morphFor(window.session)
        const target = morph ? window.returnTarget() : null

        if (target && morph.ready)
        {
            const refreshOnLanding = window.destination === "decks"

            console.info("Session", window.session, "closes into", window.returnOrigin)
            morph.startOut(target.item, target.surface, function()
            {
                window.session = ""

                if (refreshOnLanding)
                {
                    window.refreshCurrentScreen()
                }
            }, target.rect)

            if (!refreshOnLanding)
            {
                window.refreshCurrentScreen()
            }

            return
        }

        window.session = ""
        window.refreshCurrentScreen()
    }

    function endSession()
    {
        window.activeSession.endSession()
        window.leaveSession()
    }

    function startTraining()
    {
        if (window.training.resume(window.training.vocabularyKey))
        {
            window.enterSession("training")

            return
        }

        if (window.daily.shortfall() > 0)
        {
            console.info("Train: not enough words in My Vocabulary, opening Discover")
            window.startDiscoveryPick()

            return
        }

        window.startCollectedTraining()
    }

    function startDiscoveryPick()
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
            window.enterSession("discovery")

            return
        }

        window.showDiscoverPick(true, true)
    }

    function showDiscoverPick(shown, animated)
    {
        const target = shown ? 1 : 0

        window.discoverPicking = shown
        discoverSlide.stop()

        if (!animated || AppMetrics.motionPage <= 0 || window.discoverShift === target)
        {
            window.discoverShift = target

            return
        }

        discoverSlide.to = target
        discoverSlide.start()
    }

    function startDiscoveryDecks(deckIds)
    {
        window.discovery.saveDecks(deckIds)

        if (!window.discovery.startDecks(deckIds))
        {
            toast.show(qsTr("Every word of these decks is already in My Vocabulary or known."))

            return
        }

        window.discoverPicking = false
        window.enterSession("discovery")

        if (!window.activeMorph.morphing)
        {
            window.showDiscoverPick(false, false)
        }
    }

    function startDeckDiscovery(deckId)
    {
        if (!window.discovery.startDeck(deckId))
        {
            toast.show(qsTr("Every word of this deck is already in My Vocabulary or known."))

            return
        }

        window.enterSession("discovery")
    }

    function startCollectedTraining()
    {
        if (window.training.startCards(window.training.vocabularyKey, window.daily.collectSessionCards()))
        {
            window.enterSession("training")

            return
        }

        window.session = ""
        toast.show(qsTr("There are not enough words to start a session. Add more words first."))
    }

    function startSentences(exercise)
    {
        if (window.sentenceTraining.start(exercise))
        {
            window.enterSession("sentences")

            return
        }

        toast.show(qsTr("There are not enough sentences for these settings yet."))
    }

    function startDeckTraining(userDeckId)
    {
        const key = UserDecksController.sessionKey(userDeckId)

        if (window.training.resume(key) || window.training.startCards(key, UserDecksController.collectSessionCards(userDeckId)))
        {
            window.enterSession("training")

            return
        }

        toast.show(qsTr("There are not enough words to start a session. Add more words first."))
    }

    function startPractice(exercise, cardCount, repetitionCount, filterKeys, reverse, userDeckId)
    {
        if (window.launcher.startExercise(exercise, reverse, cardCount, repetitionCount, filterKeys, userDeckId))
        {
            window.enterSession("practice")

            return
        }

        toast.show(qsTr("My Vocabulary has no words to practise yet."))
    }

    function startReview()
    {
        if (window.review.hasActiveSession || window.review.startDueToday())
        {
            window.enterSession("review")

            return
        }

        toast.show(qsTr("Nothing is due for review yet"))
    }

    function startFormsTraining(kind)
    {
        const trainingId = window.daily.formsTrainingId(kind)

        if (trainingId.length === 0)
        {
            return
        }

        if (window.training.resume(trainingId))
        {
            window.enterSession("training")

            return
        }

        const tenses = window.daily.formsTenses(trainingId)

        if (tenses.length > 1)
        {
            tenseDialog.origin = window.sessionOrigin
            tenseDialog.trainingId = trainingId
            tenseDialog.tenses = tenses
            tenseDialog.groups = window.daily.verbGroups()
            tenseDialog.open()

            return
        }

        window.startTenseTraining(trainingId, "present")
    }

    function startTenseTraining(trainingId, tense)
    {
        const cards = tense === "present" ? window.daily.collectFormsCards(trainingId)
                                          : window.daily.collectTenseCards(trainingId, tense)

        if (window.training.resume(trainingId) || window.training.startCards(trainingId, cards))
        {
            window.enterSession("training")

            return
        }

        toast.show(qsTr("There are not enough words to start this training yet."))
    }

    function askToRemoveCard(cardId, word)
    {
        confirmDialog.ask(qsTr("Remove \"%1\"?").arg(word),
                          qsTr("The word leaves My Vocabulary and its progress is lost."),
                          qsTr("Remove"),
                          function()
                          {
                              vocabularyScreen.removeCard(cardId)

                              if (window.screen === "decks")
                              {
                                  decksScreen.refresh()
                              }
                          })
    }

    NumberAnimation
    {
        id: slideAnimation

        target: window
        property: "slideProgress"
        from: 0
        to: 1
        duration: AppMetrics.motionPage
        easing.type: AppMetrics.motionEasing
    }

    Connections
    {
        target: window.activeMorph

        function onMorphingChanged()
        {
            if (!window.activeMorph.morphing && !window.discoverPicking && !discoverSlide.running)
            {
                window.discoverShift = 0
            }
        }
    }

    NumberAnimation
    {
        id: discoverSlide

        target: window
        property: "discoverShift"
        duration: AppMetrics.motionPage
        easing.type: AppMetrics.motionEasing
    }

    Component.onCompleted:
    {
        window.shownPage = window.screen

        const lastSession = window.training.lastActiveKey()

        if (!window.layoutState.place && lastSession.length > 0)
        {
            window.training.resume(lastSession)
        }

        if (dictionaryBenchmark.requested)
        {
            window.navigate("words")
            dictionaryBenchmark.start()
        }

        window.refreshCurrentScreen()
        screenWalk.start()
        navigationWalk.start()

        window.openWelcome()

        if (window.layoutState.place)
        {
            window.restoreLayoutState(window.layoutState)
        }

        const snapshotDirectory = snapshotProbe.environmentVariable("IKONIKA_SNAPSHOT_DIR")

        if (snapshotDirectory.length > 0)
        {
            snapshotProbe.serveSnapshots(window.contentItem, snapshotDirectory)
        }
    }

    UiProbe
    {
        id: snapshotProbe
    }

    Connections
    {
        target: window.triage

        function onProgressChanged()
        {
            if (window.triage.finished && window.session === "triage")
            {
                Qt.callLater(window.triage.deckMode ? window.leaveSession : window.startCollectedTraining)
            }
        }
    }

    QtObject
    {
        id: practice

        readonly property var activeController: window.launcher.activeController
        readonly property bool finished: !!practice.activeController && practice.activeController.finished
        readonly property int stage: 1
        readonly property int stageCount: 1

        function restartStage()
        {
            practice.activeController.restart()
        }

        function completeStage()
        {
        }

        function endSession()
        {
        }
    }

    RowLayout
    {
        anchors.fill: parent
        spacing: 0
        visible: !window.focusMode || window.activeMorph.morphing

        ColumnLayout
        {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            DesktopTopBar
            {
                id: topBar

                Layout.fillWidth: true
                z: 1
                visible: !window.immersive
                opacity: window.activeMorph.morphing ? 1 - window.activeMorph.shellBarHidden : 1
                transform: Translate { y: window.activeMorph.morphing ? -topBar.height * window.activeMorph.shellBarHidden : 0 }

                store: window.store
                destination: window.destination
                dueCount: window.daily.dueCount
                crumbs: window.crumbs
                languageShortcut: languageSwitchShortcut.enabled

                onDestinationSelected: function(key) { window.navigate(key) }

                onCrumbActivated: function(index)
                {
                    if (index === 1 && window.discoverPicking && discoverPick.item)
                    {
                        discoverPick.item.showCategories()

                        return
                    }

                    if (index !== 0)
                    {
                        return
                    }

                    if (window.suspendedSession.length > 0)
                    {
                        window.resumeSuspendedSession()

                        return
                    }

                    if (window.screen === "reader" && readerScreen.reading)
                    {
                        readerScreen.closeBook()

                        return
                    }

                    if (window.screen === "decks" && decksScreen.deckOpen)
                    {
                        decksScreen.closeDeck()
                        decksScreen.refresh()

                        return
                    }

                    window.navigate(window.destination)
                }

                DesktopButton
                {
                    visible: window.screen === "today" && !window.readingBook
                    tone: "ghost"
                    iconName: "search"
                    text: qsTr("Search")
                    keyHint: qsTr("Ctrl+F")
                    hintOnControl: true

                    onClicked: window.focusSearch()
                }

                DesktopIconButton
                {
                    objectName: "topbar_reader_contents"

                    visible: window.readingBook
                    opacity: readerScreen.chromeShown
                    iconName: "contents"
                    shortcutKey: "T"
                    active: readerScreen.contentsOpen
                    text: qsTr("Contents (Ctrl+T)")

                    onClicked: readerScreen.toggleContents()
                }

                DesktopIconButton
                {
                    objectName: "topbar_reader_lookup"

                    visible: window.readingBook
                    opacity: readerScreen.chromeShown
                    iconName: "search"
                    shortcutKey: "F"
                    active: readerScreen.lookupOpen
                    text: qsTr("Look up a word (Ctrl+F)")

                    onClicked: readerScreen.toggleLookup()
                }

                DesktopIconButton
                {
                    objectName: "topbar_reader_read_aloud"

                    visible: window.readingBook && readerScreen.readAloudOffered
                    opacity: readerScreen.chromeShown
                    iconName: "headphones"
                    active: readerScreen.readAloud.started || readerScreen.voiceNoticeShown
                    text: qsTr("Read aloud")

                    onClicked: readerScreen.toggleReadAloud()
                }

                DesktopReaderAppearanceButton
                {
                    objectName: "topbar_reader_appearance"

                    visible: window.readingBook
                    opacity: readerScreen.chromeShown
                    pdf: readerScreen.isPdf
                    readAloud: readerScreen.readAloud

                    onDismissed: readerScreen.focusReading()
                }

            }

            Item
            {
                id: pages

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: window.readingBook && !window.immersive ? -topBar.height : 0
                opacity: window.activeMorph.morphing ? 1 - window.activeMorph.shellContentHidden : 1
                clip: window.sliding || discoverSlide.running

                Rectangle
                {
                    anchors.fill: parent
                    color: AppTheme.colourPanel
                }

                DesktopTodayScreen
                {
                    id: todayScreen

                    daily: window.daily

                    anchors.fill: parent
                    visible: window.pageShown("today") && window.discoverShift < 1
                    transform: Translate { x: window.pageOffset("today") - window.discoverShift * pages.width }
                    lufiActive: window.screen === "today" && !window.focusMode && !welcome.shown
                                && !window.discoverPicking && window.discoverShift === 0
                                && window.hostWindow !== null && window.hostWindow.visible
                                && window.hostWindow.visibility !== Window.Minimized

                    store: window.store
                    training: window.training
                    review: window.review
                    sentences: window.sentenceTraining
                    discovery: window.discovery
                    books: readerScreen.continueBooks
                    freeBooks: window.controllers.reader.freeBooks
                    freeTransfers: window.controllers.reader.freeTransfers

                    onLearnRequested: window.startFromTile("learn", window.startTraining)
                    onReviewRequested: window.startFromTile("review", window.startReview)
                    onFormsTrainingRequested: function(kind) { window.startFromTile(kind, function() { window.startFormsTraining(kind) }) }
                    onSentencesRequested: sentenceDialog.openFor()
                    onPracticeRequested: practiceDialog.openFor()
                    onDiscoverRequested: window.startFromTile("discover", window.startDiscoveryPick)
                    onWordListRequested: function(source) { window.openWordList(source) }
                    onMessageRequested: function(message) { toast.show(message) }
                    onBookRequested: function(documentId)
                    {
                        window.navigate("reader")
                        readerScreen.openDocument(documentId)
                    }
                    onFreeBookRequested: function(freeId) { window.controllers.reader.downloadFreeBook(freeId) }
                    onOpenFileRequested:
                    {
                        window.navigate("reader")
                        readerScreen.openBook()
                    }
                }

                Loader
                {
                    id: discoverPick

                    anchors.fill: parent
                    active: window.discoverPicking || window.discoverShift > 0
                    visible: active && window.pageShown("today")
                    focus: visible && window.discoverPicking
                    transform: Translate { x: window.pageOffset("today") + (1 - window.discoverShift) * pages.width }

                    onLoaded: discoverPick.item.forceActiveFocus()

                    sourceComponent: Component
                    {
                        DesktopDiscoverPick
                        {
                            controller: window.discovery

                            onStartRequested: function(deckIds, face) { window.startFrom("discover", face, face, function() { window.startDiscoveryDecks(deckIds) }) }
                            onLeaveRequested: window.showDiscoverPick(false, true)
                        }
                    }
                }

                AppHeartbeat {}

                DesktopVocabularyScreen
                {
                    id: vocabularyScreen

                    cardDictionary: window.controllers.dictionary("vocabularyCard")

                    controller: window.controllers.vocabulary

                    onAddCardRequested: window.addWordToVocabulary()

                    anchors.fill: parent
                    visible: window.pageShown("vocabulary")
                    transform: Translate { x: window.pageOffset("vocabulary") }

                    store: window.store

                    onDictionaryRequested: function(word, partOfSpeech) { window.openDictionary(word, partOfSpeech) }
                    onRemoveCardRequested: function(cardId, word) { window.askToRemoveCard(cardId, word) }

                    onCardRemoved: function(cardId)
                    {
                        window.training.removeCard(cardId)
                        window.review.removeCard(cardId)
                    }
                }

                AppHeartbeat {}

                DesktopDecksScreen
                {
                    id: decksScreen

                    cardDictionary: window.controllers.dictionary("deckCard")

                    vocabulary: window.controllers.deckVocabulary

                    anchors.fill: parent
                    visible: window.pageShown("decks")
                    transform: Translate { x: window.pageOffset("decks") }

                    store: window.store

                    onMessageRequested: function(message) { toast.show(message) }

                    onDictionaryRequested: function(word, partOfSpeech) { window.openDictionary(word, partOfSpeech) }
                    onRemoveCardRequested: function(cardId, word) { window.askToRemoveCard(cardId, word) }
                    onDiscoverRequested: function(deckId, source) { window.startFromDeck(deckId, source) }
                    onLearnRequested: function(userDeckId) { window.startDeckTraining(userDeckId) }
                    onPracticeRequested: function(userDeckId) { practiceDialog.openFor(userDeckId) }
                    onAddCardRequested: window.addWordToDeck()

                    onCardRemoved: function(cardId)
                    {
                        window.training.removeCard(cardId)
                        window.review.removeCard(cardId)
                    }
                }

                AppHeartbeat {}

                DesktopSettingsScreen
                {
                    id: settingsScreen

                    anchors.fill: parent
                    visible: window.pageShown("settings")
                    transform: Translate { x: window.pageOffset("settings") }

                    store: window.store
                    triageController: window.triage

                    onPlacementRequested:
                    {
                        window.placementRetake = true
                        window.enterSession("placement")
                    }
                }

                AppHeartbeat {}

                Connections
                {
                    target: vocabularyScreen.vocabulary

                    function onCardAdded(cardId)
                    {
                        if (window.screen === "reader")
                        {
                            readerScreen.recordAddedCard(cardId)
                        }
                    }
                }

                DesktopReaderScreen
                {
                    id: readerScreen

                    translationLookup: window.controllers.dictionary("readerTranslation")
                    lookup: window.controllers.dictionary("readerLookup")
                    contextLookup: window.controllers.dictionary("readerContext")
                    textLookup: window.controllers.dictionary("readerText")

                    reader: window.controllers.reader
                    topBarHeight: topBar.height
                    topBarShown: !window.immersive

                    anchors.fill: parent
                    visible: window.pageShown("reader")
                    transform: Translate { x: window.pageOffset("reader") }

                    store: window.store

                    onAddWordRequested: function(word, translation, partOfSpeech, hint)
                    {
                        window.addWord(word, translation, partOfSpeech, "", hint, window.controllers.reader.bookLanguage.code)
                    }
                    onLookUpRequested: function(word) { window.lookUpWord(word, window.controllers.reader.bookLanguage.code) }
                    onMessageRequested: function(message) { toast.show(message) }
                    onCrumbsChanging: topBar.revealCrumbs()
                }

                AppHeartbeat {}

                DesktopWordsScreen
                {
                    id: wordsScreen

                    dictionary: window.controllers.dictionary("words")
                    entryDictionary: window.controllers.dictionary("wordEntry")
                    translationLookup: window.controllers.dictionary("wordsTranslation")
                    contextLookup: window.controllers.dictionary("wordsContext")

                    wordList: window.controllers.wordList

                    anchors.fill: parent
                    visible: window.pageShown("words")
                    transform: Translate { x: window.pageOffset("words") }

                    store: window.store

                    onAddWordRequested: function(word, translation, partOfSpeech, meaningGist, hint) { window.addWord(word, translation, partOfSpeech, meaningGist, hint) }

                    onDeckOpenRequested: function(deckId, word, partOfSpeech)
                    {
                        window.navigate("decks")
                        decksScreen.openDeck(deckId, word, partOfSpeech)
                    }

                    onEditWordRequested: function(cardId, word, translation, gender, partOfSpeech, box)
                    {
                        window.editWord(vocabularyScreen.vocabulary, cardId, word, translation, gender, partOfSpeech, box,
                                        window.controllers.dictionary("wordEntry").language)
                    }
                }
            }
        }
    }

    AppHeartbeat {}

    DesktopSessionScreen
    {
        id: sessionScreen

        lookup: window.controllers.dictionary("sessionLookup")
        translationLookup: window.controllers.dictionary("sessionTranslation")
        contextLookup: window.controllers.dictionary("sessionContext")

        anchors.fill: parent
        visible: window.inSessionScreen
        focus: window.inSessionScreen

        store: window.store
        session: window.inSessionScreen ? window.activeSession : null
        sessionTitle:
        {
            switch (window.session)
            {
            case "review": return qsTr("Review")
            case "sentences": return qsTr("Sentences")
            case "practice": return qsTr("Practice")
            case "discovery": return qsTr("Discover")
            }

            if (window.training.formsSession)
            {
                return qsTr("Forms training")
            }

            return qsTr("Learning")
        }
        wordCount:
        {
            switch (window.session)
            {
            case "review": return window.review.cardCount
            case "sentences": return window.sentenceTraining.sessionSentenceCount
            case "practice": return practice.activeController ? practice.activeController.currentSessionCount : 0
            }

            return window.training.sessionWordCount
        }
        elapsedSeconds:
        {
            switch (window.session)
            {
            case "review": return window.review.elapsedSeconds
            case "sentences": return window.sentenceTraining.elapsedSeconds
            case "practice": return practice.activeController ? practice.activeController.elapsedSeconds : 0
            }

            return window.training.elapsedSeconds
        }
        completeHeadline:
        {
            switch (window.session)
            {
            case "review": return qsTr("Review complete")
            case "sentences": return qsTr("Sentences complete")
            case "practice": return qsTr("Practice complete")
            }

            return qsTr("Training complete")
        }
        countLabel: window.session === "sentences" ? qsTr("sentences practised") : qsTr("words trained")

        suspended: wordDialog.visible

        onLeaveRequested:
        {
            if (window.session === "discovery")
            {
                window.discovery.leave()
            }

            window.leaveSession()
        }
        onEndRequested: window.endSession()
        onDictionaryRequested: function(word, partOfSpeech) { window.openDictionaryFromSession(word, partOfSpeech) }
        onFinishedClicked:
        {
            if (window.session === "sentences")
            {
                window.sentenceTraining.endSession()
            }

            window.leaveSession()
        }
        onAddWordRequested: function(word, translation, partOfSpeech, hint) { window.addWord(word, translation, partOfSpeech, "", hint) }
        onEditCardRequested: function(controller)
        {
            const card = controller ? controller.currentCard : null

            if (!card || !card.id)
            {
                return
            }

            window.editWord(controller, card.id, card.targetWord, card.translation, card.gender, card.partOfSpeech, card.box)
        }

        onResultEditRequested: function(controller, card)
        {
            window.editWord(controller, card.id, card.targetWord, card.translation, card.gender, card.partOfSpeech, card.box)
        }
    }

    AppHeartbeat {}

    DesktopTriageScreen
    {
        id: triageScreen

        dictionary: window.controllers.dictionary("triage")

        anchors.fill: parent
        visible: !window.onboarding && window.session === "triage"
        focus: visible

        store: window.store
        controller: window.triage

        onDictionaryRequested: function(word, partOfSpeech) { window.openDictionaryFromSession(word, partOfSpeech) }

        onLeaveRequested: window.leaveSession()
    }

    Loader
    {
        anchors.fill: parent
        active: !window.onboarding && window.session === "placement"
        visible: active
        focus: active

        sourceComponent: Component
        {
            DesktopOnboardingPlacement
            {
                focus: true

                controller: window.placementTest
                targetLanguage: window.store.targetLanguageCode
                standalone: true
                retake: window.placementRetake

                onFinished:
                {
                    window.placementRetake = false
                    window.leaveSession()
                }
            }
        }
    }

    Loader
    {
        anchors.fill: parent
        active: window.onboarding
        visible: active
        focus: active

        sourceComponent: Component
        {
            DesktopOnboardingScreen
            {
                focus: true

                store: window.store
                placement: window.placementTest

                onFinished:
                {
                    AppOnboarding.finish()
                    window.navigate("today")
                }
            }
        }
    }

    DesktopCardDetailsDialog
    {
        id: wordDialog

        dictionary: window.controllers.dictionary("addWord")

        store: window.store

        onClosed:
        {
            if (window.focusMode)
            {
                sessionScreen.focusExercise()
            }
            else if (window.readingBook)
            {
                readerScreen.focusReading()
            }
        }
        onDictionaryRequested: function(word, partOfSpeech) { window.openDictionary(word, partOfSpeech) }

        onAdded:
        {
            if (window.screen === "vocabulary")
            {
                vocabularyScreen.refresh()
            }
            else if (window.screen === "decks")
            {
                decksScreen.refresh()
            }
            else if (window.screen === "reader")
            {
                readerScreen.refresh()
            }
            else if (window.screen === "words")
            {
                wordsScreen.refresh()
            }
        }
    }

    DesktopConfirmDialog
    {
        id: confirmDialog
    }

    DesktopTenseDialog
    {
        id: tenseDialog

        property string trainingId: ""
        property string origin: ""

        onChosen: function(tense)
        {
            window.startFrom(tenseDialog.origin, tenseDialog.background, tenseDialog.background,
                             function() { window.startTenseTraining(tenseDialog.trainingId, tense) })
        }

        function refresh()
        {
            const tenses = window.daily.formsTenses(tenseDialog.trainingId)

            if (tenses.length > 0)
            {
                tenseDialog.tenses = tenses
            }
        }

        onGroupToggled: function(group, selected)
        {
            window.daily.setVerbGroupSelected(group, selected)
            tenseDialog.groups = window.daily.verbGroups()
            tenseDialog.refresh()
        }

        Connections
        {
            target: window.daily
            enabled: tenseDialog.visible

            function onFormsCountsChanged() { tenseDialog.refresh() }
        }
    }

    DesktopSentenceDialog
    {
        id: sentenceDialog

        controller: window.sentenceTraining

        onExerciseChosen: function(exercise)
        {
            window.startFrom("sentences", sentenceDialog.background, sentenceDialog.background,
                             function() { window.startSentences(exercise) })
        }
    }

    DesktopPracticeDialog
    {
        id: practiceDialog

        vocabulary: practiceDialog.userDeckId.length > 0 ? decksScreen.vocabulary : vocabularyScreen.vocabulary

        onExerciseChosen: function(exercise, cardCount, repetitionCount, filterKeys, reverse)
        {
            window.startPractice(exercise, cardCount, repetitionCount, filterKeys, reverse, practiceDialog.userDeckId)
        }
    }

    DesktopToast
    {
        id: toast

        z: 100
    }

    DesktopTour
    {
        id: todayTour

        objectName: "today_tour"

        readonly property bool due: AppOnboarding.todayTourPending && window.hostWindow !== null && window.hostWindow.visible && !window.onboarding
                                    && !welcome.shown && window.screen === "today" && window.session.length === 0

        anchors.fill: parent
        z: 95

        stops: [
            { target: "today_learn", icon: "session_learn", title: qsTr("Learn new words"), text: todayScreen.dailyGoal > 0
                ? qsTr("Learn %n new words a day here.", "", todayScreen.dailyGoal)
                : qsTr("Learn new words here.") },
            { target: "today_review", icon: "session_review", title: qsTr("Review"), text: qsTr("Words you learned come back here, a little further apart each time.") },
            { target: "today_coming_up", icon: "nav_today", title: qsTr("Coming up"), text: qsTr("Reviews due in the next days.") },
            { target: "nav_words", icon: "nav_words", title: qsTr("Words"), text: qsTr("Look up any word and add it.") },
            { target: "nav_reader", icon: "nav_reader", title: qsTr("Library"), text: qsTr("Read books and tap a word to add it.") },
            { target: "nav_decks", icon: "nav_decks", title: qsTr("Decks"), text: qsTr("Topic word lists for finding new words.") },
            { target: "nav_vocabulary", icon: "nav_vocabulary", title: qsTr("Vocabulary"), text: qsTr("Every word you have added.") }
        ]

        function follow()
        {
            if (todayTour.due && !todayTour.running)
            {
                todayTour.start()

                return
            }

            if (!todayTour.due && todayTour.running)
            {
                todayTour.stopRunning()
            }
        }

        onDueChanged: Qt.callLater(todayTour.follow)

        onFinished: AppOnboarding.finishTodayTour()
    }

    DesktopWelcomeScreen
    {
        id: welcome

        objectName: "welcome"

        anchors.fill: parent
        z: 90
        shown: false

        name: AppSyncController.accountName.split(" ")[0] || ""
        reviewCount: todayScreen.reviewCount
        newCount: todayScreen.wordsLeftForGoal
        reviewProgress: todayScreen.reviewRatio
        learnProgress: todayScreen.goalRatio
        doneToday: todayScreen.ringDone
        dailyGoal: todayScreen.ringGoal
        showReviewRing: todayScreen.hasReviewGoal
        showLearnRing: todayScreen.hasLearnGoal
        target: todayScreen.goalRing

        onFinished: console.info("Welcome screen finished")
    }

    Binding
    {
        target: AppSyncController
        property: "mergesHeld"
        value: welcome.shown && window.hostWindow !== null && window.hostWindow.visible
    }

    Shortcut
    {
        sequences: [StandardKey.Find]
        enabled: !window.focusMode
        onActivated: window.focusSearch()
    }

    Shortcut
    {
        sequences: [StandardKey.New]
        enabled: !window.focusMode
        onActivated: window.createItem()
    }

    Shortcut
    {
        id: languageSwitchShortcut

        sequence: "Ctrl+0"
        enabled: !window.focusMode && !(window.screen === "reader" && readerScreen.reading)
        onActivated: topBar.openLanguageSwitch()
    }

    Shortcut
    {
        sequence: "Ctrl+T"
        enabled: !window.focusMode && window.readingBook && !window.immersive
        onActivated: readerScreen.toggleContents()
    }

    Shortcut
    {
        sequence: "Ctrl+F11"
        enabled: !window.focusMode && window.readingBook
        onActivated: readerScreen.toggleImmersive()
    }

    function toggleFullScreen()
    {
        if (window.hostWindow.visibility === Window.FullScreen)
        {
            console.info("Leaving full screen")
            window.hostWindow.visibility = window.visibilityBeforeFullScreen

            return
        }

        console.info("Entering full screen")
        window.visibilityBeforeFullScreen = window.hostWindow.visibility
        window.hostWindow.visibility = Window.FullScreen
    }

    Shortcut
    {
        sequence: "F11"
        onActivated: window.toggleFullScreen()
    }

    function navigateToPlace(index)
    {
        if (index >= topBar.destinations.length)
        {
            return
        }

        window.navigate(topBar.destinations[index].key)
    }

    Shortcut
    {
        sequence: "Ctrl+1"
        enabled: !window.focusMode
        onActivated: window.navigateToPlace(0)
    }

    Shortcut
    {
        sequence: "Ctrl+2"
        enabled: !window.focusMode
        onActivated: window.navigateToPlace(1)
    }

    Shortcut
    {
        sequence: "Ctrl+3"
        enabled: !window.focusMode
        onActivated: window.navigateToPlace(2)
    }

    Shortcut
    {
        sequence: "Ctrl+4"
        enabled: !window.focusMode
        onActivated: window.navigateToPlace(3)
    }

    Shortcut
    {
        sequence: "Ctrl+5"
        enabled: !window.focusMode
        onActivated: window.navigateToPlace(4)
    }

    Shortcut
    {
        sequences: ["Ctrl+6", "Ctrl+,"]
        enabled: !window.focusMode
        onActivated: window.navigate("settings")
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

    DesktopNavigationWalk
    {
        id: navigationWalk

        window: window

        onFinished: window.walksFinished = window.walksFinished + 1
    }

    DictionaryBenchmark
    {
        id: dictionaryBenchmark

        view: wordsScreen
    }

    Connections
    {
        target: AppSyncController

        function onDataMerged()
        {
            window.refreshCurrentScreen(true)

            AppOnboarding.refresh()
        }

        function onLocalDataChanged(replaced)
        {
            if (window.training.hasActiveSession)
            {
                window.training.endSession()
            }

            if (window.review.hasActiveSession)
            {
                window.review.endSession()
            }

            window.sentenceTraining.forgetSessions()

            window.session = ""
            window.refreshCurrentScreen()

            AppOnboarding.refresh()
        }
    }

    Connections
    {
        target: window.store

        function onDebugTimeChanged()
        {
            window.refreshCurrentScreen()
        }

        function onLanguagesChanged()
        {
            if (window.training.hasActiveSession)
            {
                window.training.endSession()
            }

            window.sentenceTraining.forgetSessions()

            window.session = ""
            window.suspendedSession = ""
            decksScreen.closeDeck()
            wordsScreen.selectedIndex = -1
            window.refreshCurrentScreen()

            if (window.onboarding)
            {
                return
            }

            if (window.placementTest.isOffered(window.store.targetLanguageCode, ""))
            {
                window.enterSession("placement")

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

    Connections
    {
        target: AppSyncController

        function onExportFinished(success, message)
        {
            if (message.length > 0)
            {
                toast.show(message)
            }
        }

        function onImportFinished(success, message)
        {
            toast.show(message)
        }

        function onLanguageDeleted(success, message)
        {
            toast.show(message)
        }
    }

    Connections
    {
        target: AppPackageDownloader

        function onPackageInstalled(id)
        {
            toast.show(qsTr("%1 is ready.").arg(AppCatalog.describePackage(id)))
        }

        function onPackageFailed(id, error)
        {
            toast.show(qsTr("%1 could not be installed.").arg(AppCatalog.describePackage(id)))
        }
    }
}
