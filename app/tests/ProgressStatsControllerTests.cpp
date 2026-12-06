#include <catch2/catch_test_macros.hpp>

#include "ProgressStatsController.h"
#include "TestAppDatabase.h"

#include "core/FTSchema.h"

#include <QDate>
#include <QVariantMap>

namespace
{
    QDate MondayOf(const QDate& Date)
    {
        return Date.addDays(1 - Date.dayOfWeek());
    }
}

TEST_CASE("The progress calendar starts at the first week of study", "[progress]")
{
    FAppDatabaseGuard DatabaseGuard;
    FTCardRepository& Cards = AppDatabase::Get().GetCardRepository();
    Cards.SetActiveLanguages("fr", "en");

    const FTDayNumber Today{GetTodayDayNumber()};
    REQUIRE(Cards.RecordDailyProgress(Today - 10, 15, 0, 15, true, 600));
    REQUIRE(Cards.RecordDailyProgress(Today, 5, 20, 15, true, 300));

    ProgressStatsController Controller;
    Controller.refresh();

    const QDate FirstDay = QDate{1970, 1, 1}.addDays(Today - 10);

    CHECK(Controller.GetWindowStart() == MondayOf(FirstDay));
    CHECK(Controller.GetDays().size() == ProgressStatsController::DefaultWindowWeeks * 7);
    CHECK_FALSE(Controller.CanShowEarlier());
    CHECK_FALSE(Controller.CanShowLater());
    CHECK(Controller.GetStudySeconds() == 900);
    CHECK(Controller.GetGoalsReached() == 1);
    CHECK(Controller.GetStreakDays() == 1);

    const int FirstIndex = static_cast<int>(MondayOf(FirstDay).daysTo(FirstDay));
    const QVariantMap First = Controller.GetDays().at(FirstIndex).toMap();
    CHECK(First.value("kind").toString() == "day");
    CHECK(First.value("goalReached").toBool());
    CHECK(First.value("level").toInt() > 0);

    if (FirstIndex > 0)
    {
        CHECK(Controller.GetDays().at(0).toMap().value("kind").toString() == "before");
    }
}

TEST_CASE("The progress calendar steps back six months and stops at the first week", "[progress]")
{
    FAppDatabaseGuard DatabaseGuard;
    FTCardRepository& Cards = AppDatabase::Get().GetCardRepository();
    Cards.SetActiveLanguages("fr", "en");

    const FTDayNumber Today{GetTodayDayNumber()};
    REQUIRE(Cards.RecordDailyProgress(Today - 300, 3, 0, 15, true, 60));
    REQUIRE(Cards.RecordDailyProgress(Today, 3, 0, 15, true, 60));

    ProgressStatsController Controller;
    Controller.refresh();

    const QDate Latest = Controller.GetWindowStart();
    CHECK(Latest == MondayOf(QDate{1970, 1, 1}.addDays(Today)).addDays(-(ProgressStatsController::DefaultWindowWeeks - 1) * 7));
    CHECK(Controller.CanShowEarlier());
    CHECK_FALSE(Controller.CanShowLater());

    Controller.showEarlier();
    CHECK(Controller.GetWindowStart() == MondayOf(QDate{1970, 1, 1}.addDays(Today - 300)));
    CHECK_FALSE(Controller.CanShowEarlier());
    CHECK(Controller.CanShowLater());

    Controller.showLater();
    CHECK(Controller.GetWindowStart() == Latest);
}

TEST_CASE("Recall rate stays empty until something is reviewed", "[progress]")
{
    FAppDatabaseGuard DatabaseGuard;
    AppDatabase::Get().GetCardRepository().SetActiveLanguages("fr", "en");

    ProgressStatsController Controller;
    Controller.refresh();

    CHECK(Controller.GetRecallPercent() == -1);
    CHECK(Controller.GetActiveVocabulary() == 0);
}

TEST_CASE("A shorter progress calendar steps by its own length", "[progress]")
{
    FAppDatabaseGuard DatabaseGuard;
    FTCardRepository& Cards = AppDatabase::Get().GetCardRepository();
    Cards.SetActiveLanguages("fr", "en");

    const FTDayNumber Today{GetTodayDayNumber()};
    REQUIRE(Cards.RecordDailyProgress(Today - 300, 3, 0, 15, true, 60));
    REQUIRE(Cards.RecordDailyProgress(Today, 3, 0, 15, true, 60));

    ProgressStatsController Controller;
    Controller.refresh();
    Controller.setProperty("windowWeeks", 13);

    const QDate Latest = Controller.GetWindowStart();
    CHECK(Controller.GetDays().size() == 13 * 7);
    CHECK(Latest == MondayOf(QDate{1970, 1, 1}.addDays(Today)).addDays(-12 * 7));

    Controller.showEarlier();
    CHECK(Controller.GetWindowStart() == Latest.addDays(-13 * 7));
    CHECK(Controller.CanShowLater());

    Controller.setProperty("windowWeeks", 0);
    CHECK(Controller.GetWindowWeeks() == 13);
}
