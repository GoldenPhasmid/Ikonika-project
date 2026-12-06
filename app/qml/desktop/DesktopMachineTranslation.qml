import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

ColumnLayout
{
    id: root

    required property var lookup
    required property string term

    property int rowInset: -AppMetrics.gapSmall

    signal addRequested(string word, string translation)

    readonly property bool translated: root.lookup.machineTranslation.length > 0

    Layout.fillWidth: true
    spacing: AppMetrics.gapSmall

    DesktopLabel
    {
        Layout.fillWidth: true
        visible: root.lookup.formTerm.length === 0 && root.lookup.machinePack.offered
        text: qsTr("Automatic translation · %1").arg(root.lookup.machinePack.pairLabel)
        font.weight: Font.DemiBold
        wrapMode: Text.WordWrap
    }

    DesktopWordRow
    {
        objectName: "machine_translation_form"

        Layout.fillWidth: true
        Layout.leftMargin: root.rowInset
        Layout.rightMargin: root.rowInset
        visible: root.lookup.formTerm.length > 0
        enabled: !root.lookup.translating && (root.translated || (root.lookup.machinePack.offered && !root.lookup.machinePack.downloading))
        word: root.lookup.formTerm
        translation: root.lookup.translating ? qsTr("Translating...")
            : root.translated ? root.lookup.machineTranslation
            : root.lookup.machinePack.downloading ? qsTr("Downloading translation · %1%").arg(Math.round(root.lookup.machinePack.progress * 100))
            : root.lookup.machinePack.bytes > 0 ? qsTr("Download translation · %1 MB").arg(Math.round(root.lookup.machinePack.bytes / (1024 * 1024)))
            : qsTr("Download translation")
        partOfSpeech: root.translated ? root.lookup.formReading : ""

        onClicked:
        {
            if (root.translated)
            {
                root.addRequested(root.lookup.formTerm, root.lookup.machineTranslation)

                return
            }

            root.lookup.machinePack.download()
        }
    }

    Button
    {
        id: entry

        objectName: "machine_translation"

        readonly property real textHeight: Math.max(56, translationText.implicitHeight + topPadding + bottomPadding)

        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 56
        Layout.maximumHeight: entry.textHeight
        implicitHeight: entry.textHeight
        padding: AppMetrics.gapMedium
        visible: (root.lookup.translating || root.translated) && root.lookup.formTerm.length === 0
        enabled: root.translated && !root.lookup.translating
        hoverEnabled: !AppMetrics.touchInput
        focusPolicy: Qt.StrongFocus
        text: root.term

        Accessible.name: qsTr("Add %1").arg(root.term)
        Accessible.description: root.lookup.machineTranslation

        onClicked: root.addRequested(root.term, root.lookup.machineTranslation)

        background: Rectangle
        {
            radius: AppMetrics.radiusMedium
            color: entry.down || entry.hovered ? AppTheme.colourFaint : AppTheme.colourPanel
            border.width: AppMetrics.borderWidth
            border.color: entry.visualFocus ? AppTheme.colourAccent : AppTheme.colourBorder
        }

        contentItem: Flickable
        {
            id: scroller

            contentWidth: width
            contentHeight: translationText.implicitHeight
            interactive: scroller.contentHeight > scroller.height
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            ScrollBar.vertical: DesktopScrollBar {}

            Text
            {
                id: translationText

                width: scroller.width
                text: root.lookup.machineTranslation.length > 0 ? root.lookup.machineTranslation : qsTr("Translating...")
                color: root.lookup.translating ? AppTheme.colourMuted : AppTheme.colourText
                font.pixelSize: AppMetrics.fontLead
                font.family: AppMetrics.fontFamily
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText

                TapHandler
                {
                    enabled: entry.enabled && scroller.interactive

                    onTapped: entry.clicked()
                }
            }
        }
    }

    DesktopTranslationDownload
    {
        source: root.lookup.machinePack
        buttonName: "machine_translation_download"

        Layout.fillWidth: true
        visible: root.lookup.formTerm.length === 0 && root.lookup.machinePack.offered
    }
}
