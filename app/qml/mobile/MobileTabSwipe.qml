pragma Singleton
import QtQuick

QtObject
{
    id: root

    property string fromTab: ""
    property string toTab: ""
    property int step: 0
    property real offset: 0
    property real span: 0
    property bool committing: false

    function pageShift(tab)
    {
        if (tab.length === 0)
        {
            return 0
        }

        if (tab === root.fromTab)
        {
            return root.offset
        }

        if (tab === root.toTab)
        {
            return root.offset + root.step * root.span
        }

        return 0
    }

    function begin(tab, width)
    {
        root.fromTab = tab
        root.toTab = ""
        root.step = 0
        root.offset = 0
        root.span = width
        root.committing = false
    }

    function clear()
    {
        root.fromTab = ""
        root.toTab = ""
        root.step = 0
        root.offset = 0
        root.span = 0
        root.committing = false
    }
}
