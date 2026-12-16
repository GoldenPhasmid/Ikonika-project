#include <catch2/catch_test_macros.hpp>

#include "AppStudyClock.h"
#include "TestAppDatabase.h"

#include "core/FTCardRepository.h"
#include "core/FTSchema.h"

#include <QObject>

namespace
{
    struct FStudyClockGuard
    {
        FStudyClockGuard()
        {
            AppStudyClock::Get().ResetForTesting();
            AppStudyClock::Get().SetTimeSourceForTesting([this]() { return Now; });
        }

        ~FStudyClockGuard()
        {
            AppStudyClock::Get().ResetForTesting();
        }

        void Pass(qint64 Seconds)
        {
            Now += Seconds * 1000;
        }

        qint64 Now = 0;
    };

    int RecordedToday()
    {
        const FTDayNumber Today{GetTodayDayNumber()};
        const std::vector<FTDailyStats> Days = AppDatabase::Get().GetCardRepository().LoadDailyStats(Today, Today);

        return Days.empty() ? 0 : Days.front().StudySeconds;
    }
}

TEST_CASE("A gap between inputs counts only up to the idle limit", "[studyclock]")
{
    FAppDatabaseGuard DatabaseGuard;
    FStudyClockGuard Clock;
    AppStudyClock& Study = AppStudyClock::Get();
    QObject Session;
    int Key = 0;

    Study.SetActivity(&Key, &Session, 60);
    Clock.Pass(20);
    Study.MarkInput();
    CHECK(Study.GetStudyMilliseconds(&Session) == 20000);

    Clock.Pass(600);
    Study.MarkInput();
    CHECK(Study.GetStudyMilliseconds(&Session) == 80000);
}

TEST_CASE("Time in the background does not count", "[studyclock]")
{
    FAppDatabaseGuard DatabaseGuard;
    FStudyClockGuard Clock;
    AppStudyClock& Study = AppStudyClock::Get();
    QObject Session;
    int Key = 0;

    Study.SetActivity(&Key, &Session, 60);
    Clock.Pass(10);
    Study.SetForeground(false);
    Clock.Pass(600);
    Study.SetForeground(true);
    Clock.Pass(15);
    Study.MarkInput();

    CHECK(Study.GetStudyMilliseconds(&Session) == 25000);
}

TEST_CASE("Only the session on screen advances", "[studyclock]")
{
    FAppDatabaseGuard DatabaseGuard;
    FStudyClockGuard Clock;
    AppStudyClock& Study = AppStudyClock::Get();
    QObject Training;
    QObject Review;
    int Key = 0;

    Study.SetActivity(&Key, &Training, 60);
    Clock.Pass(30);
    Study.SetActivity(&Key, &Review, 60);
    Clock.Pass(40);
    Study.ClearActivity(&Key);
    Clock.Pass(50);

    CHECK(Study.GetStudyMilliseconds(&Training) == 30000);
    CHECK(Study.GetStudyMilliseconds(&Review) == 40000);
}

TEST_CASE("A stopwatch reads only the time since it started", "[studyclock]")
{
    FAppDatabaseGuard DatabaseGuard;
    FStudyClockGuard Clock;
    AppStudyClock& Study = AppStudyClock::Get();
    QObject Session;
    int Key = 0;

    Study.SetActivity(&Key, &Session, 60);
    Clock.Pass(30);
    Study.MarkInput();

    AppStudyStopwatch Stopwatch(&Session);
    CHECK(Stopwatch.GetElapsed() == 0);

    Stopwatch.Start();
    Clock.Pass(12);
    CHECK(Stopwatch.GetElapsed() == 12000);

    Stopwatch.Invalidate();
    CHECK_FALSE(Stopwatch.IsValid());
}

TEST_CASE("Study time is recorded for the day as it accrues", "[studyclock]")
{
    FAppDatabaseGuard DatabaseGuard;
    AppDatabase::Get().GetCardRepository().SetActiveLanguages("fr", "en");
    FStudyClockGuard Clock;
    AppStudyClock& Study = AppStudyClock::Get();
    int Key = 0;

    Clock.Pass(300);
    Study.MarkInput();
    CHECK(RecordedToday() == 0);

    Study.SetActivity(&Key, nullptr, 180);
    Clock.Pass(45);
    Study.MarkInput();
    CHECK(RecordedToday() == 0);

    Clock.Pass(400);
    Study.MarkInput();
    CHECK(RecordedToday() == 225);

    Clock.Pass(20);
    Study.ClearActivity(&Key);
    CHECK(RecordedToday() == 245);
}
