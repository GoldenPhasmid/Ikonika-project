import QtQuick
import QtQuick.Layouts

Item
{
    id: root

    property string accessibleName: ""
    property int accessibleRole: Accessible.PageTabList
    property bool rightSide: false
    property real panelWidth: Math.min(root.width - AppMetrics.buttonHeightLarge * 2, AppMetrics.categoryPaneWidth * 1.4)
    property real reveal: 0
    readonly property real keepOpenReveal: 0.7

    default property alias content: column.data

    function open()
    {
        root.visible = true
        hideAnimation.stop()
        showAnimation.restart()
    }

    function close()
    {
        showAnimation.stop()
        hideAnimation.restart()
    }

    function closeOnBack()
    {
        if (hideAnimation.running)
        {
            return false
        }

        root.close()

        return true
    }

    visible: false

    NumberAnimation
    {
        id: showAnimation

        target: root
        property: "reveal"
        to: 1
        duration: AppMetrics.motionSlow
        easing.type: AppMetrics.motionEasing
    }

    NumberAnimation
    {
        id: hideAnimation

        target: root
        property: "reveal"
        to: 0
        duration: AppMetrics.motionBase
        easing.type: AppMetrics.motionEasing

        onFinished: root.visible = false
    }

    DragHandler
    {
        id: closeDrag

        target: null
        yAxis.enabled: false
        enabled: !hideAnimation.running

        onActiveTranslationChanged:
        {
            if (!closeDrag.active || panel.width <= 0)
            {
                return
            }

            const inward = root.rightSide ? closeDrag.activeTranslation.x : -closeDrag.activeTranslation.x

            root.reveal = Math.max(0, Math.min(1, 1 - inward / panel.width))
        }

        onActiveChanged:
        {
            if (closeDrag.active)
            {
                showAnimation.stop()

                return
            }

            if (root.reveal < root.keepOpenReveal)
            {
                console.info("Side panel swiped closed")
                root.close()

                return
            }

            showAnimation.restart()
        }
    }

    Rectangle
    {
        anchors.fill: parent
        color: AppTheme.colourScrim
        opacity: root.reveal

        MouseArea
        {
            anchors.fill: parent

            onClicked: root.close()
        }
    }

    Rectangle
    {
        id: panel

        x: root.rightSide ? root.width - width * root.reveal : -width * (1 - root.reveal)
        width: Math.max(0, root.panelWidth)
        height: root.height
        color: AppTheme.colourPanel
        topLeftRadius: root.rightSide ? AppMetrics.radiusLarge : 0
        bottomLeftRadius: topLeftRadius
        topRightRadius: root.rightSide ? 0 : AppMetrics.radiusLarge
        bottomRightRadius: topRightRadius

        Accessible.role: root.accessibleRole
        Accessible.name: root.accessibleName

        MouseArea
        {
            anchors.fill: parent
        }

        ColumnLayout
        {
            id: column

            anchors.fill: parent
            anchors.topMargin: root.SafeArea.margins.top + AppMetrics.gapMedium
            anchors.bottomMargin: root.SafeArea.margins.bottom + AppMetrics.contentPadding
            anchors.leftMargin: AppMetrics.gapSmall
            anchors.rightMargin: AppMetrics.gapSmall
            spacing: 0
        }
    }
}
