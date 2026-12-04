import QtQuick
import QtQuick.Layouts

ColumnLayout
{
    id: root

    required property var entry
    required property var store

    readonly property DesktopLanguageEntry language: DesktopLanguageEntry
    {
        entry: root.entry
        store: root.store
    }

    readonly property real fullWidth: button.fullWidth

    spacing: AppMetrics.gapSmall

    DesktopButton
    {
        id: button

        objectName: "reader_dictionary_download"

        Layout.fillWidth: true
        visible: !root.language.fetching
        enabled: root.language.actionable
        focusPolicy: Qt.NoFocus
        tone: "primary"
        iconName: "cloud_download"
        text: root.entry.outdated || !root.entry.compatible
            ? root.language.status
            : qsTr("Download %1 dictionary · %2 MB").arg(root.entry.name).arg(root.language.megabytes(root.entry.bytes))

        onClicked:
        {
            console.info("Learner downloads the", root.entry.code, "dictionary from the reader popup")
            root.language.act()
        }
    }

    RowLayout
    {
        Layout.fillWidth: true
        visible: root.language.fetching
        spacing: AppMetrics.gapSmall

        DesktopProgressBar
        {
            Layout.fillWidth: true
            fill: AppTheme.colourAccent
            progress: root.language.fetchProgress
        }

        DesktopLabel
        {
            text: qsTr("%1%").arg(Math.round(root.language.fetchProgress * 100))
            font.pixelSize: AppMetrics.fontSmall
            color: AppTheme.colourMuted
        }
    }
}
