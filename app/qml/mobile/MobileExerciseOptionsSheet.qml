import QtQuick
import QtQuick.Layouts

MobileBottomSheet
{
    id: root

    property var questionSideNames: []
    property int questionSideIndex: 0

    property bool showStageActions: true
    property bool showEditCard: false
    property bool showCompleteStage: true

    property bool showVoiceOption: false
    property bool voiceOn: false
    property bool voiceAvailable: true

    property bool showTypingOption: false
    property bool typingOn: false

    heading: qsTr("Options")

    signal questionSideChosen(int index)
    signal voiceToggled()
    signal typingToggled()
    signal editCardRequested()
    signal restartStageRequested()
    signal completeStageRequested()
    signal endSessionRequested()

    MobileOptionListPanel
    {
        MobileSettingsRow
        {
            visible: root.showVoiceOption
            title: qsTr("Voice")
            description: root.voiceAvailable ? qsTr("Play the prompt aloud")
                                             : qsTr("Turn on sound to hear voice prompts.")

            MobileSettingsToggle
            {
                checked: root.voiceOn && root.voiceAvailable
                interactive: root.voiceAvailable

                onToggled: if (root.voiceAvailable) root.voiceToggled()
            }
        }

        MobileSettingsRow
        {
            visible: root.showTypingOption
            title: qsTr("Hard mode")
            description: qsTr("Type the whole sentence without word tiles.")

            MobileSettingsToggle
            {
                checked: root.typingOn

                onToggled: root.typingToggled()
            }
        }

        MobileSettingsRow
        {
            title: qsTr("Prompt format")
            visible: !root.showStageActions
            lastRow: !root.showStageActions

            MobileSettingsSelect
            {
                label: root.questionSideNames.length > 0
                    ? root.questionSideNames[root.questionSideIndex] : ""

                onClicked: picker.open(qsTr("Prompt format"),
                    root.questionSideNames,
                    root.questionSideIndex,
                        function(index) { root.questionSideChosen(index) })
            }
        }

        MobileSettingsRow
        {
            visible: root.showEditCard
            title: qsTr("Edit card")

            onClicked: root.editCardRequested()

            MobileSettingsChevron {}
        }

        MobileSettingsRow
        {
            visible: root.showStageActions
            title: qsTr("Restart this stage")

            onClicked: root.restartStageRequested()

            MobileSettingsChevron {}
        }

        MobileSettingsRow
        {
            visible: root.showStageActions && root.showCompleteStage
            title: qsTr("Skip to next stage")

            onClicked: root.completeStageRequested()

            MobileSettingsChevron {}
        }

        MobileSettingsRow
        {
            visible: root.showStageActions
            title: qsTr("End session")
            destructive: true
            lastRow: true
            holdToConfirm: true

            onClicked: root.endSessionRequested()
        }
    }

    overlays: MobileSettingsPicker
    {
        id: picker
    }
}
