#include <catch2/catch_test_macros.hpp>

#include "core/FTCardRepository.h"
#include "core/FTDatabase.h"
#include "core/FTJournal.h"
#include "core/FTSchema.h"
#include "core/FTStudyStats.h"

#include <memory>
#include <optional>
#include <string>
#include <vector>

namespace
{
    struct Fixture
    {
        Fixture()
        {
            std::optional<FTDatabase> Opened = FTDatabase::OpenInMemory();
            REQUIRE(Opened.has_value());

            Target = std::make_unique<FTDatabase>(std::move(*Opened));
            REQUIRE(MigrateSchema(*Target));

            Repository = std::make_unique<FTCardRepository>(*Target, [this]() { return FakeNow; });
            Repository->SetActiveLanguages("fr", "en");
        }

        std::string AddCard(const std::string& TargetWord)
        {
            FTCard Card;
            Card.TargetWord = TargetWord;
            Card.Translation = TargetWord + " translation";

            const std::optional<std::string> CardId = Repository->AddCard(Card);
            REQUIRE(CardId.has_value());
            REQUIRE(Repository->RecordProgressEvent(*CardId, JournalLearned, 0, 90));

            return *CardId;
        }

        std::unique_ptr<FTDatabase> Target;
        std::unique_ptr<FTCardRepository> Repository;

        int64_t FakeNow = 1000;
    };

    FTDailyStats MakeDay(FTDayNumber Day, int Learned, int Goal = 15, int Seconds = 0)
    {
        FTDailyStats Entry;
        Entry.Day = Day;
        Entry.LearnedCount = Learned;
        Entry.ReviewedCount = 10;
        Entry.GoalCount = Goal;
        Entry.StudySeconds = Seconds;

        return Entry;
    }
}

TEST_CASE("Study time adds up across the sessions of a day", "[repository][stats]")
{
    Fixture Test;

    REQUIRE(Test.Repository->RecordDailyProgress(100, 5, 0, 15, true, 600));
    REQUIRE(Test.Repository->RecordDailyProgress(100, 0, 10, 15, true, 300));

    const std::vector<FTDailyStats> Stats = Test.Repository->LoadDailyStats(100, 100);

    REQUIRE(Stats.size() == 1);
    CHECK(Stats[0].StudySeconds == 900);
}

TEST_CASE("A day with study time and no words still counts as studied", "[repository][stats]")
{
    Fixture Test;

    REQUIRE(Test.Repository->RecordDailyProgress(100, 0, 0, 15, false, 120));

    const std::vector<FTDailyStats> Stats = Test.Repository->LoadDailyStats(100, 100);

    REQUIRE(Stats.size() == 1);
    CHECK(Stats[0].StudySeconds == 120);
}

TEST_CASE("A session left open records no more than the session limit", "[repository][stats]")
{
    Fixture Test;

    REQUIRE(Test.Repository->RecordDailyProgress(100, 5, 0, 15, true, MaximumSessionSeconds * 4));

    const std::vector<FTDailyStats> Stats = Test.Repository->LoadDailyStats(100, 100);

    REQUIRE(Stats.size() == 1);
    CHECK(Stats[0].StudySeconds == MaximumSessionSeconds);
}

TEST_CASE("The streak runs back from today over days in a row", "[stats]")
{
    const std::vector<FTDailyStats> Days{MakeDay(90, 3), MakeDay(97, 3), MakeDay(98, 3), MakeDay(99, 3),
                                         MakeDay(100, 3)};

    CHECK(SummariseStudy(Days, 100).StreakDays == 4);
}

TEST_CASE("The streak still counts up to yesterday while today has no study yet", "[stats]")
{
    const std::vector<FTDailyStats> Days{MakeDay(98, 3), MakeDay(99, 3)};

    CHECK(SummariseStudy(Days, 100).StreakDays == 2);
}

TEST_CASE("A missed day ends the streak", "[stats]")
{
    const std::vector<FTDailyStats> Days{MakeDay(96, 3), MakeDay(97, 3), MakeDay(98, 3)};

    CHECK(SummariseStudy(Days, 100).StreakDays == 0);
}

TEST_CASE("Goals reached counts days that met their own goal", "[stats]")
{
    const std::vector<FTDailyStats> Days{MakeDay(97, 15, 15), MakeDay(98, 20, 25), MakeDay(99, 30, 25),
                                         MakeDay(100, 40, 0)};

    const FTStudySummary Summary = SummariseStudy(Days, 100);

    CHECK(Summary.GoalsReached == 2);
}

TEST_CASE("The summary adds up study time and names the first day", "[stats]")
{
    const std::vector<FTDailyStats> Days{MakeDay(80, 3, 15, 600), MakeDay(99, 3, 15, 1200)};

    const FTStudySummary Summary = SummariseStudy(Days, 100);

    CHECK(Summary.StudySeconds == 1800);
    CHECK(Summary.FirstStudyDay == 80);
}

TEST_CASE("No study leaves an empty summary", "[stats]")
{
    const FTStudySummary Summary = SummariseStudy({}, 100);

    CHECK(Summary.StreakDays == 0);
    CHECK(Summary.GoalsReached == 0);
    CHECK(Summary.StudySeconds == 0);
    CHECK(Summary.FirstStudyDay == 0);
}

TEST_CASE("Recall counts only reviews of the language pair inside the range", "[repository][stats]")
{
    Fixture Test;

    const std::string Chien = Test.AddCard("chien");
    const std::string Chat = Test.AddCard("chat");

    REQUIRE(Test.Repository->RecordProgressEvent(Chien, JournalReviewed, 1, 95));
    REQUIRE(Test.Repository->RecordProgressEvent(Chat, JournalReviewed, 0, 96));
    REQUIRE(Test.Repository->RecordProgressEvent(Chien, JournalReviewed, 1, 99));
    REQUIRE(Test.Repository->RecordProgressEvent(Chat, JournalReviewed, 1, 60));

    Test.Repository->SetActiveLanguages("es", "en");
    const std::string Perro = Test.AddCard("perro");
    REQUIRE(Test.Repository->RecordProgressEvent(Perro, JournalReviewed, 0, 97));

    Test.Repository->SetActiveLanguages("fr", "en");
    const FTRecallCount Recall = Test.Repository->CountRecall(71, 100);

    CHECK(Recall.Reviewed == 3);
    CHECK(Recall.Remembered == 2);
}
