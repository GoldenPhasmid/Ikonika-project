.pragma library

function options()
{
    return [
        { key: "rank", label: qsTr("Frequency") },
        { key: "lastupdated", label: qsTr("Changed") },
        { key: "created", label: qsTr("Added") }
    ]
}

function label(key)
{
    const found = options().find(Option => Option.key === key)

    return found ? found.label : ""
}

function directionIcon(reversed)
{
    return reversed ? "arrow_up_narrow_wide" : "arrow_down_wide_narrow"
}

function orders(key)
{
    if (key === "rank")
    {
        return [ { descending: false, label: qsTr("Common") }, { descending: true, label: qsTr("Rare") } ]
    }

    return [ { descending: false, label: qsTr("Newest") }, { descending: true, label: qsTr("Oldest") } ]
}
