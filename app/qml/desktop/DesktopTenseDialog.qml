import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

DesktopDialog
{
    id: root

    property var tenses: []
    property var groups: []

    signal chosen(string tense)
    signal groupToggled(string group, bool selected)

    title: qsTr("Tense")

    function describe(tense)
    {
        if (!tense.enabled && tense.fromTriage)
        {
            return qsTr("%1 of %2 verbs studied").arg(tense.count).arg(tense.wanted)
        }

        if (!tense.enabled)
        {
            return tense.count === 0 ? qsTr("No verbs available")
                                     : qsTr("%1 of %2 verbs available").arg(tense.count).arg(tense.wanted)
        }

        if (tense.fromTriage)
        {
            return qsTr("New verbs")
        }

        return qsTr("%n verbs available", "", tense.count)
    }

    ColumnLayout
    {
        Layout.fillWidth: true
        visible: root.groups.length > 0
        spacing: AppMetrics.gapSmall

        DesktopLabel
        {
            text: qsTr("Verb groups")
            font.pixelSize: AppMetrics.fontSmall
            font.weight: Font.DemiBold
            color: AppTheme.colourSubtle
        }

        Rectangle
        {
            implicitWidth: groupRow.implicitWidth + AppMetrics.borderWidth * 2
            implicitHeight: AppMetrics.chipHeight

            radius: AppMetrics.radiusMedium
            color: "transparent"
            border.width: AppMetrics.borderWidth
            border.color: AppTheme.colourBorder

            RowLayout
            {
                id: groupRow

                anchors.fill: parent
                anchors.margins: AppMetrics.borderWidth
                spacing: 0

                Repeater
                {
                    model: root.groups

                    delegate: Button
                    {
                        id: groupKey

                        required property var modelData
                        required property int index

                        readonly property bool on: groupKey.modelData.selected
                        readonly property bool first: groupKey.index === 0
                        readonly property bool last: groupKey.index === root.groups.length - 1
                        readonly property real innerRadius: AppMetrics.radiusMedium - AppMetrics.borderWidth

                        objectName: "verb_group_" + groupKey.modelData.key

                        Layout.fillHeight: true

                        text: groupKey.modelData.label
                        leftPadding: AppMetrics.gapCompact
                        rightPadding: AppMetrics.gapCompact
                        topPadding: 0
                        bottomPadding: 0
                        hoverEnabled: !AppMetrics.touchInput
                        focusPolicy: Qt.StrongFocus

                        Accessible.role: Accessible.CheckBox
                        Accessible.checkable: true
                        Accessible.checked: groupKey.on

                        onClicked: root.groupToggled(groupKey.modelData.key, !groupKey.on)

                        contentItem: DesktopLabel
                        {
                            text: groupKey.text
                            verticalAlignment: Text.AlignVCenter
                            font.pixelSize: AppMetrics.fontSmall
                            font.weight: Font.Medium
                            color: groupKey.on ? AppTheme.colourText : AppTheme.colourMuted

                            Behavior on color { ColorAnimation { duration: AppMetrics.motionFast } }
                        }

                        background: Rectangle
                        {
                            topLeftRadius: groupKey.first ? groupKey.innerRadius : 0
                            bottomLeftRadius: groupKey.first ? groupKey.innerRadius : 0
                            topRightRadius: groupKey.last ? groupKey.innerRadius : 0
                            bottomRightRadius: groupKey.last ? groupKey.innerRadius : 0
                            color:
                            {
                                if (groupKey.on)
                                {
                                    return AppTheme.faded(AppTheme.colourText, groupKey.hovered ? AppTheme.alphaMedium : AppTheme.alphaSoft)
                                }

                                return groupKey.hovered ? AppTheme.colourHover : AppTheme.faded(AppTheme.colourHover, 0)
                            }

                            Behavior on color { ColorAnimation { duration: AppMetrics.motionFast } }

                            Rectangle
                            {
                                visible: !groupKey.first
                                width: AppMetrics.borderWidth
                                height: parent.height
                                color: AppTheme.colourBorder
                            }

                            DesktopFocusRing
                            {
                                visible: groupKey.visualFocus
                                baseRadius: groupKey.innerRadius
                            }
                        }

                        HoverHandler
                        {
                            cursorShape: Qt.PointingHandCursor
                        }
                    }
                }
            }
        }
    }

    DesktopChoiceGrid
    {
        namePrefix: "tense_"
        choices: root.tenses.map(function(tense)
        {
            return {
                key: tense.key,
                label: tense.label,
                caption: root.describe(tense),
                enabled: tense.enabled
            }
        })

        onActivated: function(key) { root.closeThen(function() { root.chosen(key) }) }
    }

    footer: DesktopButton
    {
        large: true
        tone: "ghost"
        text: qsTr("Cancel")

        onClicked: root.close()
    }
}
