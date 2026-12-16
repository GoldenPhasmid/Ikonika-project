import QtQuick
import QtQuick.Layouts

MobileBottomSheet
{
    id: root

    heading: qsTr("Sort")

    property var model: []
    property string currentKey: ""

    signal chosen(string key)

    MobileOptionListPanel
    {
        Repeater
        {
            model: root.model

            delegate: MobileSettingsRow
            {
                id: optionRow

                required property var modelData
                required property int index

                title: optionRow.modelData.label
                lastRow: optionRow.index === root.model.length - 1

                onClicked: root.chosen(optionRow.modelData.key)

                DesktopIcon
                {
                    visible: optionRow.modelData.key === root.currentKey
                    name: "check"
                    width: AppMetrics.iconSizeSmall
                    height: width
                    color: AppTheme.colourText
                }
            }
        }
    }
}
