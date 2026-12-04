import QtQuick
import QtQuick.Layouts

ColumnLayout
{
    id: root

    required property var exportFile
    required property var importFile
    required property var eraseSheet

    Layout.fillWidth: true
    spacing: AppMetrics.gapLarge

    MobileSettingsGroup
    {
        title: qsTr("DATA")

        MobileSettingsRow
        {
            title: qsTr("Export backup")

            onClicked:
            {
                if (Qt.platform.os === "android" || Qt.platform.os === "ios")
                {
                    AppSyncController.shareDatabase()
                    return
                }

                root.exportFile.selectedFile = "file:///ikonika-backup.db"
                root.exportFile.open()
            }

            MobileSettingsChevron {}
        }

        MobileSettingsRow
        {
            title: qsTr("Import backup")
            lastRow: true

            onClicked: root.importFile.open()

            MobileSettingsChevron {}
        }
    }

    MobileSettingsGroup
    {
        title: qsTr("REMOVE")

        MobileSettingsRow
        {
            title: qsTr("Delete all learning data")
            description: qsTr("All languages on this device and in your Google account")
            destructive: true
            lastRow: true

            onClicked: root.eraseSheet.openFresh()

            MobileSettingsChevron {}
        }
    }
}
