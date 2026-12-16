import QtQuick
import QtQuick.Layouts

MobileBottomSheet
{
    id: root

    heading: qsTr("Tense")
    maxHeightFraction: 0.8

    property var tenses: []
    property var groups: []

    signal chosen(string tense)
    signal groupToggled(string group, bool selected)

    function describe(tense)
    {
        if (tense.description !== undefined)
        {
            return tense.description
        }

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

        return tense.count === 1 ? qsTr("1 verb available") : qsTr("%1 verbs available").arg(tense.count)
    }

    MobileOptionListPanel
    {
        MobileFilterChipRow
        {
            visible: root.groups.length > 0
            title: qsTr("Verb groups")
            fillWidth: true
            showCounts: false
            options: root.groups

            onChosen: function(option) { root.groupToggled(option.key, !option.selected) }
        }

        Repeater
        {
            model: root.tenses

            delegate: MobileSettingsRow
            {
                id: tenseRow

                required property var modelData
                required property int index

                title: tenseRow.modelData.label
                description: root.describe(tenseRow.modelData)
                lastRow: tenseRow.index === root.tenses.length - 1
                enabled: tenseRow.modelData.enabled
                opacity: tenseRow.modelData.enabled ? 1.0 : 0.4

                onClicked: root.chosen(tenseRow.modelData.key)
            }
        }
    }
}
