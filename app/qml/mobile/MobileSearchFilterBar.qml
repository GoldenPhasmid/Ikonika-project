import QtQuick
import QtQuick.Layouts

ColumnLayout
{
    id: root

    property alias searchText: searchField.text
    readonly property alias searchPreeditText: searchField.preeditText
    property string searchPlaceholder: qsTr("Search...")

    property string filterLabel: qsTr("All")
    property bool showFilter: true
    property string sortLabel: ""
    property string sortIconName: ""

    property string counterText: ""

    default property alias extras: extrasSlot.data

    signal searchAccepted()
    signal filterRequested()
    signal sortRequested()
    signal sortDirectionToggled()

    Layout.fillWidth: true
    spacing: AppMetrics.gapWide

    MobileSearchField
    {
        id: searchField

        placeholderText: root.searchPlaceholder

        onAccepted: root.searchAccepted()
    }

    ColumnLayout
    {
        id: extrasSlot

        Layout.fillWidth: true
        visible: implicitHeight > 0
        spacing: 0
    }

    RowLayout
    {
        Layout.fillWidth: true
        spacing: AppMetrics.gapSmall

        MobileSettingsSelect
        {
            visible: root.showFilter
            label: root.filterLabel

            onClicked: root.filterRequested()
        }

        Rectangle
        {
            objectName: "vocabulary_sort_direction"

            visible: root.sortIconName.length > 0
            implicitWidth: implicitHeight
            implicitHeight: 36
            radius: AppMetrics.radiusSmall
            color: directionPress.pressed ? AppTheme.colourBorder : AppTheme.colourFaint

            Accessible.role: Accessible.Button
            Accessible.name: qsTr("Reverse order")
            Accessible.onPressAction: root.sortDirectionToggled()

            Behavior on color { ColorAnimation { duration: AppMetrics.motionFast } }

            DesktopIcon
            {
                anchors.centerIn: parent
                width: AppMetrics.iconSizeSmall
                height: width
                name: root.sortIconName
                color: AppTheme.colourText
            }

            MouseArea
            {
                id: directionPress

                anchors.fill: parent
                anchors.margins: -4
                onClicked: root.sortDirectionToggled()
            }
        }

        MobileSettingsSelect
        {
            label: root.sortLabel

            onClicked: root.sortRequested()
        }

        Item { Layout.fillWidth: true }

        Text
        {
            visible: root.counterText.length > 0
            text: root.counterText
            font.pixelSize: AppMetrics.fontSmall
            font.family: AppMetrics.fontFamily
            color: AppTheme.colourMuted
        }
    }
}
