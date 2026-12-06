import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Templates as T

ScrollView
{
    id: root

    property alias text: area.text
    property alias placeholderText: area.placeholderText
    property string accessibleName: ""
    property Item nextItem: null
    property bool growing: false
    property bool submitOnReturn: false
    property int fontSize: AppMetrics.fontBody

    readonly property alias input: area

    signal accepted()

    function submit(event)
    {
        if (!root.submitOnReturn || (event.modifiers & Qt.ShiftModifier))
        {
            event.accepted = false

            return
        }

        root.accepted()
    }

    Layout.fillWidth: true
    Layout.preferredHeight: root.growing ? area.implicitHeight : AppMetrics.textAreaHeight

    TextArea
    {
        id: area

        T.ContextMenu.menu: null

        color: AppTheme.colourText
        placeholderTextColor: AppTheme.colourMuted
        selectionColor: AppTheme.colourAccent
        selectedTextColor: AppTheme.colourAccentText
        font.family: AppMetrics.fontFamily
        font.pixelSize: root.fontSize
        wrapMode: TextEdit.Wrap
        selectByMouse: true
        hoverEnabled: !AppMetrics.touchInput
        padding: AppMetrics.gapCompact

        Accessible.name: root.accessibleName

        KeyNavigation.priority: KeyNavigation.BeforeItem
        KeyNavigation.tab: root.nextItem

        Keys.onReturnPressed: function(event) { root.submit(event) }
        Keys.onEnterPressed: function(event) { root.submit(event) }

        background: Rectangle
        {
            radius: AppMetrics.radiusMedium
            color: AppTheme.colourPanel
            border.width: AppMetrics.borderWidth
            border.color: area.activeFocus ? AppTheme.colourAccent
                                           : (area.hovered ? AppTheme.colourOutline : AppTheme.colourBorder)

            Behavior on border.color { ColorAnimation { duration: AppMetrics.motionFast } }
        }
    }
}
