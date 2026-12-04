import QtQuick
import QtQuick.Layouts

MobileBottomSheet
{
    id: root

    property string title: ""
    property bool canOpenWith: false
    property bool canDeleteFromCloud: false

    signal openWithRequested()
    signal exportRequested()
    signal deleteFromCloudRequested()
    signal removeFromDeviceRequested()

    function run(action)
    {
        action()
        root.dismiss()
    }

    heading: root.title
    maxHeightFraction: 0.8

    MobileOptionListPanel
    {
        MobileSettingsRow
        {
            objectName: "book_action_open_with"

            visible: root.canOpenWith
            title: qsTr("Open with")

            onClicked: root.run(root.openWithRequested)
        }

        MobileSettingsRow
        {
            objectName: "book_action_share"

            visible: root.canOpenWith
            title: qsTr("Share")

            onClicked: root.run(root.exportRequested)
        }

        MobileSettingsRow
        {
            objectName: "book_action_delete_from_cloud"

            visible: root.canDeleteFromCloud
            title: qsTr("Remove from cloud")
            destructive: true
            holdToConfirm: true

            onClicked: root.run(root.deleteFromCloudRequested)
        }

        MobileSettingsRow
        {
            objectName: "book_action_remove_from_device"

            title: qsTr("Hold to remove from this device")
            destructive: true
            holdToConfirm: true
            lastRow: true

            onClicked: root.run(root.removeFromDeviceRequested)
        }
    }
}
