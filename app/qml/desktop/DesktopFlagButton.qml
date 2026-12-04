import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

AbstractButton
{
    id: root

    property string code: ""

    implicitWidth: content.implicitWidth + leftPadding + rightPadding
    implicitHeight: AppMetrics.buttonHeight

    leftPadding: AppMetrics.gapSmall
    rightPadding: AppMetrics.gapSmall

    hoverEnabled: !AppMetrics.touchInput

    Accessible.role: Accessible.Button

    contentItem: Item
    {
        RowLayout
        {
            id: content

            anchors.verticalCenter: parent.verticalCenter
            spacing: AppMetrics.gapSmall

            LanguageFlag
            {
                code: root.code.toLowerCase()
                implicitWidth: AppMetrics.flagWidthSmall
                implicitHeight: AppMetrics.flagWidthSmall * 3 / 4
            }

            DesktopLabel
            {
                text: root.code
                font.weight: Font.DemiBold
                color: root.hovered ? AppTheme.colourText : AppTheme.colourSubtle

                Behavior on color { ColorAnimation { duration: AppMetrics.motionFast } }
            }
        }
    }

    background: Rectangle
    {
        radius: AppMetrics.radiusSmall
        color: root.down ? AppTheme.colourPressed
                         : (root.hovered ? AppTheme.colourHover : AppTheme.faded(AppTheme.colourHover, 0))

        Behavior on color { ColorAnimation { duration: AppMetrics.motionFast } }
    }

    HoverHandler
    {
        cursorShape: Qt.PointingHandCursor
    }
}
