import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

ColumnLayout
{
    id: root

    required property var store

    Layout.fillWidth: true
    spacing: AppMetrics.gapLarge

    DesktopSettingsGroup
    {
        title: qsTr("General")

        DesktopSettingsRow
        {
            text: qsTr("Theme")

            DesktopSelect
            {
                Layout.fillWidth: false
                Layout.preferredWidth: AppMetrics.settingsControlWidth
                heading: qsTr("Theme")
                options: AppTheme.themeNames
                currentIndex: AppTheme.themeIndex

                onChosen: function(index) { AppTheme.themeIndex = index }
            }
        }

        DesktopSettingsRow
        {
            text: qsTr("Open Ikonika at startup")
            lastRow: quickLookupService === null

            DesktopToggle
            {
                objectName: "settings_launch_at_startup"

                accessibleName: qsTr("Open Ikonika at startup")
                on: AppReminder.launchAtStartup

                onClicked: AppReminder.launchAtStartup = !AppReminder.launchAtStartup
            }
        }

        DesktopSettingsRow
        {
            visible: quickLookupService !== null
            lastRow: true
            text: qsTr("Quick Add")
            description: qsTr("Select text, hold Ctrl, then press C twice.")

            DesktopToggle
            {
                accessibleName: qsTr("Quick Add")
                on: quickLookupService !== null && quickLookupService.enabled

                onClicked: quickLookupService.enabled = !quickLookupService.enabled
            }
        }
    }

    DesktopSettingsGroup
    {
        title: qsTr("Languages")

        DesktopSettingsRow
        {
            text: qsTr("Interface language")

            DesktopSelect
            {
                objectName: "settings_interface_language"

                Layout.fillWidth: false
                Layout.preferredWidth: AppMetrics.settingsControlWidth
                heading: qsTr("Interface language")
                options: AppLocalization.languageNames
                flagCodes: AppLocalization.languageCodes
                currentIndex: AppLocalization.languageIndex

                onChosen: function(index) { AppLocalization.languageIndex = index }
            }
        }

        DesktopSettingsRow
        {
            text: qsTr("Learning language")
            description: qsTr("%1 words in the dictionary").arg(Number(root.store.dictionaryWordCount).toLocaleString(Qt.locale(), "f", 0))

            DesktopDropdownButton
            {
                id: languageButton

                objectName: "settings_target_language"

                Layout.fillWidth: false
                Layout.preferredWidth: AppMetrics.settingsControlWidth
                popover: languagePopover
                text: root.store.targetLanguageName

                Accessible.name: qsTr("Learning language: %1").arg(text)

                DesktopLanguagePopover
                {
                    id: languagePopover

                    store: root.store
                    y: languageButton.height + AppMetrics.gapTight
                    width: languageButton.width
                }
            }
        }

        DesktopSettingsRow
        {
            text: qsTr("Your language")
            lastRow: true

            DesktopSelect
            {
                objectName: "settings_native_language"

                Layout.fillWidth: false
                Layout.preferredWidth: AppMetrics.settingsControlWidth
                heading: qsTr("Your language")
                options: root.store.nativeLanguageNames
                flagCodes: root.store.nativeLanguageCodes
                currentIndex: root.store.nativeLanguageIndex
                enabled: root.store.nativeLanguageNames.length > 1

                onChosen: function(index) { root.store.nativeLanguageIndex = index }
            }
        }
    }

    DesktopSettingsGroup
    {
        title: qsTr("Exercises")

        DesktopSettingsRow
        {
            text: qsTr("Show articles")
            description: qsTr("If an article is required, include it in typed answers even when it's hidden.")

            DesktopToggle
            {
                accessibleName: qsTr("Show articles")
                on: root.store.showArticle

                onClicked: root.store.showArticle = !root.store.showArticle
            }
        }

        DesktopSettingsRow
        {
            text: qsTr("Read articles aloud")
            description: qsTr("Turn this off to hear the word without its article.")

            DesktopToggle
            {
                accessibleName: qsTr("Read articles aloud")
                on: root.store.speakArticle
                enabled: root.store.audioAvailable

                onClicked: root.store.speakArticle = !root.store.speakArticle
            }
        }

        DesktopSettingsRow
        {
            text: qsTr("Require the article")
            description: qsTr("Type the article before the word.")

            DesktopToggle
            {
                accessibleName: qsTr("Require the article")
                on: !root.store.allowMissingArticle

                onClicked: root.store.allowMissingArticle = !root.store.allowMissingArticle
            }
        }

        DesktopSettingsRow
        {
            text: qsTr("Practise %1 forms").arg(root.store.optionalPronoun)
            description: qsTr("Turn this off to skip %1 in conjugation practice.").arg(root.store.optionalPronoun)
            visible: root.store.optionalPronoun.length > 0

            DesktopToggle
            {
                accessibleName: qsTr("Practise %1 forms").arg(root.store.optionalPronoun)
                on: root.store.learnOptionalPronoun

                onClicked: root.store.learnOptionalPronoun = !root.store.learnOptionalPronoun
            }
        }

        DesktopSettingsSlider
        {
            title: qsTr("Cards per exercise")
            value: root.store.cardsPerExercise
            from: 5
            to: 20
            step: 5
            lastRow: true

            onEdited: function(newValue) { root.store.cardsPerExercise = newValue }
        }
    }

    DesktopSettingsGroup
    {
        title: qsTr("Dictionary")

        DesktopSettingsRow
        {
            text: qsTr("Web search engine")

            DesktopSelect
            {
                objectName: "settings_web_search_source"

                Layout.fillWidth: false
                Layout.preferredWidth: AppMetrics.settingsControlWidth
                heading: qsTr("Web search engine")
                options: root.store.webSearchSourceNames
                currentIndex: root.store.webSearchSourceIndex
                enabled: root.store.webSearchSourceNames.length > 1

                onChosen: function(index) { root.store.webSearchSourceIndex = index }
            }
        }

        DesktopSettingsSlider
        {
            title: qsTr("Examples per meaning")
            value: root.store.examplesPerSense
            from: 0
            to: 5
            lastRow: true

            onEdited: function(newValue) { root.store.examplesPerSense = newValue }
        }
    }

    DesktopSettingsGroup
    {
        title: qsTr("Appearance")

        DesktopSettingsRow
        {
            text: qsTr("Colour nouns by gender")

            DesktopToggle
            {
                objectName: "settings_colour_by_gender"

                accessibleName: qsTr("Colour nouns by gender")
                on: AppTheme.colourByGender

                onClicked: AppTheme.colourByGender = !AppTheme.colourByGender
            }
        }

        DesktopSettingsRow
        {
            text: qsTr("Colour verbs by conjugation group")

            DesktopToggle
            {
                objectName: "settings_colour_by_verb_group"

                accessibleName: qsTr("Colour verbs by conjugation group")
                on: AppTheme.colourByVerbGroup

                onClicked: AppTheme.colourByVerbGroup = !AppTheme.colourByVerbGroup
            }
        }

        DesktopSettingsRow
        {
            text: qsTr("Animated transitions")
            lastRow: true

            DesktopToggle
            {
                accessibleName: qsTr("Animated transitions")
                on: AppMetrics.transitionsEnabled

                onClicked: AppMetrics.transitionsEnabled = !AppMetrics.transitionsEnabled
            }
        }
    }
}
