import QtQuick

Rectangle
{
    id: root

    property real cornerRadius: AppMetrics.radiusMedium
    property real spanWidth: root.parent ? root.parent.width : root.width

    property bool roundLeft: true
    property bool roundRight: true
    property bool roundTop: true
    property bool roundBottom: true

    readonly property real leftRadius: root.roundLeft ? root.cornerRadius : 0
    readonly property real rightRadius: root.roundRight ? Math.max(0, root.cornerRadius - (root.spanWidth - root.width)) : 0

    topLeftRadius: root.roundTop ? root.leftRadius : 0
    bottomLeftRadius: root.roundBottom ? root.leftRadius : 0
    topRightRadius: root.roundTop ? root.rightRadius : 0
    bottomRightRadius: root.roundBottom ? root.rightRadius : 0
}
