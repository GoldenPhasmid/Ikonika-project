import QtQuick
import QtQuick.Layouts

ColumnLayout
{
    id: root

    property var progress: null

    readonly property var locale: Qt.locale(AppLocalization.localeName)
    readonly property int weeks: 13
    readonly property real cellGap: AppMetrics.gapTight
    readonly property real cellSize: Math.max(AppMetrics.gapSmall,
        Math.floor((calendar.width - AppMetrics.contentPadding * 2 - weekdayColumn.implicitWidth - AppMetrics.gapSmall
                    + root.cellGap) / root.weeks - root.cellGap))
    readonly property real column: root.cellSize + root.cellGap
    readonly property StudyDayColours colours: StudyDayColours {}

    property int pickedIndex: -1

    readonly property var shownDay:
    {
        const days = root.progress ? root.progress.days : []

        if (root.pickedIndex >= 0 && root.pickedIndex < days.length)
        {
            return days[root.pickedIndex]
        }

        return days.find(day => day.today) || null
    }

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
        if (!day)
        {
            return ""
        }

        const date = root.locale.toString(day.date, "ddd d MMM")

        if (day.kind !== "day")
        {
            return date
        }

        if (day.learned + day.reviewed === 0)
        {
            return qsTr("%1 · No study").arg(date)
        }

        const studied = qsTr("%1 · %2 learned, %3 reviewed").arg(date).arg(day.learned).arg(day.reviewed)

        return day.goalReached ? qsTr("%1 · Goal reached").arg(studied) : studied
    }

    Layout.fillWidth: true
    spacing: 0

    Component.onCompleted: if (root.progress) root.progress.windowWeeks = root.weeks
    onProgressChanged: if (root.progress) root.progress.windowWeeks = root.weeks

    Connections
    {
        target: root.progress

        function onStatsChanged()
        {
            root.pickedIndex = -1
        }
    }

    component Section: Item
    {
        default property alias content: sectionColumn.data

        Layout.fillWidth: true
        implicitHeight: sectionColumn.implicitHeight + AppMetrics.gapMedium * 2

        ColumnLayout
        {
            id: sectionColumn

            anchors.fill: parent
            anchors.leftMargin: AppMetrics.contentPadding
            anchors.rightMargin: AppMetrics.contentPadding
            anchors.topMargin: AppMetrics.gapMedium
            anchors.bottomMargin: AppMetrics.gapMedium
            spacing: AppMetrics.gapCompact
        }

        Rectangle
        {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.leftMargin: AppMetrics.contentPadding

            width: parent.width - AppMetrics.contentPadding
            height: AppMetrics.borderWidth
            color: AppTheme.colourBorder
        }
    }

    component SmallText: Text
    {
        font.pixelSize: AppMetrics.fontMicro
        font.family: AppMetrics.fontFamily
        color: AppTheme.colourMuted
    }

    Section
    {
        GridLayout
        {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: AppMetrics.gapSmall
            rowSpacing: AppMetrics.gapSmall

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

                        Text
                        {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: figure.modelData.value
                            font.pixelSize: AppMetrics.fontTitle
                            font.weight: Font.DemiBold
                            font.family: AppMetrics.fontFamily
                            color: AppTheme.colourText
                        }

                        Text
                        {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: figure.modelData.label
                            font.pixelSize: AppMetrics.fontMeta
                            font.family: AppMetrics.fontFamily
                            color: AppTheme.colourMuted
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }

    Section
    {
        objectName: "account_vocabulary_stages"

        Text
        {
            Layout.fillWidth: true
            text: qsTr("My Vocabulary")
            font.pixelSize: AppMetrics.fontLabel
            font.weight: Font.Medium
            font.family: AppMetrics.fontFamily
            color: AppTheme.colourText
        }

        VocabularyStairs
        {
            Layout.fillWidth: true

            counts: root.progress ? root.progress.stageCounts : []
            interactive: false
        }
    }

    Section
    {
        id: calendar

        objectName: "account_study_calendar"

        RowLayout
        {
            Layout.fillWidth: true
            spacing: 0

            Text
            {
                Layout.fillWidth: true
                text: root.rangeTitle
                font.pixelSize: AppMetrics.fontLabel
                font.weight: Font.Medium
                font.family: AppMetrics.fontFamily
                color: AppTheme.colourText
                elide: Text.ElideRight
            }

            MobileIconButton
            {
                objectName: "account_study_earlier"

                visible: !!root.progress && (root.progress.canShowEarlier || root.progress.canShowLater)
                Layout.topMargin: -AppMetrics.gapSmall
                Layout.bottomMargin: -AppMetrics.gapSmall
                enabled: !!root.progress && root.progress.canShowEarlier
                opacity: enabled ? 1.0 : 0.3
                iconName: "chevron_left"
                iconSize: AppMetrics.iconSizeSmall
                text: qsTr("Earlier months")

                onClicked: root.progress.showEarlier()
            }

            MobileIconButton
            {
                objectName: "account_study_later"

                visible: !!root.progress && (root.progress.canShowEarlier || root.progress.canShowLater)
                Layout.topMargin: -AppMetrics.gapSmall
                Layout.bottomMargin: -AppMetrics.gapSmall
                Layout.rightMargin: -AppMetrics.gapSmall
                enabled: !!root.progress && root.progress.canShowLater
                opacity: enabled ? 1.0 : 0.3
                iconName: "chevron_right"
                iconSize: AppMetrics.iconSizeSmall
                text: qsTr("Later months")

                onClicked: root.progress.showLater()
            }
        }

        GridLayout
        {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: AppMetrics.gapSmall
            rowSpacing: AppMetrics.gapTight

            Item { implicitWidth: 1; implicitHeight: 1 }

            Item
            {
                Layout.fillWidth: true
                implicitHeight: monthText.implicitHeight

                SmallText
                {
                    id: monthText

                    visible: false
                    text: "M"
                }

                Repeater
                {
                    model: root.monthLabels

                    delegate: SmallText
                    {
                        required property var modelData

                        x: modelData.column * root.column
                        text: modelData.text
                    }
                }
            }

            ColumnLayout
            {
                id: weekdayColumn

                Layout.alignment: Qt.AlignTop
                spacing: root.cellGap

                Repeater
                {
                    model: 7

                    delegate: SmallText
                    {
                        required property int index

                        Layout.preferredHeight: root.cellSize
                        verticalAlignment: Text.AlignVCenter
                        text: index % 2 === 0 ? root.locale.dayName((index + 1) % 7, Locale.ShortFormat) : ""
                    }
                }
            }

            Grid
            {
                Layout.alignment: Qt.AlignTop | Qt.AlignLeft
                rows: 7
                flow: Grid.TopToBottom
                rowSpacing: root.cellGap
                columnSpacing: root.cellGap

                Repeater
                {
                    model: root.progress ? root.progress.days : []

                    delegate: Rectangle
                    {
                        id: cell

                        required property var modelData
                        required property int index

                        readonly property bool outlined: root.pickedIndex >= 0
                            ? root.pickedIndex === cell.index
                            : cell.modelData.today

                        width: root.cellSize
                        height: root.cellSize
                        radius: AppMetrics.gapTight
                        color: root.colours.day(cell.modelData)
                        border.width: cell.modelData.kind === "future" ? AppMetrics.borderWidth : 0
                        border.color: AppTheme.colourBorder

                        Accessible.role: Accessible.StaticText
                        Accessible.name: root.dayDescription(cell.modelData)

                        Rectangle
                        {
                            visible: cell.outlined
                            anchors.fill: parent
                            anchors.margins: -AppMetrics.borderWidth * 2
                            radius: cell.radius + AppMetrics.borderWidth * 2
                            color: "transparent"
                            border.width: AppMetrics.borderWidth
                            border.color: root.pickedIndex >= 0 ? AppTheme.colourText : AppTheme.colourMuted
                        }

                        TapHandler
                        {
                            enabled: cell.modelData.kind === "day"

                            onTapped: root.pickedIndex = cell.index
                        }
                    }
                }
            }

            SmallText
            {
                text: qsTr("Total")
            }

            Item
            {
                objectName: "account_study_week_totals"

                Layout.fillWidth: true
                implicitHeight: monthText.implicitHeight

                Repeater
                {
                    model: root.progress ? root.progress.weekTotals : []

                    delegate: SmallText
                    {
                        required property var modelData
                        required property int index

                        visible: modelData.learned > 0
                        x: index * root.column
                        width: root.cellSize
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData.learned
                        color: root.colours.week(modelData)
                    }
                }
            }
        }

        Text
        {
            objectName: "account_study_day"

            Layout.fillWidth: true
            text: root.dayDescription(root.shownDay)
            font.pixelSize: AppMetrics.fontMeta
            font.family: AppMetrics.fontFamily
            color: AppTheme.colourSubtle
            elide: Text.ElideRight
        }

        Flow
        {
            Layout.fillWidth: true
            spacing: AppMetrics.gapCompact

            Row
            {
                spacing: AppMetrics.gapTight

                SmallText
                {
                    text: qsTr("Daily goal")
                }

                Repeater
                {
                    model: [0, 0.25, 0.5, 0.75, 1]

                    delegate: Rectangle
                    {
                        required property real modelData

                        anchors.verticalCenter: parent.verticalCenter
                        width: AppMetrics.gapCompact
                        height: AppMetrics.gapCompact
                        radius: AppMetrics.gapTight
                        color: root.colours.goal(modelData)
                    }
                }

                SmallText
                {
                    text: qsTr("Reached")
                }
            }

            Row
            {
                spacing: AppMetrics.gapTight

                Repeater
                {
                    model: [0.25, 0.6, 1]

                    delegate: Rectangle
                    {
                        required property real modelData

                        anchors.verticalCenter: parent.verticalCenter
                        width: AppMetrics.gapCompact
                        height: AppMetrics.gapCompact
                        radius: AppMetrics.gapTight
                        color: root.colours.review(modelData)
                    }
                }

                SmallText
                {
                    text: qsTr("Reviews only")
                }
            }
        }
    }

    Section
    {
        id: recall

        objectName: "account_recall_rate"

        readonly property int percent: root.progress ? root.progress.recallPercent : -1
        readonly property int target: root.progress ? root.progress.targetRecallPercent : 0

        RowLayout
        {
            Layout.fillWidth: true
            spacing: AppMetrics.gapCompact

            Text
            {
                Layout.fillWidth: true
                text: qsTr("Recall rate, last 30 days")
                font.pixelSize: AppMetrics.fontLabel
                font.weight: Font.Medium
                font.family: AppMetrics.fontFamily
                color: AppTheme.colourText
                elide: Text.ElideRight
            }

            Text
            {
                text: recall.percent >= 0 ? qsTr("%1%").arg(recall.percent) : qsTr("No reviews yet")
                font.pixelSize: recall.percent >= 0 ? AppMetrics.fontLabel : AppMetrics.fontSmall
                font.weight: recall.percent >= 0 ? Font.DemiBold : Font.Normal
                font.family: AppMetrics.fontFamily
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

            SmallText
            {
                Layout.fillWidth: true
                text: qsTr("0%")
            }

            SmallText
            {
                text: qsTr("Target %1%").arg(recall.target)
            }
        }
    }
}
