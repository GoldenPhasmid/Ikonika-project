import QtQuick

MobileBottomSheet
{
    id: root

    signal practiceRequested()
    signal addWordRequested()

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

            onClicked: root.run(root.practiceRequested)

            MobileSettingsChevron {}
        }

        MobileSettingsRow
        {
            objectName: "vocabulary_add_word"

            title: qsTr("Add word")
            lastRow: true

            onClicked: root.run(root.addWordRequested)

            MobileSettingsChevron {}
        }
    }
}
