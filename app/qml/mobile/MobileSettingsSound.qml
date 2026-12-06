import QtQuick
import QtQuick.Layouts

ColumnLayout
{
    id: root

    required property var store
    required property var optionPicker

    readonly property var voices: root.store.platformSpeechVoices
    readonly property int voiceIndex: root.voices.findIndex(function(voice) { return voice.selected })

    Layout.fillWidth: true
    spacing: AppMetrics.gapLarge

    MobileSettingsGroup
    {
        title: qsTr("SOUND")

        MobileSettingsRow
        {
            title: qsTr("Speech")
            description: root.store.audioAvailable ? qsTr("Hear each word aloud.")
                                                   : qsTr("Install a voice to hear words in this language.")

            MobileSettingsToggle
            {
                checked: root.store.audioEnabled
                interactive: root.store.audioAvailable

                onToggled: root.store.audioEnabled = !root.store.audioEnabled
            }
        }

        MobileSettingsRow
        {
            title: qsTr("Play pronunciation automatically")

            MobileSettingsToggle
            {
                checked: root.store.autoSpeak
                interactive: root.store.audioAvailable && root.store.audioEnabled

                onToggled: root.store.autoSpeak = !root.store.autoSpeak
            }
        }

        MobileSettingsRow
        {
            id: voiceRow

            visible: root.voiceIndex >= 0
            title: qsTr("Voice")

            MobileSettingsSelect
            {
                width: Math.min(implicitWidth, voiceRow.width * 0.62)
                label: root.voiceIndex >= 0 ? root.voices[root.voiceIndex].name : ""

                Accessible.role: Accessible.Button
                Accessible.name: voiceRow.title
                Accessible.description: label
                Accessible.onPressAction: clicked()

                onClicked:
                {
                    const voices = root.voices
                    const languageCode = root.store.targetLanguageCode

                    root.optionPicker.open(voiceRow.title, voices.map(function(voice) { return voice.name }),
                                           root.voiceIndex, function(index)
                                           {
                                               root.store.selectPlatformSpeechVoice(languageCode, voices[index].id)
                                           })
                }
            }
        }

        MobileSettingsRow
        {
            visible: Qt.platform.os === "android" || Qt.platform.os === "ios"
            title: qsTr("Get more voices")
            description: Qt.platform.os === "ios" ? qsTr("Settings › Accessibility › Spoken Content › Voices") : ""

            onClicked: if (Qt.platform.os === "android") root.store.openVoiceSettings()

            MobileSettingsChevron { visible: Qt.platform.os === "android" }
        }

        MobileSettingsRow
        {
            title: qsTr("Sound effects")

            MobileSettingsToggle
            {
                checked: AppSoundEffects.enabled

                onToggled: AppSoundEffects.enabled = !AppSoundEffects.enabled
            }
        }

        MobileSettingsSlider
        {
            title: qsTr("Pronunciation speed")

            value: Math.round(root.store.speechSpeed * 100)
            from: Math.round(root.store.minimumSpeechSpeed * 100)
            to: Math.round(root.store.maximumSpeechSpeed * 100)
            step: 5
            suffix: "%"
            interactive: root.store.audioAvailable

            onEdited: function(newValue)
            {
                root.store.speechSpeed = newValue / 100
                root.store.playVoiceSample()
            }
        }

        MobileSettingsSlider
        {
            title: qsTr("Read-aloud speed")

            value: Math.round(root.store.sentenceSpeechSpeed * 100)
            from: Math.round(root.store.minimumSpeechSpeed * 100)
            to: Math.round(root.store.maximumSpeechSpeed * 100)
            step: 5
            suffix: "%"
            interactive: root.store.audioAvailable

            onEdited: function(newValue)
            {
                root.store.sentenceSpeechSpeed = newValue / 100
                root.store.playSentenceVoiceSample()
            }
        }

        MobileSettingsSlider
        {
            title: qsTr("Pause between sentences")
            lastRow: true

            value: Math.round(root.store.sentencePause * 100)
            from: 0
            to: Math.round(root.store.maximumSentencePause * 100)
            step: 5
            valueText: qsTr("%1 s").arg((value / 100).toFixed(2))
            interactive: root.store.audioAvailable

            onEdited: function(newValue) { root.store.sentencePause = newValue / 100 }
        }
    }
}
