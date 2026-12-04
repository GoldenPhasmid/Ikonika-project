import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Shapes

Button
{
    id: root

    property string iconName: ""
    property string caption: ""
    property string count: ""
    property bool completed: false
    property bool primary: false
    property bool compact: false
    property bool blocked: false
    property color tone: "transparent"
    property color ink: "transparent"
    property color deep: "transparent"

    signal activated()
    signal blockedClicked()

    readonly property bool toned: root.tone.a > 0
    readonly property bool filled: root.primary && !root.blocked
    readonly property bool locked: root.blocked && !root.primary && !root.toned
    readonly property bool revealed: root.hovered && !root.blocked
    readonly property color contentColour:
    {
        if (root.toned)
        {
            return root.ink
        }

        if (root.filled)
        {
            return AppTheme.colourPanel
        }

        return root.primary || root.locked || root.completed ? AppTheme.colourMuted : AppTheme.colourText
    }

    Layout.fillWidth: true
    implicitHeight: root.compact ? AppMetrics.sessionTileHeightCompact : AppMetrics.sessionTileHeight

    leftPadding: root.compact ? AppMetrics.gapCompact : AppMetrics.gapWide
    rightPadding: root.compact ? AppMetrics.gapCompact : AppMetrics.gapWide
    topPadding: root.compact ? AppMetrics.gapCompact : AppMetrics.gapWide
    bottomPadding: root.compact ? AppMetrics.gapCompact : AppMetrics.gapWide

    hoverEnabled: !AppMetrics.touchInput
    focusPolicy: Qt.StrongFocus

    z: root.hovered ? 1 : 0
    scale: root.revealed ? AppMetrics.coverHoverScale : 1.0

    Behavior on scale { NumberAnimation { duration: AppMetrics.motionBase; easing.type: Easing.OutCubic } }

    Accessible.name:
    {
        if (root.completed)
        {
            return qsTr("%1, today's goal complete").arg(root.text)
        }

        return root.count.length > 0 ? qsTr("%1, %2").arg(root.text).arg(root.count) : root.text
    }
    Accessible.description: root.caption

    onClicked: root.blocked ? root.blockedClicked() : root.activated()

    contentItem: Item
    {
        Item
        {
            anchors.fill: parent
            visible: !root.compact

            DesktopIcon
            {
                anchors.left: parent.left
                anchors.top: parent.top
                width: AppMetrics.iconSize + AppMetrics.gapTight
                height: width
                name: root.locked ? "lock" : root.iconName
                color: root.contentColour
            }

            ColumnLayout
            {
                anchors.left: parent.left
                anchors.right: countSlot.left
                anchors.rightMargin: AppMetrics.gapMedium
                anchors.bottom: parent.bottom
                spacing: AppMetrics.gapTight

                DesktopLabel
                {
                    Layout.fillWidth: true
                    text: root.text
                    font.pixelSize: AppMetrics.fontTitle
                    font.weight: Font.Bold
                    color: root.contentColour
                    elide: Text.ElideRight
                }

                DesktopLabel
                {
                    Layout.fillWidth: true
                    visible: root.caption.length > 0
                    text: root.caption
                    font.pixelSize: AppMetrics.fontSmall
                    color: root.contentColour
                    opacity: AppTheme.opacitySecondary
                    elide: Text.ElideRight
                }
            }

            Item
            {
                id: countSlot

                readonly property real shift: arrow.width + (figure.width > 0 ? AppMetrics.gapSmall : 0)

                anchors.right: parent.right
                anchors.bottom: parent.bottom
                width: figure.width + countSlot.shift
                height: Math.max(figure.height, arrow.height)
                clip: true

                Item
                {
                    id: figure

                    anchors.bottom: parent.bottom
                    x: root.revealed ? 0 : countSlot.shift
                    width: root.completed ? check.width : heroCount.implicitWidth
                    height: root.completed ? check.height : heroCount.implicitHeight

                    Behavior on x { NumberAnimation { duration: AppMetrics.motionBase; easing.type: AppMetrics.motionEasing } }

                    DesktopLabel
                    {
                        id: heroCount

                        anchors.bottom: parent.bottom
                        visible: !root.completed
                        text: root.count
                        font.pixelSize: AppMetrics.heroFigureSize
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                        color: root.contentColour
                    }

                    DesktopIcon
                    {
                        id: check

                        anchors.bottom: parent.bottom
                        visible: root.completed
                        width: AppMetrics.iconSize + AppMetrics.gapSmall
                        height: width
                        name: "check"
                        color: root.contentColour
                    }
                }

                TextMetrics
                {
                    id: countMetrics

                    font: heroCount.font
                    text: root.count
                }

                DesktopIcon
                {
                    id: arrow

                    readonly property real centre: root.completed
                        ? figure.y + figure.height / 2
                        : figure.y + heroCount.y + heroCount.baselineOffset
                          + countMetrics.tightBoundingRect.y + countMetrics.tightBoundingRect.height / 2

                    x: root.revealed ? countSlot.width - width : countSlot.width
                    y: arrow.centre - height / 2
                    width: AppMetrics.iconSize + AppMetrics.gapTight
                    height: width
                    name: "arrow_right"
                    color: root.contentColour
                    opacity: root.revealed ? 1.0 : 0.0

                    Behavior on x { NumberAnimation { duration: AppMetrics.motionBase; easing.type: AppMetrics.motionEasing } }
                    Behavior on opacity { NumberAnimation { duration: AppMetrics.motionBase } }
                }
            }
        }

        Item
        {
            anchors.fill: parent
            visible: root.compact

            DesktopIcon
            {
                id: compactIcon

                anchors.left: parent.left
                anchors.top: parent.top
                name: root.locked ? "lock" : root.iconName
                color: root.contentColour
            }

            DesktopLabel
            {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                text: root.text
                font.pixelSize: AppMetrics.fontLabel
                font.weight: Font.DemiBold
                color: root.contentColour
                elide: Text.ElideRight
            }

            DesktopLabel
            {
                anchors.right: parent.right
                anchors.verticalCenter: compactIcon.verticalCenter
                visible: !root.revealed && !root.completed && root.count.length > 0
                text: root.count
                font.pixelSize: AppMetrics.fontSmall
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                color: root.contentColour
                opacity: AppTheme.opacitySecondary
            }

            DesktopIcon
            {
                anchors.right: parent.right
                anchors.verticalCenter: compactIcon.verticalCenter
                visible: root.revealed || root.completed
                name: root.revealed ? "arrow_right" : "check"
                color: root.contentColour
            }
        }
    }

    background: Rectangle
    {
        id: plate

        radius: root.compact ? AppMetrics.radiusMedium : AppMetrics.radiusLarge

        color:
        {
            if (root.toned)
            {
                const veil = root.down ? AppTheme.alphaStrong : (root.hovered ? AppTheme.alphaSoft : 0)

                return Qt.tint(root.tone, AppTheme.faded(AppTheme.colourPanel, veil))
            }

            if (root.primary)
            {
                if (root.blocked)
                {
                    return AppTheme.faded(AppTheme.colourText, 0)
                }

                const veil = root.down ? AppTheme.alphaStrong : (root.hovered ? AppTheme.alphaSoft : 0)

                return Qt.tint(AppTheme.colourText, AppTheme.faded(AppTheme.colourPanel, veil))
            }

            if (root.locked)
            {
                return "transparent"
            }

            return root.down ? AppTheme.colourFaint : (root.hovered ? AppTheme.colourSunken : AppTheme.colourPanel)
        }

        border.width: root.locked || root.toned ? 0 : AppMetrics.borderWidth
        border.color: root.revealed ? AppTheme.colourOutline : AppTheme.colourBorder

        Behavior on color { ColorAnimation { duration: AppMetrics.motionFast } }

        DesktopTileShadow
        {
            plateColour: plate.color
            radius: plate.radius
        }

        DesktopTileSheen
        {
            colour: plate.color
            radius: plate.radius
        }

        Shape
        {
            id: band

            readonly property real cornerRadius: parent.radius - AppMetrics.borderWidth
            readonly property real innerHeight: parent.height - 2 * AppMetrics.borderWidth

            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: AppMetrics.borderWidth
            width: Math.min(parent.width * AppMetrics.sessionTileBandWidth,
                            band.innerHeight * (1 - AppMetrics.sessionTileBandTop) * AppMetrics.sessionTileBandSlope)
            height: band.width / AppMetrics.sessionTileBandSlope
            visible: !root.blocked || root.toned

            preferredRendererType: Shape.CurveRenderer

            ShapePath
            {
                strokeWidth: -1
                fillColor:
                {
                    if (root.toned)
                    {
                        return root.deep
                    }

                    return plate.color.hslLightness > 0.5 ? AppTheme.colourTileWedge : AppTheme.colourCoverStripe
                }

                startX: 0
                startY: band.height

                PathLine { x: band.width; y: 0 }
                PathLine { x: band.width; y: band.height - band.cornerRadius }
                PathArc { x: band.width - band.cornerRadius; y: band.height; radiusX: band.cornerRadius; radiusY: band.cornerRadius }
                PathLine { x: 0; y: band.height }
            }
        }

        DesktopDashedBox
        {
            anchors.fill: parent
            visible: root.locked
            radius: parent.radius
        }

        DesktopFocusRing
        {
            visible: root.visualFocus
            baseRadius: parent.radius
        }
    }

    HoverHandler
    {
        cursorShape: root.blocked ? Qt.ArrowCursor : Qt.PointingHandCursor
    }
}
