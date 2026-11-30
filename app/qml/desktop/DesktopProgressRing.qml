import QtQuick
import QtQuick.Shapes

Item
{
    id: root

    property int stage: 0
    property int stageCount: 1
    property bool completed: false

    readonly property int segments: Math.max(1, root.stageCount)
    readonly property int filledSegments: Math.min(Math.max(0, root.stage), root.segments)
    readonly property real gapDegrees: root.segments > 1 ? 36 : 0
    readonly property real segmentSpan: 360 / root.segments - root.gapDegrees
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

    function segmentsPath(firstSegment, endSegment)
    {
        let path = ""

        for (let index = firstSegment; index < endSegment; ++index)
        {
            path += root.arcPath(-90 + index * (360 / root.segments) + root.gapDegrees / 2, root.segmentSpan)
        }

        return path
    }

    implicitWidth: AppMetrics.progressRingSize
    implicitHeight: AppMetrics.progressRingSize

    Accessible.role: Accessible.Indicator
    Accessible.name: root.completed ? qsTr("Learned")
                                    : qsTr("Interval %1 of %2").arg(root.stage).arg(root.segments)

    Shape
    {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath
        {
            strokeColor: root.completed ? AppTheme.colourCorrect : AppTheme.colourAccent
            strokeWidth: AppMetrics.progressRingStroke
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathSvg
            {
                path: root.completed ? root.arcPath(-90, 360) : root.segmentsPath(0, root.filledSegments)
            }
        }

        ShapePath
        {
            strokeColor: AppTheme.faded(AppTheme.colourAccent, AppTheme.alphaHalf)
            strokeWidth: AppMetrics.progressRingStroke
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathSvg
            {
                path: root.completed ? "" : root.segmentsPath(root.filledSegments, root.segments)
            }
        }
    }
}
