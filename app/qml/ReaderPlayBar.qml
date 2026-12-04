import QtQuick
import QtQuick.Layouts

Rectangle
{
    id: root

    required property ReaderReadAloud readAloud
    property bool keyboard: false

    signal playRequested()

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight
    radius: AppMetrics.radiusSmall
    color: AppTheme.colourCard
    border.width: AppMetrics.borderWidth
    border.color: AppTheme.colourBorder

    Accessible.role: Accessible.ToolBar
    Accessible.name: qsTr("Read aloud")

    MouseArea
    {
        anchors.fill: parent
    }

    RowLayout
    {
        id: row

        anchors.centerIn: parent
        spacing: AppMetrics.gapSmall

        DesktopIconButton
        {
            objectName: "reader_read_aloud_previous"

            focusPolicy: Qt.NoFocus
            iconName: "skip_back"
            shortcutKey: root.keyboard ? "←" : ""
            text: root.keyboard ? qsTr("Previous sentence (Ctrl+Left)") : qsTr("Previous")

            onClicked: root.readAloud.previous()
        }

        DesktopIconButton
        {
            objectName: "reader_read_aloud_play"

            focusPolicy: Qt.NoFocus
            iconName: root.readAloud.playing ? "pause" : "play"
            iconColour: AppTheme.colourAccent
            text:
            {
                if (root.readAloud.playing)
                {
                    return root.keyboard ? qsTr("Pause (Space)") : qsTr("Pause")
                }

                return root.keyboard ? qsTr("Play (Space)") : qsTr("Play")
            }

            onClicked:
            {
                if (root.readAloud.playing)
                {
                    root.readAloud.pause()

                    return
                }

                root.playRequested()
            }
        }

        DesktopIconButton
        {
            objectName: "reader_read_aloud_next"

            focusPolicy: Qt.NoFocus
            iconName: "skip_forward"
            shortcutKey: root.keyboard ? "→" : ""
            text: root.keyboard ? qsTr("Next sentence (Ctrl+Right)") : qsTr("Next")

            onClicked: root.readAloud.next()
        }

        DesktopButton
        {
            objectName: "reader_read_aloud_speed"

            Layout.preferredWidth: speedMetrics.advanceWidth + AppMetrics.gapSmall * 2
            Layout.fillHeight: true
            leftPadding: 0
            rightPadding: 0
            focusPolicy: Qt.NoFocus
            tone: "ghost"
            textWeight: Font.Medium
            text: qsTr("%1%").arg(Math.round(root.readAloud.speed * 100))
            Accessible.description: qsTr("Read-aloud speed")

            onClicked: root.readAloud.stepSpeed()

            TextMetrics
            {
                id: speedMetrics

                font.pixelSize: AppMetrics.fontBody
                font.weight: Font.Medium
                font.family: AppMetrics.fontFamily
                text: "150%"
            }
        }

        DesktopIconButton
        {
            objectName: "reader_read_aloud_close"

            focusPolicy: Qt.NoFocus
            iconName: "close"
            text: root.keyboard ? qsTr("Close") : qsTr("Stop reading aloud")

            onClicked: root.readAloud.stop()
        }
    }
}
