import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

ItemDelegate
{
    id: root

    property bool selected: false

    readonly property string displayName:
    {
        if (!AppSyncController.signedIn)
        {
            return qsTr("Not signed in")
        }

        return AppSyncController.accountName.length > 0 ? AppSyncController.accountName : AppSyncController.accountEmail
    }

    readonly property bool showEmail: AppSyncController.signedIn && AppSyncController.accountName.length > 0

    Layout.fillWidth: true
    implicitHeight: AppMetrics.listRowHeight
    leftPadding: AppMetrics.gapCompact
    rightPadding: AppMetrics.gapSmall
    hoverEnabled: !AppMetrics.touchInput
    focusPolicy: Qt.StrongFocus

    Accessible.role: Accessible.PageTab
    Accessible.name: qsTr("Account, %1").arg(root.displayName)
    Accessible.selected: root.selected

    contentItem: RowLayout
    {
        spacing: AppMetrics.gapCompact

        DesktopAccountAvatar
        {
            size: AppMetrics.avatarSizeSmall
        }

        ColumnLayout
        {
            Layout.fillWidth: true
            spacing: 0

            DesktopLabel
            {
                Layout.fillWidth: true
                text: root.displayName
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            DesktopLabel
            {
                Layout.fillWidth: true
                visible: root.showEmail
                text: AppSyncController.accountEmail
                font.pixelSize: AppMetrics.fontMeta
                color: AppTheme.colourMuted
                elide: Text.ElideRight
            }
        }
    }

    background: DesktopSelectionBackground
    {
        selected: root.selected
        hovered: root.hovered
        pressed: root.down
        focused: root.visualFocus
    }

    HoverHandler
    {
        cursorShape: Qt.PointingHandCursor
    }
}
