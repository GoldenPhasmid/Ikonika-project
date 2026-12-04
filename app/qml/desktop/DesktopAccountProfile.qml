import QtQuick
import QtQuick.Layouts

ColumnLayout
{
    id: root

    signal signOutRequested()
    signal eraseRequested()

    readonly property string displayName:
    {
        if (!AppSyncController.signedIn)
        {
            return qsTr("Not signed in")
        }

        if (AppSyncController.accountName.length > 0)
        {
            return AppSyncController.accountName
        }

        return AppSyncController.accountEmail.length > 0 ? AppSyncController.accountEmail : qsTr("Signed in")
    }

    readonly property string statusLine:
    {
        if (AppSyncController.signedIn)
        {
            return AppSyncController.statusText
        }

        return AppSyncController.configured ? ""
                                            : qsTr("Sync is unavailable in this version")
    }

    Layout.fillWidth: true
    spacing: AppMetrics.gapLarge

    DesktopCard
    {
        Layout.fillWidth: true

        RowLayout
        {
            Layout.fillWidth: true
            spacing: AppMetrics.gapMedium

            DesktopAccountAvatar
            {
            }

            ColumnLayout
            {
                Layout.fillWidth: true
                spacing: AppMetrics.gapTight

                DesktopLabel
                {
                    Layout.fillWidth: true
                    text: root.displayName
                    font.pixelSize: AppMetrics.fontLabel
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                DesktopLabel
                {
                    Layout.fillWidth: true
                    visible: AppSyncController.signedIn && AppSyncController.accountName.length > 0
                    text: AppSyncController.accountEmail
                    font.pixelSize: AppMetrics.fontSmall
                    color: AppTheme.colourMuted
                    elide: Text.ElideRight
                }

                DesktopLabel
                {
                    Layout.fillWidth: true
                    visible: root.statusLine.length > 0
                    text: root.statusLine
                    font.pixelSize: AppMetrics.fontSmall
                    color: AppTheme.colourSubtle
                    wrapMode: Text.WordWrap
                }
            }

            DesktopButton
            {
                visible: AppSyncController.needsReconnect
                tone: "primary"
                text: qsTr("Reconnect")

                onClicked: AppSyncController.signIn()
            }

            DesktopButton
            {
                visible: AppSyncController.signedIn && !AppSyncController.needsReconnect
                text: AppSyncController.syncing ? qsTr("Syncing…") : qsTr("Sync now")
                enabled: !AppSyncController.syncing

                onClicked: AppSyncController.syncNow()
            }

            DesktopButton
            {
                visible: AppSyncController.signedIn
                text: qsTr("Switch account")
                enabled: AppSyncController.configured && !AppSyncController.busy

                onClicked: AppSyncController.switchAccount()
            }

            DesktopButton
            {
                tone: AppSyncController.signedIn ? "dangerOutline" : "primary"
                text: AppSyncController.signedIn ? qsTr("Sign out") : qsTr("Sign in with Google")
                enabled: AppSyncController.configured

                onClicked: AppSyncController.signedIn ? root.signOutRequested() : AppSyncController.signIn()
            }
        }
    }
}
