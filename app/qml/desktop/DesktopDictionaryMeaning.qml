import QtQuick
import QtQuick.Layouts

DesktopCard
{
    id: root

    required property var meaning
    property int number: 1
    property var translations: []
    property int columns: 3
    property int stageCount: 1
    property bool showActions: true
    property bool collapsible: false
    property bool expanded: !root.collapsible

    signal addRequested()
    signal editRequested()
    signal translationPicked(var translation)
    signal wordClicked(string word, string sentence)

    readonly property bool learned: root.meaning.learnedStage >= 0
    readonly property bool narrow: root.width - root.padding * 2 < AppMetrics.twoColumnMinimumWidth
    readonly property bool hovered: !root.expanded && hoverHandler.hovered
    readonly property bool tinted: root.learned
    readonly property color stateColour: root.meaning.completed ? AppTheme.colourCorrect : AppTheme.colourAccent
    readonly property var cardTranslations: (root.meaning.cardTranslation || "").split(",")
        .map(Translation => Translation.trim().toLowerCase())
        .filter(Translation => Translation.length > 0)

    StableValue
    {
        id: translationRows

        source: root.expanded ? root.translations.map(Translation => ({ text: Translation.text,
                                                                         relative: Translation.relative,
                                                                         hasProbability: Translation.hasProbability }))
                              : []
    }

    Layout.fillWidth: true
    padding: AppMetrics.gapLarge
    clip: true
    spacing: AppMetrics.gapCompact
    color:
    {
        if (root.hovered)
        {
            return AppTheme.colourSunken
        }

        return root.tinted && !root.expanded ? Qt.tint(AppTheme.colourPanel, AppTheme.faded(root.stateColour, AppTheme.alphaSoft))
                                             : AppTheme.colourPanel
    }
    border.color:
    {
        if (root.hovered)
        {
            return AppTheme.colourOutline
        }

        return root.tinted ? AppTheme.faded(root.stateColour, AppTheme.alphaHalf) : AppTheme.colourBorder
    }

    Behavior on implicitHeight { NumberAnimation { duration: AppMetrics.motionBase; easing.type: AppMetrics.motionEasing } }

    Accessible.role: root.expanded ? Accessible.Grouping : Accessible.Button
    Accessible.name: root.meaning.gist
    Accessible.onPressAction: root.expanded = true

    HoverHandler
    {
        id: hoverHandler

        enabled: !root.expanded
        margin: root.padding
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler
    {
        enabled: !root.expanded
        margin: root.padding

        onTapped: root.expanded = true
    }

    DesktopMeaningSummary
    {
        Layout.fillWidth: true
        visible: !root.expanded

        meaning: root.meaning
        number: root.number
        learned: root.learned
        stageCount: root.stageCount
        picked: root.cardTranslations
        pickedColour: root.stateColour
        narrow: root.narrow
    }

    GridLayout
    {
        Layout.fillWidth: true
        visible: root.expanded
        columnSpacing: AppMetrics.gapSmall
        rowSpacing: AppMetrics.gapSmall

        DesktopLabel
        {
            Layout.row: 0
            Layout.column: 0
            visible: !root.narrow
            text: root.number
            font.pixelSize: AppMetrics.dictionaryFontBody
            font.weight: Font.Bold
            color: AppTheme.colourMuted
        }

        DesktopGistBadge
        {
            Layout.row: 0
            Layout.column: root.narrow ? 0 : 1
            label: root.meaning.gist
        }

        Item
        {
            Layout.row: 0
            Layout.column: 2
            Layout.fillWidth: true
        }

        DesktopProgressRing
        {
            Layout.row: 0
            Layout.column: 3
            visible: root.learned
            stage: root.meaning.learnedStage
            stageCount: root.stageCount
            completed: !!root.meaning.completed
        }

        DesktopButton
        {
            Layout.row: 0
            Layout.column: 4
            visible: root.showActions && !root.narrow
            iconName: root.learned ? "edit" : "plus"
            text: root.learned ? qsTr("Edit") : qsTr("Add")

            onClicked: root.learned ? root.editRequested() : root.addRequested()
        }

        DesktopIconButton
        {
            Layout.row: 0
            Layout.column: 4
            visible: root.showActions && root.narrow
            iconName: root.learned ? "edit" : "plus"
            iconSize: AppMetrics.iconSizeSmall
            text: root.learned ? qsTr("Edit") : qsTr("Add")

            onClicked: root.learned ? root.editRequested() : root.addRequested()
        }

        DesktopIcon
        {
            Layout.row: 0
            Layout.column: 5
            visible: root.collapsible
            name: "chevron_up"
            width: AppMetrics.iconSizeSmall
            height: AppMetrics.iconSizeSmall
            color: AppTheme.colourMuted

            Accessible.role: Accessible.Button
            Accessible.name: qsTr("Show less")
            Accessible.onPressAction: root.expanded = false

            HoverHandler
            {
                margin: (AppMetrics.iconTapSize - AppMetrics.iconSizeSmall) / 2
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler
            {
                margin: (AppMetrics.iconTapSize - AppMetrics.iconSizeSmall) / 2

                onTapped: root.expanded = false
            }
        }
    }

    Loader
    {
        Layout.fillWidth: true
        active: root.expanded
        visible: root.expanded

        sourceComponent: DesktopMeaningDetails
        {
            meaning: root.meaning

            onWordClicked: function(word, sentence) { root.wordClicked(word, sentence) }
        }
    }

    Flow
    {
        id: translationFlow

        readonly property real cellWidth: Math.floor((translationFlow.width - (root.columns - 1) * translationFlow.spacing)
                                                     / root.columns)

        Layout.fillWidth: true
        Layout.topMargin: AppMetrics.gapTight
        visible: root.expanded && root.translations.length > 0
        spacing: AppMetrics.gapSmall

        Repeater
        {
            model: translationRows.value

            delegate: DesktopTranslationChip
            {
                id: translationChip

                required property var modelData
                required property int index

                readonly property var translation: root.translations[index] || modelData

                width: implicitWidth > translationFlow.cellWidth ? translationFlow.width : translationFlow.cellWidth
                text: modelData.text
                relative: modelData.relative
                hasProbability: modelData.hasProbability
                learnedStage: translationChip.translation.learnedStage

                onClicked: root.translationPicked(translationChip.translation)
            }
        }
    }
}
