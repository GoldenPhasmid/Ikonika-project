#include "ProgressStatsController.h"

#include "AppCards.h"
#include "AppDatabase.h"
#include "VocabularyController.h"

#include "core/FTCardRepository.h"
#include "core/FTLog.h"
#include "core/FTSchema.h"
#include "core/FTSettings.h"
#include "core/FTStudyStats.h"

#include <QVariantMap>

#include <algorithm>
#include <cmath>
#include <limits>
#include <unordered_map>

namespace
{
    constexpr int LevelCount = 4;

    QDate ToDate(FTDayNumber Day)
    {
        return QDate{1970, 1, 1}.addDays(Day);
    }

    FTDayNumber MondayOf(FTDayNumber Day)
    {
        return Day - (ToDate(Day).dayOfWeek() - 1);
    }
}

ProgressStatsController::ProgressStatsController(QObject* Parent)
    : QObject(Parent)
{
}

void ProgressStatsController::refresh()
{
    if (!AppDatabase::Get().IsReady())
    {
        qCWarning(LogApp) << "Progress stats asked for before the database is ready";

        return;
    }

    FTCardRepository& Repository = AppDatabase::Get().GetCardRepository();

    Today = GetTodayDayNumber();

    History = Repository.LoadDailyStats(0, Today);
    const FTStudySummary Summary = SummariseStudy(History, Today);

    StreakDays = Summary.StreakDays;
    GoalsReached = Summary.GoalsReached;
    StudySeconds = static_cast<int>(std::min<int64_t>(Summary.StudySeconds, std::numeric_limits<int>::max()));
    FirstStudyDay = Summary.FirstStudyDay;

    ActiveVocabulary = 0;

    for (const FTStageCount& Entry : Repository.CountCardsByStage())
    {
        if (Entry.bCompleted || Entry.Stage > 0)
        {
            ActiveVocabulary += Entry.Count;
        }
    }

    const std::vector<FTCardHandle> Cards = AppCards::LoadCards();
    const QStringList StageKeys{QStringLiteral("notlearned"), QStringLiteral("learning1"), QStringLiteral("learning2"),
                                QStringLiteral("learning3"), QStringLiteral("learning4"), QStringLiteral("completed")};

    StageCounts.clear();

    for (const QString& Key : StageKeys)
    {
        StageCounts.append(static_cast<int>(std::count_if(Cards.begin(), Cards.end(), [&Key](const FTCardHandle& Card)
        {
            return Card && VocabularyController::MatchesFilter(*Card, Key);
        })));
    }

    const FTRecallCount Recall = Repository.CountRecall(Today - RecallDays + 1, Today);
    RecallPercent = Recall.Reviewed > 0
                        ? static_cast<int>(std::lround(100.0 * Recall.Remembered / Recall.Reviewed))
                        : -1;
    TargetRecallPercent = FTSettings::Get().GetScheduleRules().GetIntensity().TargetRetention;

    BuildDays();

    qCInfo(LogApp) << "Progress stats refreshed -" << StreakDays << "day streak," << GoalsReached
                   << "goals reached," << StudySeconds << "s studied," << ActiveVocabulary << "active words,"
                   << Recall.Remembered << "of" << Recall.Reviewed << "reviews remembered";

    emit statsChanged();
}

void ProgressStatsController::showEarlier()
{
    if (!CanShowEarlier())
    {
        return;
    }

    ChosenWindowStart = std::max(GetFirstWindowStart(), WindowStart - WindowWeeks * 7);
    BuildDays();

    qCInfo(LogApp) << "Progress calendar moved back to" << ToDate(WindowStart);

    emit statsChanged();
}

void ProgressStatsController::showLater()
{
    if (!CanShowLater())
    {
        return;
    }

    ChosenWindowStart = std::min(GetLatestWindowStart(), WindowStart + WindowWeeks * 7);
    BuildDays();

    qCInfo(LogApp) << "Progress calendar moved forward to" << ToDate(WindowStart);

    emit statsChanged();
}

FTDayNumber ProgressStatsController::GetFirstWindowStart() const
{
    return MondayOf(FirstStudyDay > 0 ? FirstStudyDay : Today);
}

FTDayNumber ProgressStatsController::GetLatestWindowStart() const
{
    return std::max(GetFirstWindowStart(), MondayOf(Today) - (WindowWeeks - 1) * 7);
}

