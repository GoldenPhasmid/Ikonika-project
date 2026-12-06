import QtQuick

MobileSettingsRow
{
    title: qsTr("Use volume buttons to turn pages")

    MobileSettingsToggle
    {
        checked: AppReaderSettings.volumeKeysTurnPages

        onToggled: AppReaderSettings.volumeKeysTurnPages = !AppReaderSettings.volumeKeysTurnPages
    }
}
