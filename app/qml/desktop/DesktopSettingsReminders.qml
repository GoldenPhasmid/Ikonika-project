import QtQuick
import QtQuick.Layouts

ColumnLayout
{
    id: root

    Layout.fillWidth: true
    spacing: AppMetrics.gapLarge

    DesktopSettingsGroup
    {
        title: qsTr("Daily reminder")

        DesktopSettingsRow
        {
            text: qsTr("Daily reminder")
            description: !AppReminder.trayAvailable
                ? qsTr("Reminders need a system tray. This computer doesn't have one.")
                : (AppReminder.enabled && !AppReminder.hasNotificationPermission()
                   ? qsTr("Allow notifications in your device settings.") : "")

            DesktopToggle
            {
                accessibleName: qsTr("Daily reminder")
                on: AppReminder.enabled
                enabled: AppReminder.trayAvailable

                onClicked: AppReminder.enabled = !AppReminder.enabled
            }
        }

        DesktopReminderTimeRow
        {
            enabled: AppReminder.enabled
            opacity: AppReminder.enabled ? 1.0 : AppTheme.opacityDisabled
        }

        DesktopSettingsRow
        {
            text: qsTr("Message")
            lastRow: true
            enabled: AppReminder.enabled
            opacity: AppReminder.enabled ? 1.0 : AppTheme.opacityDisabled

            DesktopTextField
            {
                Layout.preferredWidth: AppMetrics.settingsControlWidth + AppMetrics.gapLarge * 3
                text: AppReminder.message
                placeholderText: AppReminder.messageOrDefault
                maximumLength: AppMetrics.maximumCardFieldLength

                onEditingFinished: if (text !== AppReminder.message) AppReminder.message = text
            }
        }
    }
}
