import QtQuick

Rectangle
{
    id: root

    property int size: AppMetrics.avatarSize

    readonly property string initials:
    {
        const source = AppSyncController.accountName.length > 0 ? AppSyncController.accountName
                                                                : AppSyncController.accountEmail.split("@")[0]
        const words = source.split(/[ ._\-]/).filter(Word => Word.length > 0)

        if (words.length === 0)
        {
            return ""
        }

        return words.length >= 2 ? (words[0][0] + words[1][0]).toUpperCase() : words[0].substring(0, 2).toUpperCase()
    }

    implicitWidth: root.size
    implicitHeight: root.size
    radius: width / 2
    color: AppSyncController.signedIn ? AppTheme.colourAccent : AppTheme.colourFaint

    DesktopLabel
    {
        anchors.centerIn: parent
        visible: AppSyncController.signedIn
        text: root.initials
        font.pixelSize: root.size >= AppMetrics.avatarSize ? AppMetrics.fontLabel : AppMetrics.fontMeta
        font.weight: Font.Bold
        color: AppTheme.colourAccentText
    }

    DesktopIcon
    {
        anchors.centerIn: parent
        visible: !AppSyncController.signedIn || root.initials.length === 0
        name: "nav_settings"
        color: AppTheme.colourMuted
    }
}
