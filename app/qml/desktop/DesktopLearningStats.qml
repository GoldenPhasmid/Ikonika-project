import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

ColumnLayout
{
    id: root

    property var progress: null

    readonly property var locale: Qt.locale(AppLocalization.localeName)
    readonly property int weeks: 20
    readonly property real column: AppMetrics.studyCellSize + AppMetrics.gapTight
    readonly property StudyDayColours colours: StudyDayColours {}

    readonly property string studiedText:
    {
        const seconds = root.progress ? root.progress.studySeconds : 0
        const hours = Math.floor(seconds / 3600)

        return hours > 0 ? qsTr("%1 h").arg(hours) : qsTr("%1 min").arg(Math.floor(seconds / 60))
    }

    readonly property var figures: [
        { value: root.progress ? root.progress.streakDays : 0, label: qsTr("day streak") },
        { value: root.progress ? root.progress.goalsReached : 0, label: qsTr("goals reached") },
        { value: root.studiedText, label: qsTr("studied") },
        { value: root.progress ? Number(root.progress.activeVocabulary).toLocaleString(root.locale, "f", 0) : 0,
          label: qsTr("active vocabulary") }
    ]

    function addDays(date, days)
    {
        const moved = new Date(date.getFullYear(), date.getMonth(), date.getDate())
        moved.setDate(moved.getDate() + days)

        return moved
    }

    function monthName(date)
    {
        return root.locale.monthName(date.getMonth(), Locale.ShortFormat)
    }

    readonly property string rangeTitle:
    {
        if (!root.progress || !root.progress.windowStart)
        {
            return ""
        }

        const windowStart = root.progress.windowStart
        const firstStudy = root.progress.firstStudyDate
        const start = firstStudy && firstStudy > windowStart ? firstStudy : windowStart
        const end = root.addDays(windowStart, root.weeks * 7 - 1)
        const startText = start.getFullYear() !== end.getFullYear()
            ? qsTr("%1 %2").arg(root.monthName(start)).arg(start.getFullYear())
            : root.monthName(start)

        return qsTr("%1 – %2 %3").arg(startText).arg(root.monthName(end)).arg(end.getFullYear())
    }

    readonly property var monthLabels:
    {
        const labels = []

        if (!root.progress || !root.progress.windowStart)
        {
            return labels
        }

        let lastColumn = -4

        for (let column = 0; column < root.weeks; ++column)
        {
            const monday = root.addDays(root.progress.windowStart, column * 7)
            let labelled = null

            if (column === 0 && monday.getDate() <= 21)
            {
                labelled = monday
            }
            else
            {
                for (let index = 0; index < 7; ++index)
                {
                    const day = root.addDays(monday, index)

                    if (day.getDate() === 1)
                    {
                        labelled = day
                    }
                }
            }

            if (labelled && column - lastColumn >= 3)
            {
                labels.push({ column: column, text: root.monthName(labelled) })
                lastColumn = column
            }
        }

        return labels
    }

    function dayDescription(day)
    {
        const date = root.locale.toString(day.date, Locale.ShortFormat)

        if (day.kind !== "day")
        {
            return date
        }

        return qsTr("%1: %2 learned, %3 reviewed").arg(date).arg(day.learned).arg(day.reviewed)
    }

    Layout.fillWidth: true
    spacing: 0

    Component.onCompleted: if (root.progress) root.progress.windowWeeks = root.weeks
    onProgressChanged: if (root.progress) root.progress.windowWeeks = root.weeks

    Item
    {
        Layout.fillWidth: true
        implicitHeight: figureRow.implicitHeight + AppMetrics.gapLarge * 2

        RowLayout
        {
            id: figureRow

            anchors.fill: parent
            anchors.margins: AppMetrics.gapLarge
            spacing: AppMetrics.gapSmall

            Repeater
            {
                model: root.figures

                delegate: Rectangle
                {
                    id: figure

                    required property var modelData

                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: figureColumn.implicitHeight + AppMetrics.gapCompact * 2
                    radius: AppMetrics.radiusMedium
                    color: AppTheme.colourSunken

                    Accessible.role: Accessible.StaticText
                    Accessible.name: qsTr("%1 %2").arg(figure.modelData.value).arg(figure.modelData.label)

                    ColumnLayout
                    {
                        id: figureColumn

                        anchors.centerIn: parent
                        width: parent.width - AppMetrics.gapCompact * 2
                        spacing: 0

                        DesktopLabel
                        {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: figure.modelData.value
                            font.pixelSize: AppMetrics.fontTitle
                            font.weight: Font.DemiBold
                        }

                        DesktopLabel
                        {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: figure.modelData.label
                            font.pixelSize: AppMetrics.fontMeta
                            color: AppTheme.colourMuted
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }

        DesktopDivider
        {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: AppMetrics.gapLarge
            anchors.rightMargin: AppMetrics.gapLarge
        }
    }

    Item
    {
        objectName: "account_vocabulary_stages"

        Layout.fillWidth: true
        implicitHeight: stagesColumn.implicitHeight + AppMetrics.gapLarge * 2

        ColumnLayout
        {
            id: stagesColumn

            anchors.fill: parent
            anchors.margins: AppMetrics.gapLarge
            spacing: AppMetrics.gapCompact

            DesktopLabel
            {
                Layout.fillWidth: true
                text: qsTr("My Vocabulary")
                font.weight: Font.Medium
            }

            VocabularyStairs
            {
                Layout.fillWidth: true

                counts: root.progress ? root.progress.stageCounts : []
                interactive: false
            }
        }

        DesktopDivider
        {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: AppMetrics.gapLarge
            anchors.rightMargin: AppMetrics.gapLarge
        }
    }

    Item
    {
        objectName: "account_study_calendar"

        Layout.fillWidth: true
        implicitHeight: calendarColumn.implicitHeight + AppMetrics.gapLarge * 2

        ColumnLayout
        {
            id: calendarColumn

            anchors.fill: parent
            anchors.margins: AppMetrics.gapLarge
            spacing: AppMetrics.gapCompact

            RowLayout
            {
                Layout.fillWidth: true
                spacing: AppMetrics.gapTight

                DesktopLabel
                {
                    Layout.fillWidth: true
                    text: root.rangeTitle
                    font.weight: Font.Medium
                }

                DesktopIconButton
                {
                    objectName: "account_study_earlier"
                    visible: !!root.progress && (root.progress.canShowEarlier || root.progress.canShowLater)
                    iconName: "chevron_left"
                    enabled: !!root.progress && root.progress.canShowEarlier
                    Accessible.name: qsTr("Earlier months")
                    onClicked: root.progress.showEarlier()
                }

                DesktopIconButton
                {
                    objectName: "account_study_later"
                    visible: !!root.progress && (root.progress.canShowEarlier || root.progress.canShowLater)
                    iconName: "chevron_right"
                    enabled: !!root.progress && root.progress.canShowLater
                    Accessible.name: qsTr("Later months")
                    onClicked: root.progress.showLater()
                }
            }

            GridLayout
            {
                columns: 2
                columnSpacing: AppMetrics.gapSmall
                rowSpacing: AppMetrics.gapTight

                Item { implicitWidth: 1; implicitHeight: 1 }

                Item
                {
                    implicitWidth: root.weeks * root.column - AppMetrics.gapTight
                    implicitHeight: monthText.implicitHeight

                    DesktopLabel
                    {
                        id: monthText

                        visible: false
                        text: "M"
                        font.pixelSize: AppMetrics.fontMicro
                    }

                    Repeater
                    {
                        model: root.monthLabels

                        delegate: DesktopLabel
                        {
                            required property var modelData

                            x: modelData.column * root.column
                            text: modelData.text
                            font.pixelSize: AppMetrics.fontMicro
                            color: AppTheme.colourMuted
                        }
                    }
                }

                ColumnLayout
                {
                    Layout.alignment: Qt.AlignTop
                    spacing: AppMetrics.gapTight

                    Repeater
                    {
                        model: 7

                        delegate: DesktopLabel
                        {
                            required property int index

                            Layout.preferredHeight: AppMetrics.studyCellSize
                            verticalAlignment: Text.AlignVCenter
                            text: index % 2 === 0 ? root.locale.dayName((index + 1) % 7, Locale.ShortFormat) : ""
                            font.pixelSize: AppMetrics.fontMicro
                            color: AppTheme.colourMuted
                        }
                    }
                }

                Grid
                {
                    rows: 7
                    flow: Grid.TopToBottom
                    rowSpacing: AppMetrics.gapTight
                    columnSpacing: AppMetrics.gapTight

                    Repeater
                    {
                        model: root.progress ? root.progress.days : []

                        delegate: Rectangle
                        {
                            id: cell

                            required property var modelData

                            width: AppMetrics.studyCellSize
                            height: AppMetrics.studyCellSize
                            radius: AppMetrics.gapTight
                            color: root.colours.day(cell.modelData)
                            border.width: cell.modelData.kind === "future" ? AppMetrics.borderWidth : 0
                            border.color: AppTheme.colourBorder

                            Accessible.role: Accessible.StaticText
                            Accessible.name: root.dayDescription(cell.modelData)

                            ToolTip.visible: cellHover.hovered && cell.modelData.kind === "day"
                            ToolTip.text: root.dayDescription(cell.modelData)
                            ToolTip.delay: AppMetrics.tooltipDelay

                            HoverHandler
                            {
                                id: cellHover
                            }

                            Rectangle
                            {
                                visible: cell.modelData.today
                                anchors.fill: parent
                                anchors.margins: -AppMetrics.borderWidth * 2
                                radius: cell.radius + AppMetrics.borderWidth * 2
                                color: "transparent"
                                border.width: AppMetrics.borderWidth
                                border.color: AppTheme.colourMuted
                            }
                        }
                    }
                }

                DesktopLabel
                {
                    text: qsTr("Total")
                    font.pixelSize: AppMetrics.fontMicro
                    color: AppTheme.colourMuted
                }

                Item
                {
                    objectName: "account_study_week_totals"

                    implicitWidth: root.weeks * root.column - AppMetrics.gapTight
                    implicitHeight: monthText.implicitHeight

                    Repeater
                    {
                        model: root.progress ? root.progress.weekTotals : []

                        delegate: DesktopLabel
                        {
                            required property var modelData
                            required property int index

                            visible: modelData.learned > 0
                            x: index * root.column
                            width: AppMetrics.studyCellSize
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData.learned
                            font.pixelSize: AppMetrics.fontMicro
                            color: root.colours.week(modelData)
                        }
                    }
                }
            }

            RowLayout
            {
                spacing: AppMetrics.gapTight

                DesktopLabel
                {
                    text: qsTr("Daily goal")
                    font.pixelSize: AppMetrics.fontMicro
                    color: AppTheme.colourMuted
                }

                Repeater
                {
                    model: [0, 0.25, 0.5, 0.75, 1]

                    delegate: Rectangle
                    {
                        required property real modelData

                        implicitWidth: AppMetrics.gapCompact
                        implicitHeight: AppMetrics.gapCompact
                        radius: AppMetrics.gapTight
                        color: root.colours.goal(modelData)
                    }
                }

                DesktopLabel
                {
                    text: qsTr("Reached")
                    font.pixelSize: AppMetrics.fontMicro
                    color: AppTheme.colourMuted
                }

                Item { implicitWidth: AppMetrics.gapCompact }

                Repeater
                {
                    model: [0.25, 0.6, 1]

                    delegate: Rectangle
                    {
                        required property real modelData

                        implicitWidth: AppMetrics.gapCompact
                        implicitHeight: AppMetrics.gapCompact
                        radius: AppMetrics.gapTight
                        color: root.colours.review(modelData)
                    }
                }

                DesktopLabel
                {
                    text: qsTr("Reviews only")
                    font.pixelSize: AppMetrics.fontMicro
                    color: AppTheme.colourMuted
                }
            }
        }

        DesktopDivider
        {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: AppMetrics.gapLarge
            anchors.rightMargin: AppMetrics.gapLarge
        }
    }

    Item
    {
        id: recall

        objectName: "account_recall_rate"

        Layout.fillWidth: true
        implicitHeight: recallColumn.implicitHeight + AppMetrics.gapLarge * 2

        readonly property int percent: root.progress ? root.progress.recallPercent : -1
        readonly property int target: root.progress ? root.progress.targetRecallPercent : 0

        ColumnLayout
        {
            id: recallColumn

            anchors.fill: parent
            anchors.margins: AppMetrics.gapLarge
            spacing: AppMetrics.gapSmall

            RowLayout
            {
                Layout.fillWidth: true
                spacing: AppMetrics.gapMedium

                DesktopLabel
                {
                    Layout.fillWidth: true
                    text: qsTr("Recall rate, last 30 days")
                    font.weight: Font.Medium
                }

                DesktopLabel
                {
                    text: recall.percent >= 0 ? qsTr("%1%").arg(recall.percent) : qsTr("No reviews yet")
                    font.weight: recall.percent >= 0 ? Font.DemiBold : Font.Normal
                    color: recall.percent >= 0 ? AppTheme.colourText : AppTheme.colourMuted
                }
            }

            Item
            {
                Layout.fillWidth: true
                implicitHeight: AppMetrics.gapCompact

                DesktopProgressBar
                {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    progress: Math.max(0, recall.percent) / 100
                    fill: AppTheme.colourCorrect
                }

                Rectangle
                {
                    visible: recall.target > 0
                    x: parent.width * recall.target / 100 - width / 2
                    width: AppMetrics.borderWidth * 2
                    height: parent.height
                    radius: width / 2
                    color: AppTheme.colourText
                }
            }

            RowLayout
            {
                Layout.fillWidth: true

                DesktopLabel
                {
                    Layout.fillWidth: true
                    text: qsTr("0%")
                    font.pixelSize: AppMetrics.fontMicro
                    color: AppTheme.colourMuted
                }

                DesktopLabel
                {
                    text: qsTr("Target %1%").arg(recall.target)
                    font.pixelSize: AppMetrics.fontMicro
                    color: AppTheme.colourMuted
                }
            }
        }

        DesktopDivider
        {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: AppMetrics.gapLarge
            anchors.rightMargin: AppMetrics.gapLarge
        }
    }
}
