#pragma once

#include "core/FTTypes.h"

#include <cstdint>
#include <vector>

struct FTDailyStats;

inline constexpr int MaximumSessionSeconds = 3 * 60 * 60;

struct FTStudySummary
{
    int StreakDays = 0;
    int GoalsReached = 0;
    int64_t StudySeconds = 0;
    FTDayNumber FirstStudyDay = 0;
};

struct FTRecallCount
{
    int Reviewed = 0;
    int Remembered = 0;
};

FTStudySummary SummariseStudy(const std::vector<FTDailyStats>& Days, FTDayNumber Today);
