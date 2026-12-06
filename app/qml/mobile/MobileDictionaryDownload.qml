import QtQuick
import QtQuick.Layouts

MobileWideButton
{
    id: root

    required property var entry
    required property var store

    readonly property DesktopLanguageEntry language: DesktopLanguageEntry
    {
        entry: root.entry
        store: root.store
    }

    readonly property real fullWidth: labelMetrics.advanceWidth + AppMetrics.gapLarge * 2

    objectName: "lookup_download_dictionary"
    interactive: root.language.actionable
    label: root.language.fetching || root.entry.outdated || !root.entry.compatible
        ? root.language.status
        : qsTr("Download %1 dictionary · %2 MB").arg(root.entry.name).arg(root.language.megabytes(root.entry.bytes))

    TextMetrics
    {
        id: labelMetrics

        text: root.label
        font.pixelSize: AppMetrics.fontLabel
        font.weight: Font.DemiBold
        font.family: AppMetrics.fontFamily
    }

    onClicked:
    {
        if (!root.language.actionable)
        {
            return
        }

        console.info("Learner downloads the", root.entry.code, "dictionary from the reader lookup")
        root.language.act()
    }
}
