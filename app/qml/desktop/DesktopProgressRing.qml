import QtQuick
import QtQuick.Shapes

Item
{
    id: root

    property real progress: 0
    property bool completed: false

    readonly property real shownProgress: root.completed ? 1 : Math.min(Math.max(root.progress, 0), 1)
    readonly property real ringRadius: (root.width - AppMetrics.progressRingStroke) / 2

    function pointOnRing(degrees)
    {
        const radians = degrees * Math.PI / 180

        return (root.width / 2 + root.ringRadius * Math.cos(radians)) + " " +
               (root.height / 2 + root.ringRadius * Math.sin(radians))
    }

    function arcPath(startDegrees, spanDegrees)
    {
        const radius = root.ringRadius + " " + root.ringRadius

        return "M " + root.pointOnRing(startDegrees) +
               " A " + radius + " 0 0 1 " + root.pointOnRing(startDegrees + spanDegrees / 2) +
               " A " + radius + " 0 0 1 " + root.pointOnRing(startDegrees + spanDegrees) + " "
    }

    implicitWidth: AppMetrics.progressRingSize
    implicitHeight: AppMetrics.progressRingSize

    Accessible.role: Accessible.Indicator
    Accessible.name: root.completed ? qsTr("Learned")
                                    : qsTr("Learning · %1%").arg(Math.round(root.shownProgress * 100))

    Shape
    {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath
        {
            strokeColor: AppTheme.faded(AppTheme.colourAccent, AppTheme.alphaHalf)
            strokeWidth: AppMetrics.progressRingStroke
            fillColor: "transparent"

            PathSvg
            {
                path: root.shownProgress < 1 ? root.arcPath(-90, 360) : ""
            }
        }

        ShapePath
        {
            strokeColor: root.completed ? AppTheme.colourCorrect : AppTheme.colourAccent
            strokeWidth: AppMetrics.progressRingStroke
            fillColor: "transparent"
            capStyle: root.shownProgress < 1 ? ShapePath.RoundCap : ShapePath.FlatCap

            PathSvg
            {
                path: root.shownProgress > 0 ? root.arcPath(-90, 360 * root.shownProgress) : ""
            }
        }
    }
}
