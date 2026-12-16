import QtQuick

QtObject
{
    function goal(progress)
    {
        if (progress <= 0)
        {
            return AppTheme.colourFaint
        }

        const strength = progress >= 1 ? 1 : 0.18 + 0.47 * progress

        return Qt.tint(AppTheme.colourFaint, AppTheme.faded(AppTheme.colourCorrect, strength))
    }

    function review(share)
    {
        return Qt.tint(AppTheme.colourFaint, AppTheme.faded(AppTheme.colourAccent, 0.18 + 0.47 * Math.min(share, 1)))
    }

    function day(entry)
    {
        if (entry.kind !== "day")
        {
            return "transparent"
        }

        if (entry.goalProgress <= 0 && entry.reviewShare > 0)
        {
            return review(entry.reviewShare)
        }

        return goal(entry.goalProgress)
    }

    function week(entry)
    {
        const share = entry.goal > 0 ? Math.min(entry.learned / entry.goal, 1) : 1

        return Qt.tint(AppTheme.colourMuted, AppTheme.faded(AppTheme.colourText, share))
    }
}
