#include "core/FTStudyStats.h"

#include "core/FTCardRepository.h"

FTStudySummary SummariseStudy(const std::vector<FTDailyStats>& Days, FTDayNumber Today)
{
    FTStudySummary Summary;

    if (Days.empty())
    {
        return Summary;
    }

    Summary.FirstStudyDay = Days.front().Day;

    for (const FTDailyStats& Entry : Days)
    {
        Summary.StudySeconds += Entry.StudySeconds;

        if (Entry.GoalCount > 0 && Entry.LearnedCount >= Entry.GoalCount)
        {
            ++Summary.GoalsReached;
        }
    }

    FTDayNumber Expected = Days.back().Day == Today ? Today : Today - 1;

    for (auto Entry = Days.rbegin(); Entry != Days.rend(); ++Entry)
    {
        if (Entry->Day > Expected)
        {
            continue;
        }

        if (Entry->Day != Expected)
        {
            break;
        }

        ++Summary.StreakDays;
        --Expected;
    }

    return Summary;
}
