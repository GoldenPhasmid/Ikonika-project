import QtQuick
import QtQuick.Layouts

RowLayout
{
    id: root

    property var match: null
    property bool brief: false
    property bool translated: false
    property bool readAloudOffered: false
    property bool knowable: false
    property bool known: false
    property bool large: false

    readonly property real tapSize: root.large ? AppMetrics.buttonHeightLarge : AppMetrics.iconTapSize
    readonly property real glyphSize: root.large ? AppMetrics.sheetActionIconSize : AppMetrics.iconSize

    signal listenRequested()
    signal readAloudRequested()
    signal copyRequested()
    signal dictionaryRequested()
    signal addRequested()
    signal knownToggled()

    spacing: 0

    MobileIconButton
    {
        objectName: "reader_translation_listen"

        Layout.fillHeight: true
        Layout.fillWidth: root.large

        implicitWidth: root.tapSize
        iconSize: root.glyphSize

        iconName: "speaker_on"
        iconColour: AppTheme.colourMuted
        text: qsTr("Listen")

        onClicked: root.listenRequested()
    }

    MobileIconButton
    {
        objectName: "reader_translation_read_aloud"

        Layout.fillHeight: true
        Layout.fillWidth: root.large

        implicitWidth: root.tapSize
        iconSize: root.glyphSize

        visible: root.readAloudOffered
        iconName: "headphones"
        iconColour: AppTheme.colourMuted
        text: qsTr("Read aloud from here")

        onClicked: root.readAloudRequested()
    }

    MobileIconButton
    {
        objectName: "reader_translation_copy"

        Layout.fillHeight: true
        Layout.fillWidth: root.large

        implicitWidth: root.tapSize
        iconSize: root.glyphSize

        visible: root.match === null && root.translated
        iconName: "copy"
        iconColour: AppTheme.colourMuted
        text: qsTr("Copy translation")

        onClicked: root.copyRequested()
    }

    MobileIconButton
    {
        objectName: "reader_translation_dictionary"

        Layout.fillHeight: true
        Layout.fillWidth: root.large

        implicitWidth: root.tapSize
        iconSize: root.glyphSize

        visible: root.match !== null
        iconName: "nav_words"
        iconColour: AppTheme.colourMuted
        text: qsTr("Open in dictionary")

        onClicked: root.dictionaryRequested()
    }

    MobileIconButton
    {
        objectName: "reader_translation_add"

        Layout.fillHeight: true
        Layout.fillWidth: root.large

        implicitWidth: root.tapSize
        iconSize: root.glyphSize

        visible: root.brief || root.translated
        iconName: "plus"
        iconColour: AppTheme.colourMuted
        text: qsTr("Add to My Vocabulary")

        onClicked: root.addRequested()
    }

    MobileIconButton
    {
        objectName: "reader_translation_known"

        Layout.fillHeight: true
        Layout.fillWidth: root.large

        implicitWidth: root.tapSize
        iconSize: root.glyphSize

        visible: root.knowable
        iconName: root.known ? "circle_check" : "check"
        iconColour: root.known ? AppTheme.colourAccent : AppTheme.colourMuted
        text: root.known ? qsTr("Marked as known. Tap to undo.") : qsTr("I know this word")

        onClicked: root.knownToggled()
    }

    Item
    {
        visible: !root.large
        Layout.fillWidth: true
    }
}
