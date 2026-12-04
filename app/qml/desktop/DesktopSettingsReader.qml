import QtQuick
import QtQuick.Layouts

ColumnLayout
{
    id: root

    Layout.fillWidth: true
    spacing: AppMetrics.gapLarge

    DesktopSettingsGroup
    {
        title: qsTr("Library")

        DesktopSettingsRow
        {
            leftPadding: AppMetrics.gapLarge
            rightPadding: AppMetrics.gapLarge
            text: qsTr("Automatically upload imported books")
            description: qsTr("You can upload books up to 15 MB while signed in.")
            lastRow: true

            DesktopToggle
            {
                objectName: "reader_upload_imported"

                accessibleName: qsTr("Automatically upload imported books")
                on: AppReaderSettings.uploadImportedBooks

                onClicked: AppReaderSettings.uploadImportedBooks = !AppReaderSettings.uploadImportedBooks
            }
        }
    }

    DesktopSettingsGroup
    {
        title: qsTr("PDF")

        DesktopReaderSettingsRows
        {
            showText: false
        }
    }

    DesktopSettingsGroup
    {
        title: qsTr("EPUB, FB2, TXT")

        DesktopReaderSettingsRows
        {
            showPdf: false
        }
    }
}
