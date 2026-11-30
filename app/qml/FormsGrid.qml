import QtQuick
import "FormsMarkup.js" as FormsMarkup

Grid
{
    id: root

    property var forms: []
    property var titles: []
    property bool speakable: false

    signal formClicked(string form)

    readonly property int columnCount: root.forms.reduce((most, row) => Math.max(most, row.cells.length), 0)

    readonly property var cells:
    {
        const listed = []
        const packed = []

        for (let column = 0; column < root.columnCount; ++column)
        {
            packed.push(root.forms
                .map(row => row.cells[column])
                .filter(cell => cell !== undefined && cell.form.length > 0)
                .map(cell => ({ label: cell.cue || root.titles[column] || "", form: cell.form,
                                matched: !!cell.matched, present: true })))
        }

        const rowCount = packed.reduce((most, column) => Math.max(most, column.length), 0)

        for (let row = 0; row < rowCount; ++row)
        {
            for (let column = 0; column < root.columnCount; ++column)
            {
                listed.push(packed[column][row] !== undefined
                    ? packed[column][row]
                    : { label: "", form: "", matched: false, present: false })
            }
        }

        return listed
    }

    readonly property real cellWidth: Math.max((root.width - (root.columns - 1) * root.columnSpacing) / root.columns, 0)
    readonly property real cellHeight: labelMetrics.height + formMetrics.height + AppMetrics.gapCompact * 2

    columns: Math.max(root.columnCount, 1)
    columnSpacing: AppMetrics.gapSmall
    rowSpacing: AppMetrics.gapSmall

    TextMetrics
    {
        id: labelMetrics

        text: "Ag"
        font.pixelSize: AppMetrics.fontSmall
        font.family: AppMetrics.fontFamily
    }

    TextMetrics
    {
        id: formMetrics

        text: "Ag"
        font.pixelSize: AppMetrics.fontLead
        font.weight: Font.Medium
        font.family: AppMetrics.fontFamily
    }

    Repeater
    {
        model: root.cells

        delegate: Item
        {
            id: formSlot

            required property var modelData

            width: root.cellWidth
            height: root.cellHeight

            Rectangle
            {
                id: formCell

                readonly property bool lifted: root.speakable && cellHover.hovered
                readonly property bool pressed: root.speakable && cellTap.pressed
                readonly property bool accented: formSlot.modelData.matched || formCell.pressed

                anchors.fill: parent
                visible: formSlot.modelData.present

                radius: AppMetrics.radiusMedium
                color: formCell.accented
                    ? Qt.tint(AppTheme.colourWell, AppTheme.faded(AppTheme.colourAccent, AppTheme.alphaSoft))
                    : (formCell.lifted ? AppTheme.colourHover : AppTheme.colourWell)
                border.width: AppMetrics.borderWidth
                border.color: formCell.accented ? AppTheme.colourAccent
                    : (formCell.lifted ? AppTheme.colourOutline : AppTheme.colourBorder)
                scale: formCell.pressed ? 0.97 : 1

                Behavior on color { ColorAnimation { duration: AppMetrics.motionFast } }
                Behavior on border.color { ColorAnimation { duration: AppMetrics.motionFast } }
                Behavior on scale { NumberAnimation { duration: AppMetrics.motionFast; easing.type: Easing.OutCubic } }

                Accessible.role: root.speakable ? Accessible.Button : Accessible.StaticText
                Accessible.name: (formSlot.modelData.label + " " + formSlot.modelData.form.replace(/<[^>]+>/g, "")).trim()

                HoverHandler
                {
                    id: cellHover

                    enabled: root.speakable && formSlot.modelData.present
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler
                {
                    id: cellTap

                    enabled: root.speakable && formSlot.modelData.present

                    onTapped: root.formClicked(formSlot.modelData.form)
                }

                Column
                {
                    anchors.fill: parent
                    anchors.leftMargin: AppMetrics.gapMedium
                    anchors.rightMargin: AppMetrics.gapMedium
                    anchors.topMargin: AppMetrics.gapCompact
                    anchors.bottomMargin: AppMetrics.gapCompact

                    Text
                    {
                        width: parent.width
                        text: formSlot.modelData.label
                        font.pixelSize: AppMetrics.fontSmall
                        font.family: AppMetrics.fontFamily
                        color: AppTheme.colourMuted
                        elide: Text.ElideRight

                        Accessible.ignored: true
                    }

                    Text
                    {
                        width: parent.width
                        text: FormsMarkup.colourEndings(formSlot.modelData.form, AppTheme.colourAccent)
                        textFormat: Text.StyledText
                        font.pixelSize: AppMetrics.fontLead
                        font.weight: Font.Medium
                        font.family: AppMetrics.fontFamily
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: AppMetrics.fontSmall
                        elide: Text.ElideRight
                        color: AppTheme.colourText

                        Accessible.ignored: true
                    }
                }
            }
        }
    }
}
