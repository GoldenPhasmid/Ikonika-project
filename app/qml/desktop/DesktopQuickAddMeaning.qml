import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle
{
    id: root

    required property var meaning
    property var translations: []
    property var picked: []
    property bool selected: false
    property bool foreignDefinitions: false
    property bool divided: false

    signal selectRequested()
    signal translationPicked(string text)

    readonly property bool learned: root.meaning.learnedStage >= 0
    readonly property bool selectable: !root.selected && !root.learned
    readonly property string definition: root.foreignDefinitions
        ? (root.meaning.definition || root.meaning.nativeDefinition || "")
        : (root.meaning.nativeDefinition || root.meaning.definition || "")

    implicitHeight: content.implicitHeight + AppMetrics.gapCompact * 2
    radius: AppMetrics.radiusMedium
    color:
    {
        if (root.selected)
        {
            return Qt.tint(AppTheme.colourPanel, AppTheme.faded(AppTheme.colourAccent, AppTheme.alphaSoft))
        }

        return root.selectable && hoverHandler.hovered ? AppTheme.colourSunken : AppTheme.faded(AppTheme.colourSunken, 0)
    }

    Accessible.role: root.selectable ? Accessible.Button : Accessible.Grouping
    Accessible.name: qsTr("%1: %2").arg(root.translations.join(", ")).arg(root.definition)
    Accessible.onPressAction: root.selectRequested()

    Behavior on color { ColorAnimation { duration: AppMetrics.motionFast } }

    HoverHandler
    {
        id: hoverHandler

        enabled: root.selectable
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler
    {
        enabled: root.selectable

        onTapped: root.selectRequested()
    }

    DesktopDivider
    {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: AppMetrics.gapMedium
        anchors.rightMargin: AppMetrics.gapCompact
        visible: root.divided
    }

    Rectangle
    {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: AppMetrics.selectionBarWidth
        height: parent.height - AppMetrics.gapSmall * 2
        radius: width / 2
        color: AppTheme.colourAccent
        visible: root.selected
    }

    ColumnLayout
    {
        id: content

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: AppMetrics.gapMedium
        anchors.rightMargin: AppMetrics.gapCompact
        anchors.topMargin: AppMetrics.gapCompact
        spacing: AppMetrics.gapSmall

        RowLayout
        {
            Layout.fillWidth: true
            visible: !root.selected
            spacing: AppMetrics.gapSmall

            DesktopLabel
            {
                Layout.fillWidth: true
                text: root.translations.join(", ")
                font.pixelSize: AppMetrics.fontLabel
                wrapMode: Text.WordWrap
                opacity: root.learned ? AppTheme.opacitySecondary : 1.0
            }

            DesktopIcon
            {
                Layout.alignment: Qt.AlignTop
                visible: root.learned
                name: "check"
                width: AppMetrics.iconSizeSmall
                height: AppMetrics.iconSizeSmall
                color: AppTheme.colourCorrect
            }

            DesktopLabel
            {
                Layout.alignment: Qt.AlignTop
                visible: root.learned
                text: qsTr("In My Vocabulary")
                font.pixelSize: AppMetrics.fontSmall
                color: AppTheme.colourCorrect
            }
        }

        Flow
        {
            id: chipFlow

            Layout.fillWidth: true
            visible: root.selected
            spacing: AppMetrics.gapSmall

            Repeater
            {
                model: root.selected ? root.translations : []

                delegate: DesktopTranslationChip
                {
                    required property string modelData

                    objectName: "quick_add_chip_" + modelData

                    width: Math.min(implicitWidth, chipFlow.width)
                    implicitHeight: AppMetrics.buttonHeight
                    leftPadding: AppMetrics.gapCompact
                    rightPadding: AppMetrics.gapCompact
                    text: modelData
                    hasProbability: false
                    inUse: root.picked.indexOf(modelData.trim().toLowerCase()) >= 0
                    accentInUse: true
                    focusPolicy: Qt.NoFocus

                    ToolTip.text: inUse ? "" : qsTr("Use this translation")

                    onClicked: root.translationPicked(modelData)
                }
            }
        }

        DesktopLabel
        {
            Layout.fillWidth: true
            visible: text.length > 0
            text: root.definition
            font.pixelSize: AppMetrics.fontSmall
            color: AppTheme.colourMuted
            wrapMode: Text.WordWrap
            elide: Text.ElideRight
            maximumLineCount: root.selected ? AppMetrics.definitionLineCount : 1
            opacity: root.learned ? AppTheme.opacitySecondary : 1.0
        }
    }
}
