#include "DecksController.h"

#include "AppCards.h"
#include "AppDatabase.h"
#include "AppDictionary.h"

#include "core/FTCard.h"
#include "core/FTDeckProgress.h"
#include "core/FTLog.h"
#include "core/FTSettings.h"

#include <QElapsedTimer>
#include <QVariantMap>

#include <algorithm>

namespace
{
    constexpr int64_t FirstExamDeckId{33};
}

DecksController::DecksController(QObject* Parent)
    : QObject(Parent)
{
    connect(&AppDictionary::Notifier(), &AppDictionaryNotifier::languagesChanged, this, &DecksController::refresh);
    connect(&AppDictionary::Notifier(), &AppDictionaryNotifier::dictionaryClosed, this, [this]()
    {
        bDeckDataLoaded = false;
    });

    refresh();
}

void DecksController::refresh()
{
    if (!AppDictionary::GetActive().IsReady() || !AppDatabase::Get().IsReady())
    {
        Decks.clear();
        DeckList.clear();
        Readings.clear();
        bDeckDataLoaded = false;
        bProgressLoaded = false;

        emit decksChanged();

        return;
    }

    // Deck progress matches every card against every deck, which startup cannot afford. Until a
    // screen reads the decks, only the cheap list is kept, enough for the tab and Discover checks.
    if (!bProgressLoaded)
    {
        if (!bDeckDataLoaded)
        {
            DeckList = AppDictionary::GetActive().GetRepository().ListDecks();
        }

        emit decksChanged();

        return;
    }

    QVariantList Updated = BuildDecks();

    if (Updated == Decks)
    {
        return;
    }

    Decks = std::move(Updated);

    emit decksChanged();
}

QVariantList DecksController::BuildDecks()
{
    QElapsedTimer Timer;
    Timer.start();

    LoadDeckData();

    const FTDeckProgressMatcher Matcher(AppCards::LoadCards(), AppDatabase::Get().GetCardRepository().ListKnownWords());
    const std::vector<FTDeckWord> NoReadings;

    QVariantList Updated;

    for (const FTDeck& Deck : DeckList)
    {
        const auto Found = Readings.find(Deck.Id);

        int NewCount = 0;
        int LearningCount = 0;
        int LearnedCount = 0;
        int UntriagedCount = 0;

        for (const FTDeckWordProgress& Progress : Matcher.Match(Found != Readings.end() ? Found->second : NoReadings))
        {
            if (Progress.bKnown || (Progress.Card && IsCompleted(*Progress.Card)))
            {
                ++LearnedCount;
            }
            else if (Progress.Card && !IsInPool(*Progress.Card))
            {
                ++LearningCount;
            }
            else
            {
                ++NewCount;
            }

            if (!Progress.bKnown && !Progress.Card)
            {
                ++UntriagedCount;
            }
        }

        QVariantMap Entry;
        Entry[QStringLiteral("id")] = static_cast<qint64>(Deck.Id);
        Entry[QStringLiteral("name")] = QString::fromStdString(Deck.Name);
        Entry[QStringLiteral("category")] = QString::fromStdString(Deck.Category);
        Entry[QStringLiteral("description")] = QString::fromStdString(Deck.Description);
        Entry[QStringLiteral("icon")] = Deck.Id >= FirstExamDeckId ? QStringLiteral("deck_exam")
                                                                   : QStringLiteral("deck_%1").arg(Deck.Id);
        Entry[QStringLiteral("wordCount")] = Deck.WordCount;
        Entry[QStringLiteral("newCount")] = NewCount;
        Entry[QStringLiteral("learningCount")] = LearningCount;
        Entry[QStringLiteral("learnedCount")] = LearnedCount;
        Entry[QStringLiteral("untriagedCount")] = UntriagedCount;

        Updated.append(Entry);
    }

    qCInfo(LogApp) << "Decks: the dictionary has" << Updated.size() << "decks, progress took" << Timer.elapsed() << "ms";

    return Updated;
}

void DecksController::LoadDeckData()
{
    if (bDeckDataLoaded)
    {
        return;
    }

    FTDictionaryRepository& Dictionary = AppDictionary::GetActive().GetRepository();

    DeckList = Dictionary.ListDecks();
    Readings = Dictionary.LoadDeckReadings();
    bDeckDataLoaded = true;

    qCDebug(LogApp) << "Decks: read" << static_cast<int>(DeckList.size()) << "decks from the"
                    << QString::fromStdString(AppDictionary::GetActive().GetTargetLanguage()) << "dictionary";
}

bool DecksController::IsAvailable() const
{
    return !DeckList.empty();
}

bool DecksController::HasCategories() const
{
    return std::any_of(DeckList.begin(), DeckList.end(), [](const FTDeck& Deck)
    {
        return !Deck.Category.empty();
    });
}

QString DecksController::GetDiscoverBlockedReason() const
{
    if (HasCategories())
    {
        return {};
    }

    const FTLanguageRules& Rules = FTSettings::Get().GetLanguageRules();
    const AppDictionary& Dictionary = AppDictionary::Get();

    if (Dictionary.IsOutdated(Rules.TargetLanguage, Rules.NativeLanguage)
        || Dictionary.IsInstalled(Rules.TargetLanguage, Rules.NativeLanguage))
    {
        return tr("Update the dictionary");
    }

    return tr("Install a dictionary first");
}

QVariantList DecksController::GetDecks()
{
    if (!bProgressLoaded && !DeckList.empty())
    {
        qCInfo(LogApp) << "Decks: first read, loading deck progress";

        Decks = BuildDecks();
        bProgressLoaded = true;
    }

    return Decks;
}
