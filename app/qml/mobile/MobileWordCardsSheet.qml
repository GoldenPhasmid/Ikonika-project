import QtQuick

MobileBottomSheet
{
    id: root

    property var cards: []
    property int stageCount: 1

    signal chosen(var card)

    maxHeightFraction: 0.8

    MobileOptionListPanel
    {
        Repeater
        {
            model: root.cards

            delegate: MobileSettingsRow
            {
                id: cardRow

                required property var modelData
                required property int index

                objectName: "word_card_" + cardRow.index
                title: cardRow.modelData.translation
                lastRow: cardRow.index === root.cards.length - 1

                onClicked: root.chosen(cardRow.modelData)

                DesktopProgressRing
                {
                    stage: cardRow.modelData.stage
                    stageCount: root.stageCount
                    completed: !!cardRow.modelData.completed
                }
            }
        }
    }
}