void ProgressStatsController::BuildDays()
{
    const FTDayNumber First = GetFirstWindowStart();
    const FTDayNumber Latest = GetLatestWindowStart();

    WindowStart = std::clamp(ChosenWindowStart.value_or(Latest), First, Latest);

    if (WindowStart == Latest)
    {
        ChosenWindowStart.reset();
    }

    const FTDayNumber WindowEnd = WindowStart + WindowWeeks * 7 - 1;

    std::unordered_map<FTDayNumber, FTDailyStats> ByDay;
    int BusiestDay = 1;
    std::vector<int> ReviewCounts;

    for (const FTDailyStats& Entry : History)
    {
        BusiestDay = std::max(BusiestDay, Entry.LearnedCount + Entry.ReviewedCount);

        if (Entry.ReviewedCount > 0)
        {
            ReviewCounts.push_back(Entry.ReviewedCount);
        }

        if (Entry.Day >= WindowStart && Entry.Day <= WindowEnd)
        {
            ByDay.emplace(Entry.Day, Entry);
        }
    }

    const int CurrentGoal = FTSettings::Get().GetIntensiveLearningRules().GetDailyGoal();

    int FullReviewDay = 1;

    if (!ReviewCounts.empty())
    {
        const auto Percentile = ReviewCounts.begin() + static_cast<std::ptrdiff_t>(ReviewCounts.size() * 9 / 10);
        std::nth_element(ReviewCounts.begin(), Percentile, ReviewCounts.end());
        FullReviewDay = std::max(*Percentile, 1);
    }

    Days.clear();
    WeekTotals.clear();

    int WeekLearned = 0;
    int WeekGoal = 0;

    for (FTDayNumber Day = WindowStart; Day <= WindowEnd; ++Day)
    {
        QVariantMap Entry;
        Entry[QStringLiteral("date")] = ToDate(Day);
        Entry[QStringLiteral("today")] = Day == Today;

        if (Day > Today)
        {
            Entry[QStringLiteral("kind")] = QStringLiteral("future");
        }
        else if (FirstStudyDay == 0 || Day < FirstStudyDay)
        {
            Entry[QStringLiteral("kind")] = Day == Today ? QStringLiteral("day") : QStringLiteral("before");
        }
        else
        {
            Entry[QStringLiteral("kind")] = QStringLiteral("day");
        }

        const auto Found = ByDay.find(Day);
        const int Words = Found != ByDay.end() ? Found->second.LearnedCount + Found->second.ReviewedCount : 0;
        const bool bStudied = Found != ByDay.end();

        Entry[QStringLiteral("learned")] = bStudied ? Found->second.LearnedCount : 0;
        Entry[QStringLiteral("reviewed")] = bStudied ? Found->second.ReviewedCount : 0;
        Entry[QStringLiteral("level")] = bStudied ? std::clamp((Words * LevelCount + BusiestDay - 1) / BusiestDay, 1, LevelCount) : 0;
        Entry[QStringLiteral("goalReached")] = bStudied && Found->second.GoalCount > 0
                                               && Found->second.LearnedCount >= Found->second.GoalCount;

        const int Learned = bStudied ? Found->second.LearnedCount : 0;
        const int Goal = bStudied && Found->second.GoalCount > 0 ? Found->second.GoalCount : CurrentGoal;

        Entry[QStringLiteral("goalProgress")] = Goal > 0 ? std::min(static_cast<double>(Learned) / Goal, 1.0) : 0.0;
        Entry[QStringLiteral("reviewShare")] = bStudied
            ? std::min(static_cast<double>(Found->second.ReviewedCount) / FullReviewDay, 1.0) : 0.0;

        Days.append(Entry);

        WeekLearned += Learned;
        WeekGoal += Goal;

        if ((Day - WindowStart) % 7 == 6)
        {
            QVariantMap Week;
            Week[QStringLiteral("learned")] = WeekLearned;
            Week[QStringLiteral("goal")] = WeekGoal;

            WeekTotals.append(Week);

            WeekLearned = 0;
            WeekGoal = 0;
        }
    }
}

int ProgressStatsController::GetStreakDays() const
{
    return StreakDays;
}

int ProgressStatsController::GetGoalsReached() const
{
    return GoalsReached;
}

int ProgressStatsController::GetStudySeconds() const
{
    return StudySeconds;
}

int ProgressStatsController::GetActiveVocabulary() const
{
    return ActiveVocabulary;
}

QVariantList ProgressStatsController::GetStageCounts() const
{
    return StageCounts;
}

int ProgressStatsController::GetRecallPercent() const
{
    return RecallPercent;
}

int ProgressStatsController::GetTargetRecallPercent() const
{
    return TargetRecallPercent;
}

QDate ProgressStatsController::GetWindowStart() const
{
    return ToDate(WindowStart);
}

QDate ProgressStatsController::GetFirstStudyDate() const
{
    return FirstStudyDay > 0 ? ToDate(FirstStudyDay) : QDate{};
}

QVariantList ProgressStatsController::GetDays() const
{
    return Days;
}

QVariantList ProgressStatsController::GetWeekTotals() const
{
    return WeekTotals;
}

bool ProgressStatsController::CanShowEarlier() const
{
    return WindowStart > GetFirstWindowStart();
}

bool ProgressStatsController::CanShowLater() const
{
    return WindowStart < GetLatestWindowStart();
}

int ProgressStatsController::GetWindowWeeks() const
{
    return WindowWeeks;
}

void ProgressStatsController::SetWindowWeeks(int Weeks)
{
    if (Weeks <= 0)
    {
        qCWarning(LogApp) << "Progress calendar refused a window of" << Weeks << "weeks";

        return;
    }

    if (Weeks == WindowWeeks)
    {
        return;
    }

    WindowWeeks = Weeks;
    ChosenWindowStart.reset();
    BuildDays();

    emit statsChanged();
}
