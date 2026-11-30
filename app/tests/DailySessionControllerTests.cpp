#include <catch2/catch_test_macros.hpp>

#include "AppWorkspaceMerger.h"
#include "DailySessionController.h"
#include "TestAppDatabase.h"

#include "core/FTSchema.h"

#include <QDate>
#include <QDateTime>
#include <QTemporaryDir>
#include <QTime>
#include <QVariantMap>

TEST_CASE("Today's learned count keeps words beyond the daily goal", "[daily]")
{
    FAppDatabaseGuard DatabaseGuard;
    FTCardRepository& Cards = AppDatabase::Get().GetCardRepository();
    Cards.SetActiveLanguages("fr", "en");

    DailySessionController Controller;
    REQUIRE(Controller.property("learnedToday").toInt() == 0);
    const int LearnedCount{Controller.GetDailyGoal() + 15};
    REQUIRE(Cards.RecordDailyProgress(GetTodayDayNumber(), LearnedCount, 0, Controller.GetDailyGoal()));
    Controller.refresh();

    CHECK(Controller.property("learnedToday").toInt() == LearnedCount);
    CHECK(Controller.GetWordsLeftForGoal() == 0);
}

TEST_CASE("Today's completed session count updates after merging another device", "[daily][merge]")
{
    FAppDatabaseGuard DatabaseGuard;
    AppDatabase& Local = AppDatabase::Get();
    FTCardRepository& LocalCards = Local.GetCardRepository();
    LocalCards.SetActiveLanguages("fr", "en");

    auto Remote = FTDatabase::OpenInMemory();
    REQUIRE(Remote.has_value());
    REQUIRE(MigrateSchema(*Remote));
    FTCardRepository RemoteCards{*Remote};
    RemoteCards.SetActiveLanguages("fr", "en");

    const FTDayNumber Today{GetTodayDayNumber()};
    DailySessionController Controller;
    QTemporaryDir Folder;
    REQUIRE(Folder.isValid());
    FTSettings Settings{Folder.filePath("settings.ini")};
    AppWorkspaceMerger Merger{Settings};
    REQUIRE(RemoteCards.RecordDailyProgress(Today - 1, 0, 8, 15, true));
    REQUIRE(RemoteCards.RecordDailyProgress(Today, 0, 10, 15));
    REQUIRE(Merger.Merge(Local.GetConnection(), *Remote).bSuccess);
    Controller.refresh();
    CHECK(Controller.GetReviewedToday() == 10);
    CHECK(Controller.property("completedSessionsToday").toInt() == 0);

    REQUIRE(RemoteCards.RecordDailyProgress(Today, 0, 0, 15, true));
    REQUIRE(Merger.Merge(Local.GetConnection(), *Remote).bSuccess);
    Controller.refresh();
    CHECK(Controller.property("completedSessionsToday").toInt() == 1);

    LocalCards.SetActiveLanguages("es", "en");
    REQUIRE(LocalCards.RecordDailyProgress(Today, 15, 0, 15, true));
    REQUIRE(Merger.Merge(Local.GetConnection(), *Remote).bSuccess);
    Controller.refresh();
    CHECK(Controller.property("completedSessionsToday").toInt() == 2);

    auto Legacy = FTDatabase::OpenInMemory();
    REQUIRE(Legacy.has_value());
    REQUIRE(MigrateSchema(*Legacy));
    FTCardRepository LegacyCards{*Legacy};
    LegacyCards.SetActiveLanguages("fr", "en");
    REQUIRE(LegacyCards.RecordDailyProgress(Today, 0, 12, 15));
    REQUIRE(Legacy->Execute("ALTER TABLE DailyStats DROP COLUMN CompletedSessions"));
    REQUIRE(Legacy->Execute("PRAGMA user_version = 40"));
    REQUIRE_FALSE(PrepareIncomingDatabase(*Legacy).has_value());
    REQUIRE(Merger.Merge(Local.GetConnection(), *Legacy).bSuccess);
    Controller.refresh();
    CHECK(Controller.property("completedSessionsToday").toInt() == 3);
}

#ifdef QT_DEBUG
TEST_CASE("The weekly timeline and daily progress share the two AM learning-day boundary", "[daily][learningday]")
{
    FAppDatabaseGuard DatabaseGuard;
    struct FDayOffsetGuard
    {
        int Saved{GetDebugDayOffset()};

        ~FDayOffsetGuard()
        {
            SetDebugDayOffset(Saved);
        }
    } DayOffsetGuard;

    const QDate Monday{2026, 11, 9};
    const FTDayNumber Sunday = DayNumberForMilliseconds(QDateTime{Monday.addDays(-1), QTime{12, 0}}.toMSecsSinceEpoch());
    FTCardRepository& Cards = AppDatabase::Get().GetCardRepository();
    Cards.SetActiveLanguages("fr", "en");
    REQUIRE(Cards.RecordDailyProgress(Sunday, 15, 3, 15));

    DailySessionController Controller;

    for (const QTime& Time : {QTime{0, 0}, QTime{0, 30}, QTime{1, 59}, QTime{2, 0}, QTime{2, 1}})
    {
        CAPTURE(Time.toString().toStdString());
        const FTDayNumber Day = DayNumberForMilliseconds(QDateTime{Monday, Time}.toMSecsSinceEpoch());
        SetDebugDayOffset(Day - DayNumberForMilliseconds(GetRawSystemTimeMilliseconds()));
        Controller.refresh();

        const bool bBeforeReset = Time < QTime{2, 0};
        CHECK(Controller.property("weekday").toInt() == (bBeforeReset ? Qt::Sunday : Qt::Monday));
        const QVariantList Progress = Controller.GetRecentProgress();
        REQUIRE(Progress.size() == 8);
        CHECK(Progress.back().toMap().value("learnedCount").toInt() == (bBeforeReset ? 15 : 0));
        CHECK(Progress.back().toMap().value("recorded").toBool() == bBeforeReset);
    }
}
#endif
