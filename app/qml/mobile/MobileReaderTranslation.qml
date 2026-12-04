import QtQuick
import QtQuick.Layouts

ReaderTranslationBase
{
    id: root

    property real topCover: 0
    property real bottomCover: 0

    wordWidth: AppMetrics.readerPopupWidth

    Rectangle
    {
        id: box

        objectName: "reader_translation"

        readonly property real below: root.geometry ? root.geometry.bottom + AppMetrics.gapSmall : 0
        readonly property real above: root.geometry ? root.geometry.top - AppMetrics.gapSmall - box.height : 0
        readonly property real highest: root.topCover + AppMetrics.gapMedium
        readonly property real lowest: root.height - root.bottomCover - AppMetrics.gapMedium - box.height
        readonly property real preferred: box.below <= box.lowest || box.above < box.highest ? box.below : box.above
        readonly property bool hugsDownload: root.downloadShown && !root.lookup.machinePack.downloading
                                             && root.lookup.formTerm.length === 0
        readonly property real padding: box.hugsDownload ? AppMetrics.gapTight : AppMetrics.gapSmall

        visible: root.open && root.onScreen && !root.searching
        width: box.hugsDownload ? machine.downloadWidth + box.padding * 2
             : dictionaryDownload.item ? Math.min(root.width - AppMetrics.gapMedium * 2,
                                                  Math.max(root.popupWidth, dictionaryDownload.item.fullWidth + box.padding * 2))
             : root.popupWidth
        height: content.implicitHeight + box.padding * 2
        x: Math.max(AppMetrics.gapMedium, Math.min(root.width - box.width - AppMetrics.gapMedium, root.geometry ? root.geometry.left : 0))
        y: Math.max(box.highest, Math.min(box.lowest, box.preferred))

        radius: AppMetrics.radiusLarge
        color: AppTheme.colourPanel
        border.width: AppMetrics.borderWidth
        border.color: AppTheme.colourBorder

        Accessible.role: Accessible.Pane
        Accessible.name: qsTr("Translation")

        onVisibleChanged: if (box.visible) entrance.restart()

        NumberAnimation
        {
            id: entrance

            target: box
            property: "opacity"
            from: 0
            to: 1
            duration: AppMetrics.motionFast
        }

        MouseArea
        {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        ColumnLayout
        {
            id: content

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: box.padding
            spacing: AppMetrics.gapTight

            Repeater
            {
                model: root.shownMatches

                delegate: MobileWordCard
                {
                    required property var modelData
                    required property int index

                    objectName: "reader_translation_card_" + index

                    Layout.fillWidth: true

                    word: modelData.displayWord || modelData.word
                    translation: modelData.translation || ""
                    partOfSpeech: root.shownMatches.length > 1 ? (modelData.partOfSpeechLabel || "") : ""
                    verbGroup: modelData.verbGroup || ""
                    stage: modelData.stage !== undefined ? modelData.stage : -1
                    completed: !!modelData.completed
                    maxStage: root.maxStage

                    showVoice: false
                    showCefr: false
                    showEditAction: false
                    showDeleteAction: false
                    showPartOfSpeech: root.shownMatches.length > 1

                    onClicked: root.addMatch(modelData)
                }
            }

            MobileMachineTranslation
            {
                id: machine

                downloadTone: "ghost"
                Layout.fillWidth: true
                visible: AppMachineTranslation.enabled && (root.lookup.formTerm.length > 0
                         || (!root.cardShown && (root.lookup.translating || root.translated || root.downloadShown)))
                lookup: root.lookup
                term: root.text

                onAddRequested: function(word, translation)
                {
                    root.addWordRequested(word, translation, "phrase", root.sentence)
                }
            }

            Loader
            {
                id: dictionaryDownload

                Layout.fillWidth: true
                Layout.preferredHeight: AppMetrics.buttonHeightLarge
                active: root.dictionaryDownloadShown
                visible: active

                sourceComponent: MobileDictionaryDownload
                {
                    entry: root.missingLanguage
                    store: root.store
                }
            }

            Text
            {
                objectName: "reader_translation_empty"

                Layout.fillWidth: true
                visible: !root.cardShown && !root.lookup.translating && !root.translated && !root.downloadShown
                         && !root.dictionaryDownloadShown
                text: root.brief ? qsTr("Not in the dictionary") : qsTr("No translation available")
                color: AppTheme.colourMuted
                font.pixelSize: AppMetrics.fontLead
                font.family: AppMetrics.fontFamily
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
            }

            MobileReaderLookupActions
            {
                Layout.fillWidth: true
                Layout.preferredHeight: AppMetrics.iconTapSize
                visible: root.actionsShown

                match: root.match
                brief: root.brief
                translated: root.translated
                readAloudOffered: root.readAloudOffered
                knowable: root.knowable
                known: root.known

                onListenRequested: root.lookup.speak(root.cardShown ? root.match.word : root.text)
                onReadAloudRequested: root.readAloudRequested()
                onCopyRequested: root.lookup.copyToClipboard(root.lookup.machineTranslation)
                onDictionaryRequested: root.dictionaryRequested(root.match.word)
                onAddRequested: root.addWord()
                onKnownToggled: root.toggleKnown()
            }
        }
    }
}
