function geometry(sheets, viewport)
{
    let geometry = null

    for (const sheet of sheets)
    {
        const stretch = sheet.selectionStretch

        for (const rectangle of sheet.selectionRectangles)
        {
            const corner = Qt.point(sheet.x + rectangle.x * stretch - viewport.contentX,
                                    sheet.y + rectangle.y * stretch - viewport.contentY)
            const width = rectangle.width * stretch
            const height = rectangle.height * stretch
            const middle = corner.y + height / 2

            if (geometry === null)
            {
                geometry = { top: corner.y, bottom: corner.y + height, endX: corner.x + width, endY: middle,
                             left: corner.x, right: corner.x + width }

                continue
            }

            const sameLine = Math.abs(middle - geometry.endY) <= height / 2

            if ((!sameLine && middle > geometry.endY) || (sameLine && corner.x + width > geometry.endX))
            {
                geometry.endX = corner.x + width
                geometry.endY = middle
            }

            geometry.top = Math.min(geometry.top, corner.y)
            geometry.bottom = Math.max(geometry.bottom, corner.y + height)
            geometry.left = Math.min(geometry.left, corner.x)
            geometry.right = Math.max(geometry.right, corner.x + width)
        }
    }

    if (geometry !== null)
    {
        geometry.width = geometry.right - geometry.left
    }

    return geometry
}
