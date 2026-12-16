import QtQuick
import QtQuick.Layouts

Item
{
    id: root

    property alias heading: headingLabel.text
    property bool showClose: true
    property real maxHeightFraction: 0.5
    property real bottomInset: 0

    property real keyboardLift: root.keyboardOverlap()
    Behavior on keyboardLift
    {
        NumberAnimation { duration: AppMetrics.motionBase; easing.type: AppMetrics.motionEasing }
    }

    readonly property real panelInset: root.keyboardLift > 0 ? 0 : root.bottomInset
    readonly property real maximumPanelHeight: Math.max(0, Math.min(root.height * root.maxHeightFraction,
                                                                     root.height - root.keyboardLift - AppMetrics.contentPadding))
    readonly property real footerSpace: footerHolder.visible ? footerHolder.implicitHeight + sheetColumn.spacing : 0
    readonly property real maximumBodyHeight: Math.max(0, root.maximumPanelHeight
        - (headingRow.visible ? headingRow.implicitHeight + sheetColumn.spacing : 0)
        - AppMetrics.contentPadding * 3 - root.panelInset - root.footerSpace)

    default property alias content: body.data
    property alias footer: footerHolder.data
    property alias overlays: overlayLayer.data

    signal dismissed()
    signal hidden()

    property real reveal: 0
    property real dragOffset: 0
    Behavior on dragOffset
    {
        enabled: !sheetDrag.active && !root.leaving
        NumberAnimation { duration: AppMetrics.motionBase; easing.type: AppMetrics.motionEasing }
    }

    readonly property real dismissDragRatio: 0.25
    readonly property real dragFade: panel.height > 0 ? Math.max(0, 1 - root.dragOffset / panel.height) : 1
    property bool leaving: false
    property bool hideAfterLeaving: false
    property bool closingItself: false

    function focusInPanel()
    {
        for (let ancestor = root.Window.activeFocusItem; ancestor; ancestor = ancestor.parent)
        {
            if (ancestor === panel)
            {
                return true
            }
        }

        return false
    }

    function keyboardOverlap()
    {
        const keyboard = Qt.inputMethod.keyboardRectangle

        if (!root.visible || !Qt.inputMethod.visible || keyboard.height <= 0 || !root.focusInPanel())
        {
            return 0
        }

        const scale = Qt.platform.os === "android" ? root.Screen.devicePixelRatio : 1

        return Math.max(0, root.height - root.mapFromItem(null, 0, keyboard.y / scale).y)
    }

    function conceal()
    {
        root.closingItself = true
        root.visible = false
        root.closingItself = false
    }

    function present()
    {
        exitAnimation.stop()
        root.leaving = false

        if (root.visible)
        {
            enterAnimation.restart()
        }

        root.visible = true
    }

    function dismiss()
    {
        if (root.leaving)
        {
            return
        }

        root.leave(false)
    }

    function hide()
    {
        if (root.leaving)
        {
            root.hideAfterLeaving = true

            return
        }

        if (root.reveal === 0)
        {
            root.conceal()
            root.hidden()

            return
        }

        root.leave(true)
    }

    function closeOnBack()
    {
        if (root.leaving || root.reveal === 0)
        {
            return false
        }

        root.dismiss()

        return true
    }

    function scrollsAt(scenePosition)
    {
        let item = panel
        let point = panel.mapFromItem(null, scenePosition)

        while (item)
        {
            if (item !== panel && item.contentHeight !== undefined && item.interactive
                && item.contentHeight > item.height + 0.5)
            {
                return true
            }

            const child = item.childAt(point.x, point.y)
            if (!child)
            {
                return false
            }

            point = item.mapToItem(child, point.x, point.y)
            item = child
        }

        return false
    }

    function leave(hideAfterwards)
    {
        root.hideAfterLeaving = hideAfterwards
        root.leaving = true

        enterAnimation.stop()
        exitAnimation.start()
    }

    anchors.fill: parent

    Component.onCompleted:
    {
        if (!root.visible)
        {
            return
        }

        root.forceActiveFocus()
        Qt.inputMethod.hide()
        enterAnimation.restart()
    }

    onVisibleChanged:
    {
        if (root.visible)
        {
            root.forceActiveFocus()
            Qt.inputMethod.hide()

            root.leaving = false
            enterAnimation.restart()

            return
        }

        root.reveal = 0

        if (!root.closingItself)
        {
            exitAnimation.stop()
            root.leaving = false
            root.dismissed()
        }
    }

    NumberAnimation
    {
        id: enterAnimation

        target: root
        property: "reveal"
        from: 0
        to: 1
        duration: AppMetrics.motionSlow
        easing.type: AppMetrics.motionEasing
    }

    NumberAnimation
    {
        id: exitAnimation

        target: root
        property: "reveal"
        to: 0
        duration: AppMetrics.motionBase
        easing.type: AppMetrics.motionEasing

        onFinished:
        {
            root.dragOffset = 0
            root.leaving = false

            if (root.hideAfterLeaving)
            {
                root.conceal()
                root.hidden()

                return
            }

            root.dismissed()
        }
    }

    Rectangle
    {
        anchors.fill: parent
        color: AppTheme.colourText
        opacity: 0.4 * root.reveal * root.dragFade

        MouseArea
        {
            anchors.fill: parent
            enabled: root.reveal > 0
            onClicked: root.dismiss()
        }
    }

    Rectangle
    {
        id: panel

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -height * (1 - root.reveal) - root.dragOffset + root.keyboardLift

        width: Math.min(parent.width, AppMetrics.shellMaximumWidth)
        enabled: !root.leaving

        DragHandler
        {
            id: sheetDrag

            property bool yieldsToScroll: false

            target: null
            xAxis.enabled: false
            grabPermissions: sheetDrag.yieldsToScroll ? PointerHandler.ApprovesTakeOverByAnything
                : PointerHandler.CanTakeOverFromItems | PointerHandler.CanTakeOverFromHandlersOfDifferentType
                  | PointerHandler.ApprovesTakeOverByAnything

            onGrabChanged: function(transition, point)
            {
                if (transition === PointerDevice.GrabPassive)
                {
                    sheetDrag.yieldsToScroll = root.scrollsAt(point.scenePressPosition)
                }
            }

            onActiveTranslationChanged:
            {
                if (sheetDrag.active)
                {
                    root.dragOffset = Math.max(0, sheetDrag.activeTranslation.y)
                }
            }

            onActiveChanged:
            {
                if (sheetDrag.active)
                {
                    return
                }

                if (root.dragOffset >= panel.height * root.dismissDragRatio)
                {
                    console.info("Sheet dragged down to close")
                    root.dismiss()

                    return
                }

                root.dragOffset = 0
            }
        }

        height: Math.min(root.maximumPanelHeight,
                         sheetColumn.implicitHeight + AppMetrics.contentPadding * 3 + root.panelInset)
        topLeftRadius: AppMetrics.radiusLarge
        topRightRadius: AppMetrics.radiusLarge
        bottomLeftRadius: 0
        bottomRightRadius: 0
        color: AppTheme.colourPanel
        clip: true

        MouseArea
        {
            anchors.fill: parent
        }

        ColumnLayout
        {
            id: sheetColumn

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: AppMetrics.contentPadding * 1.5
            spacing: AppMetrics.gapWide

            RowLayout
            {
                id: headingRow

                Layout.fillWidth: true
                visible: headingLabel.text.length > 0 || root.showClose
                spacing: AppMetrics.gapSmall

                Text
                {
                    id: headingLabel

                    Layout.fillWidth: true
                    font.pixelSize: AppMetrics.fontTitle
                    font.weight: Font.DemiBold
                    font.family: AppMetrics.fontFamily
                    color: AppTheme.colourText
                    elide: Text.ElideRight
                }

                MobileIconButton
                {
                    visible: root.showClose

                    iconName: "close"
                    text: qsTr("Close")

                    onClicked: root.dismiss()
                }
            }

            Flickable
            {
                id: bodyScroll

                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(body.implicitHeight, root.maximumBodyHeight)

                contentWidth: width
                contentHeight: body.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout
                {
                    id: body

                    width: bodyScroll.width
                    spacing: AppMetrics.gapWide
                }
            }

            ColumnLayout
            {
                id: footerHolder

                Layout.fillWidth: true
                visible: footerHolder.children.length > 0
                spacing: AppMetrics.gapWide
            }
        }
    }

    Item
    {
        id: overlayLayer

        anchors.fill: parent
    }
}
