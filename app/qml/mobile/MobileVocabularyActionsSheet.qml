import QtQuick

MobileBottomSheet
{
    id: root

    signal practiceRequested()

    function run(action)
    {
        action()
        root.dismiss()
    }

    heading: qsTr("My Vocabulary")

    MobileOptionListPanel
    {
        MobileSettingsRow
        {
            objectName: "vocabulary_action_practice"

            title: qsTr("Practice")

            lastRow: true

            onClicked: root.run(root.practiceRequested)

            MobileSettingsChevron {}
        }
    }
}
