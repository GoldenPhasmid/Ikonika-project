import QtQuick
import QtQuick.Layouts

DesktopFormPage
{
    id: root

    signal done()

    maximumWidth: AppMetrics.dialogWidth

    onVisibleChanged:
    {
        if (root.visible)
        {
            console.info("Setup shows the Quick Add practice")
        }
    }

    DesktopLabel
    {
        Layout.fillWidth: true
        text: qsTr("Translate text from other apps")
        font.pixelSize: AppMetrics.fontHeadline
        font.weight: Font.DemiBold
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap

        Accessible.role: Accessible.Heading
        Accessible.name: text
    }

    DesktopLabel
    {
        Layout.fillWidth: true
        text: qsTr("While Ikonika is running, select a word or sentence in another app. Hold Ctrl and press C twice to translate it. Press Ctrl+Alt+Space to type text in Quick Add.")
        color: AppTheme.colourMuted
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }

    DesktopSettingsGroup
    {
        outlineColour: AppOnboarding.quickAddPracticed ? AppTheme.colourCorrect : AppTheme.colourBorder

        TextEdit
        {
            id: sentence

            objectName: "onboarding_quick_add_sentence"

            Layout.fillWidth: true
            Layout.margins: AppMetrics.gapLarge

            text: AppOnboarding.practiceSentence
            color: AppTheme.colourText
            font.pixelSize: AppMetrics.fontLead
            font.family: AppMetrics.fontFamily
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            horizontalAlignment: TextEdit.AlignHCenter
            readOnly: true
            selectByMouse: true
            selectByKeyboard: true
            persistentSelection: true
            cursorVisible: false
            selectionColor: AppTheme.colourAccent
            selectedTextColor: AppTheme.colourAccentText

            Accessible.role: Accessible.Paragraph
            Accessible.name: text

            Keys.onPressed: function(event)
            {
                if (event.matches(StandardKey.Copy))
                {
                    sentence.copy()
                    event.accepted = true
                }
            }

            HoverHandler
            {
                cursorShape: Qt.IBeamCursor
            }
        }
    }

    DesktopLabel
    {
        Layout.fillWidth: true
        visible: AppOnboarding.quickAddPracticed
        text: qsTr("Quick Add works even after you close the Ikonika window.")
        font.pixelSize: AppMetrics.fontSmall
        color: AppTheme.colourCorrect
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }

    footer: [
        DesktopFormButton
        {
            objectName: "onboarding_quick_add_skip"

            visible: !AppOnboarding.quickAddPracticed
            text: qsTr("Skip")

            onClicked:
            {
                console.info("Setup skipped the Quick Add practice")
                root.done()
            }
        },
        DesktopFormButton
        {
            objectName: "onboarding_start"

            tone: "primary"
            text: qsTr("Start learning")
            keyHint: qsTr("Enter")
            shortcutKeys: ["Return", "Enter"]
            enabled: AppOnboarding.quickAddPracticed

            onClicked: root.done()
        }
    ]
}
