import QtQml

QtObject
{
    id: root

    property var source: []
    property var value: []
    property string signature: ""

    function adopt()
    {
        const next = root.source || []
        const signature = JSON.stringify(next)

        if (signature !== root.signature)
        {
            root.signature = signature
            root.value = next
        }
    }

    onSourceChanged: root.adopt()
    Component.onCompleted: root.adopt()
}
