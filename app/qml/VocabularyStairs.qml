import QtQuick

Item
{
    id: root

    property var counts: [0, 0, 0, 0, 0, 0]
    property string selectedKey: ""
    property bool interactive: true

    signal stageOpened(string filterKey)

    readonly property var stages: [
        { key: "notlearned", label: qsTr("Not started"), colour: AppTheme.colourOutline, figure: AppTheme.colourText },
        { key: "learning1", label: qsTr("Learning, up to 25%"), colour: AppTheme.faded(AppTheme.colourAccent, 0.35), figure: AppTheme.colourAccent },
        { key: "learning2", label: qsTr("Learning, 25 to 50%"), colour: AppTheme.faded(AppTheme.colourAccent, 0.55), figure: AppTheme.colourAccent },
        { key: "learning3", label: qsTr("Learning, 50 to 75%"), colour: AppTheme.faded(AppTheme.colourAccent, 0.78), figure: AppTheme.colourAccent },
        { key: "learning4", label: qsTr("Learning, 75 to 100%"), colour: AppTheme.colourAccent, figure: AppTheme.colourAccent },
        { key: "completed", label: qsTr("Learned"), colour: AppTheme.colourCorrect, figure: AppTheme.colourCorrect }
    ]

    function labelFor(key)
    {
        const stage = root.stages.find(Stage => Stage.key === key)

        return stage ? stage.label : ""
    }

    readonly property real stepBase: AppMetrics.gapTight * 2
    readonly property real stepRise: AppMetrics.gapTight * 2
    readonly property real spacing: AppMetrics.gapTight
    readonly property real columnWidth: (root.width - root.spacing * (root.stages.length - 1)) / root.stages.length

    implicitWidth: 240
    implicitHeight: steps.height + captions.height + AppMetrics.gapTight

    Item
    {
        id: steps

        width: root.width
        height: countMetrics.height + 2 + root.stepBase + root.stepRise * (root.stages.length - 1)

        Text
        {
            id: countMetrics

            visible: false
            text: "0"
            font.pixelSize: AppMetrics.fontLabel
            font.weight: Font.Bold
            font.family: AppMetrics.fontFamily
        }

        Repeater
        {
            model: root.stages

            delegate: Item
            {
                id: column

                required property var modelData
                required property int index

                readonly property int count: root.counts[column.index] || 0
                readonly property bool selected: column.modelData.key === root.selectedKey
                readonly property bool tappable: root.interactive && (column.count > 0 || column.selected)
                readonly property bool dimmed: root.selectedKey.length > 0 && !column.selected

                objectName: "vocabulary_" + column.modelData.key

                x: column.index * (root.columnWidth + root.spacing)
                width: root.columnWidth
                height: steps.height

                Accessible.role: root.interactive ? Accessible.Button : Accessible.StaticText
                Accessible.name: qsTr("%1, %2").arg(column.modelData.label).arg(column.count)
                Accessible.checkable: root.interactive
                Accessible.checked: column.selected

                Rectangle
                {
                    id: step

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: root.stepBase + root.stepRise * column.index
                    topLeftRadius: AppMetrics.radiusSmall
                    topRightRadius: AppMetrics.radiusSmall
                    color: column.modelData.colour
                    opacity: column.dimmed ? 0.35 : (stepTap.pressed ? 0.7 : 1)
                }

                Text
                {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: step.top
                    anchors.bottomMargin: 2
                    text: column.count
                    font.pixelSize: AppMetrics.fontLabel
                    font.weight: Font.Bold
                    font.family: AppMetrics.fontFamily
                    color: column.count > 0 && !column.dimmed ? column.modelData.figure : AppTheme.colourMuted
                }

                TapHandler
                {
                    id: stepTap

                    enabled: column.tappable

                    onTapped: root.stageOpened(column.modelData.key)
                }

                HoverHandler
                {
                    enabled: column.tappable
                    cursorShape: Qt.PointingHandCursor
                }
            }
        }
    }

    Item
    {
        id: captions

        anchors.top: steps.bottom
        anchors.topMargin: AppMetrics.gapTight
        width: root.width
        height: learningCaption.implicitHeight

        Text
        {
            text: qsTr("Not started")
            font.pixelSize: AppMetrics.fontMeta
            font.family: AppMetrics.fontFamily
            color: AppTheme.colourMuted
        }

        Text
        {
            id: learningCaption

            x: root.columnWidth + root.spacing
            width: root.columnWidth * 4 + root.spacing * 3
            horizontalAlignment: Text.AlignHCenter
            text: qsTr("Learning")
            font.pixelSize: AppMetrics.fontMeta
            font.family: AppMetrics.fontFamily
            color: AppTheme.colourMuted
        }

        Text
        {
            anchors.right: parent.right
            text: qsTr("Learned")
            font.pixelSize: AppMetrics.fontMeta
            font.family: AppMetrics.fontFamily
            color: AppTheme.colourMuted
        }
    }
}
