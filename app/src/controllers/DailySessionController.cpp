#include "DailySessionController.h"

#include "AppCards.h"
#include "AppDatabase.h"
#include "AppDictionary.h"
#include "AppReadSources.h"

#include "core/FCardSelectorBase.h"
#include "core/FTWordForms.h"
#include "core/FTCardStore.h"
#include "core/FTLog.h"
#include "core/FTRepetitionBatch.h"
#include "core/FTSchedule.h"
#include "core/FTScheduleManager.h"
#include "core/FTSchema.h"
#include "core/FTSettings.h"

#include <QCoreApplication>
#include <QPointer>
#include <QThread>
#include <QThreadPool>
#include <QVariantMap>
#include <QTimer>

#include <algorithm>
#include <random>
#include <unordered_map>

namespace
{
    constexpr int ReviewTimelineDays = 8;

    constexpr int RecentProgressDays = 8;
}

namespace
{
    QVariantMap MakeLadderEntry(const QString& Kind, int Stage, int Count)
    {
        QVariantMap Entry;
        Entry[QStringLiteral("kind")] = Kind;
        Entry[QStringLiteral("stage")] = Stage;
        Entry[QStringLiteral("count")] = Count;

        return Entry;
    }

    QVariantList BuildLadder(const std::vector<FTStageCount>& Counts)
    {
        const int LastStage = std::max(GetLastStage(), 1);

        int Pool = 0;
        int Learned = 0;
        std::vector<int> Boxes(static_cast<size_t>(LastStage), 0);

        for (const FTStageCount& Entry : Counts)
        {
            if (Entry.bCompleted)
            {
                Learned += Entry.Count;
            }
            else if (Entry.Stage <= 0)
            {
                Pool += Entry.Count;
            }
            else
            {
                // A box above the last one only exists after the box count was lowered in settings.
                // Those words are still owed reviews, so they count toward the last box.
                Boxes[static_cast<size_t>(std::min(Entry.Stage, LastStage) - 1)] += Entry.Count;
            }
        }

        QVariantList Result;
        Result.append(MakeLadderEntry(QStringLiteral("pool"), 0, Pool));

        for (size_t Box = 0; Box < Boxes.size(); ++Box)
        {
            Result.append(MakeLadderEntry(QStringLiteral("box"), static_cast<int>(Box) + 1, Boxes[Box]));
        }

        Result.append(MakeLadderEntry(QStringLiteral("learned"), LastStage + 1, Learned));

        return Result;
    }
}

DailySessionController::DailySessionController(QObject* Parent)
    : QObject(Parent)
{
    connect(&AppDictionary::Notifier(), &AppDictionaryNotifier::dictionaryClosed, this, [this]()
    {
        FormsCacheRevision.clear();
    });

    refresh();

    QTimer* DayTimer = new QTimer(this);
    connect(DayTimer, &QTimer::timeout, this, [this]()
    {
        if (LearningDate != QDate{1970, 1, 1}.addDays(GetTodayDayNumber()))
        {
            refresh();
        }
    });
    DayTimer->start(1000);
}

QDate DailySessionController::GetLearningDate() const
{
    return LearningDate;
}

int DailySessionController::GetWeekday() const
{
    return LearningDate.dayOfWeek();
}

void DailySessionController::refresh()
{
    const FTDayNumber Today = GetTodayDayNumber();
    LearningDate = QDate{1970, 1, 1}.addDays(Today);
    DueCount = 0;
    PoolCount = 0;
    LearnedToday = 0;
    ReviewedToday = 0;
    CompletedSessionsToday = 0;
    ReviewTimeline.clear();
    RecentProgress.clear();
    Ladder.clear();

    if (AppDatabase::Get().IsReady())
    {
        FTCardRepository& CardRepository = AppDatabase::Get().GetCardRepository();

        DueCount = FTScheduleManager(CardRepository).CountDueCardsForToday(Today);
        PoolCount = CardRepository.CountUnlearnedCards();
        CompletedSessionsToday = CardRepository.CountCompletedSessions(Today);

        const std::vector<FTDailyStats> TodayStats = CardRepository.LoadDailyStats(Today, Today);

        if (!TodayStats.empty())
        {
            LearnedToday = TodayStats.front().LearnedCount;
            ReviewedToday = TodayStats.front().ReviewedCount;
        }

        std::unordered_map<int, int> DueByDay;

        for (const FTDueCountForDay& Entry :
            CardRepository.CountDueCardsByDay(Today + 1, Today + ReviewTimelineDays - 1))
        {
            DueByDay[static_cast<int>(Entry.Day)] = Entry.Count;
        }

        for (int Offset = 0; Offset < ReviewTimelineDays; ++Offset)
        {
            QVariantMap Entry;
            Entry[QStringLiteral("daysFromToday")] = Offset;

            // Today counts everything owed, overdue included, which is why it is asked for
            // separately rather than read off the exact-day count everything after it uses.
            if (Offset == 0)
            {
                Entry[QStringLiteral("count")] = DueCount;
            }
            else
            {
                const auto Found = DueByDay.find(static_cast<int>(Today) + Offset);

                Entry[QStringLiteral("count")] = Found != DueByDay.end() ? Found->second : 0;
            }

            ReviewTimeline.append(Entry);
        }

        std::unordered_map<int, FTDailyStats> StatsByDay;

        for (const FTDailyStats& Stats :
            CardRepository.LoadDailyStats(Today - RecentProgressDays + 1, Today))
        {
            StatsByDay[static_cast<int>(Stats.Day)] = Stats;
        }

        for (int Offset = RecentProgressDays - 1; Offset >= 0; --Offset)
        {
            QVariantMap Entry;
            Entry[QStringLiteral("daysAgo")] = Offset;

            const auto Found = StatsByDay.find(static_cast<int>(Today) - Offset);
            const bool bRecorded = Found != StatsByDay.end();

            double Review = 0.0;
            double Learn = 0.0;

            if (bRecorded)
            {
                const FTDailyStats& Stats = Found->second;
                const int Owed = Stats.ReviewedCount + Stats.DueCount;
                const int Goal = Stats.GoalCount > 0 ? Stats.GoalCount : GetDailyGoal();

                // A day with nothing owed counts as a finished review.
                Review = Owed > 0 ? static_cast<double>(Stats.ReviewedCount) / Owed : 1.0;
                Learn = Goal > 0 ? std::min(static_cast<double>(Stats.LearnedCount) / Goal, 1.0) : 0.0;
            }

            Entry[QStringLiteral("recorded")] = bRecorded;
            Entry[QStringLiteral("review")] = Review;
            Entry[QStringLiteral("learn")] = Learn;
            Entry[QStringLiteral("learnedCount")] = bRecorded ? Found->second.LearnedCount : 0;

            RecentProgress.append(Entry);
        }

        Ladder = BuildLadder(CardRepository.CountCardsByStage());
    }

    emit countsChanged();
}

QStringList DailySessionController::collectSessionCards() const
{
    QStringList Result;

    if (!AppDatabase::Get().IsReady())
    {
        return Result;
    }

    const std::vector<FTCardHandle> Picked = PickTrainingCards(AppCards::LoadDailyPool(), static_cast<size_t>(std::max(GetTrainingWordCount(), 0)));

    for (const FTCardHandle& Word : Picked)
    {
        Result.append(QString::fromStdString(Word->Id));
    }

    qCDebug(LogSession) << "Training picks" << Result.size() << "cards from the pool";

    return Result;
}

int DailySessionController::shortfall() const
{
    return std::max(GetTrainingWordCount() - static_cast<int>(collectSessionCards().size()), 0);
}

QString DailySessionController::formsTrainingId(const QString& Training) const
{
    const FTLanguageRules& Languages = FTSettings::Get().GetLanguageRules();

    if (!SupportsFormsTraining(Training.toStdString(), Languages.TargetLanguage))
    {
        return {};
    }

    return QString::fromStdString(
        MakeFormsTrainingId(Training.toStdString(), Languages.TargetLanguage, Languages.NativeLanguage));
}

QString DailySessionController::wordTrainingId(const QString& Kind, const QString& Headword, const QString& Tense) const
{
    for (const std::string& Training : ListFormsTrainings())
    {
        const std::vector<std::string> Kinds = ListFormsTrainingKinds(Training);

        if (std::find(Kinds.begin(), Kinds.end(), Kind.toStdString()) == Kinds.end())
        {
            continue;
        }

        const QString TrainingId = formsTrainingId(QString::fromStdString(Training));

        return QString::fromStdString(
            MakeWordTrainingId(TrainingId.toStdString(), Headword.toStdString(), Tense.toStdString()));
    }

    return {};
}

QStringList DailySessionController::collectWordCards(const QString& Kind, const QString& Headword,
                                                     const QString& Tense) const
{
    const std::string CardId = AppCards::PrepareWordFormsCard(Kind.toStdString(), Headword.toStdString(),
                                                              Tense.toStdString());

    if (CardId.empty())
    {
        return {};
    }

    return {QString::fromStdString(CardId)};
}

int DailySessionController::formsTrainingSize(const QString& TrainingId) const
{
    return GetFormsTrainingSize(GetFormsTraining(TrainingId.toStdString()));
}

void DailySessionController::DropStaleFormsCache() const
{
    const std::string Revision = AppDatabase::Get().GetDataRevision();

    if (Revision == FormsCacheRevision)
    {
        return;
    }

    const FTLanguageRules& Languages = FTSettings::Get().GetLanguageRules();
    const std::string Scope = Languages.TargetLanguage + "|" + Languages.NativeLanguage;

    if (FormsCacheRevision.empty() || Scope != FormsCacheScope)
    {
        FormsWordCounts.clear();
        FormsTenses.clear();
    }

    FormsCacheRevision = Revision;
    FormsCacheScope = Scope;
    FormsFresh.clear();
    FormsTensesFresh.clear();
    FormsPending.clear();
    ++FormsSerial;
}

namespace
{
    QVariantList BuildTenseEntries(const std::vector<FTenseOffer>& Offers, int PresentCount, int Wanted)
    {
        QVariantList Result;

        for (const FTenseOffer& Offer : Offers)
        {
            const bool bFromTriage = Offer.Tense == FormsTensePresent;
            const int Count = bFromTriage ? PresentCount
                                          : static_cast<int>(Offer.WaitingCardIds.size() + Offer.ReadyCards.size());

            QVariantMap Entry;
            Entry[QStringLiteral("key")] = QString::fromStdString(Offer.Tense);
            Entry[QStringLiteral("label")] = QString::fromStdString(Offer.Label);
            Entry[QStringLiteral("count")] = Count;
            Entry[QStringLiteral("wanted")] = Wanted;
            Entry[QStringLiteral("fromTriage")] = bFromTriage;
            Entry[QStringLiteral("enabled")] = Count >= Wanted;

            QVariantMap GroupCounts;

            for (const auto& [Group, GroupCount] : Offer.GroupCounts)
            {
                GroupCounts[QString::fromStdString(Group)] = GroupCount;
            }

            Entry[QStringLiteral("groupCounts")] = GroupCounts;

            Result.append(Entry);
        }

        return Result;
    }

    QVariantList ExcludeVerbGroups(QVariantList Entries)
    {
        const std::vector<std::string> Excluded = FTSettings::Get().GetExcludedVerbGroups();

        if (Excluded.empty())
        {
            return Entries;
        }

        for (QVariant& Value : Entries)
        {
            QVariantMap Entry = Value.toMap();
            const QVariantMap GroupCounts = Entry.value(QStringLiteral("groupCounts")).toMap();

            int Count = Entry.value(QStringLiteral("count")).toInt();

            for (const std::string& Group : Excluded)
            {
                Count -= GroupCounts.value(QString::fromStdString(Group)).toInt();
            }

            Count = std::max(Count, 0);

            Entry[QStringLiteral("count")] = Count;
            Entry[QStringLiteral("enabled")] = Count >= Entry.value(QStringLiteral("wanted")).toInt();

            Value = Entry;
        }

        return Entries;
    }

    std::vector<FTCard> DropExcludedVerbs(std::vector<FTCard> Cards)
    {
        Cards.erase(std::remove_if(Cards.begin(), Cards.end(), [](const FTCard& Card)
        {
            return AppCards::IsVerbGroupExcluded(Card);
        }), Cards.end());

        return Cards;
    }
}

int DailySessionController::formsWordCount(const QString& TrainingId) const
{
    if (!AppDatabase::Get().IsReady() || !IsFormsTrainingId(TrainingId.toStdString()))
    {
        return 0;
    }

    DropStaleFormsCache();

    const std::string Id = TrainingId.toStdString();
    const auto Cached = FormsWordCounts.find(Id);

    if (Cached != FormsWordCounts.end() && FormsFresh.count(Id) != 0)
    {
        return Cached->second;
    }

    const int LastKnown = Cached != FormsWordCounts.end() ? Cached->second : PendingFormsWordCount;

    if (FormsPending.count(Id) != 0)
    {
        return LastKnown;
    }

    const std::string Training = GetFormsTraining(Id);
    const std::optional<FReadSourcesRequest> Request = AppReadSources::Capture();

    if (!Request.has_value())
    {
        const int Count = static_cast<int>(
            AppCards::LoadWaitingFormsCards(AppDatabase::Get().GetCardRepository(), Training).size()
            + AppCards::ListFormsCandidates(Training).size());

        FormsWordCounts[Id] = Count;
        FormsFresh.insert(Id);

        return Count;
    }

    FormsPending.insert(Id);

    qCInfo(LogSession) << "Forms training" << QString::fromStdString(Id) << "counting its words in the background";

    const quint64 Serial = FormsSerial;
    const QPointer<DailySessionController> Self{const_cast<DailySessionController*>(this)};

    QThreadPool::globalInstance()->start([Request = *Request, Training, Id, Serial, Self]()
    {
        int Count = PendingFormsWordCount;
        std::optional<QVariantList> Tenses;

        const std::unique_ptr<AppReadSources> Sources = AppReadSources::Open(Request);

        if (Sources != nullptr)
        {
            const AppCards::FFormsCountSources Read{&Sources->GetDictionary(), &Sources->GetCards(),
                                                    Request.TargetLanguage};

            Count = AppCards::CountFormsWords(Training, Read);

            if (Training == FormsTrainingConjugation)
            {
                Tenses = BuildTenseEntries(AppCards::ListTenseOffers(Read), Count, GetFormsTrainingSize(Training));
            }
        }

        QMetaObject::invokeMethod(QCoreApplication::instance(),
                                  [Self, Id, Count, Tenses, Serial]()
                                  {
                                      if (Self != nullptr)
                                      {
                                          Self->FinishFormsCount(Id, Count, Tenses, Serial);
                                      }
                                  },
                                  Qt::QueuedConnection);
    });

    return LastKnown;
}

void DailySessionController::FinishFormsCount(const std::string& Id, int Count,
                                              const std::optional<QVariantList>& Tenses, quint64 Serial)
{
    if (Serial != FormsSerial)
    {
        return;
    }

    FormsPending.erase(Id);

    if (Count < 0)
    {
        qCWarning(LogSession) << "Forms training" << QString::fromStdString(Id)
                              << "could not count its words in the background";
    }

    if (Count >= 0 || FormsWordCounts.count(Id) == 0)
    {
        FormsWordCounts[Id] = std::max(Count, 0);
    }

    FormsFresh.insert(Id);

    if (Tenses.has_value())
    {
        FormsTenses[Id] = *Tenses;
        FormsTensesFresh.insert(Id);
    }

    emit formsCountsChanged();
}

bool DailySessionController::AreFormsCountsPending() const
{
    return !FormsPending.empty();
}

void DailySessionController::WaitForFormsCounts()
{
    while (!FormsPending.empty())
    {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        QThread::msleep(1);
    }
}

bool DailySessionController::canStartFormsTraining(const QString& TrainingId) const
{
    const QVariantList Tenses = LoadTenseEntries(TrainingId);

    if (Tenses.isEmpty())
    {
        return formsWordCount(TrainingId) >= formsTrainingSize(TrainingId);
    }

    return std::any_of(Tenses.begin(), Tenses.end(), [](const QVariant& Tense)
    {
        return Tense.toMap().value(QStringLiteral("enabled")).toBool();
    });
}

QStringList DailySessionController::collectFormsCards(const QString& TrainingId) const
{
    QStringList Result;

    if (!AppDatabase::Get().IsReady() || !IsFormsTrainingId(TrainingId.toStdString()))
    {
        return Result;
    }

    const std::string Training = GetFormsTraining(TrainingId.toStdString());
    const int Wanted = formsTrainingSize(TrainingId);

    std::vector<FTCardHandle> Waiting = AppCards::LoadWaitingFormsCards(AppDatabase::Get().GetCardRepository(), Training);

    Waiting.erase(std::remove_if(Waiting.begin(), Waiting.end(), [](const FTCardHandle& Card)
    {
        return AppCards::IsVerbGroupExcluded(*Card);
    }), Waiting.end());

    for (const FTCardHandle& Card : TakeFormsSession(Training, Waiting))
    {
        Result.append(QString::fromStdString(Card->Id));
    }

    std::vector<FTCard> Candidates = DropExcludedVerbs(AppCards::ListFormsCandidates(Training));

    if (Result.size() + static_cast<int>(Candidates.size()) < Wanted)
    {
        return {};
    }

    std::mt19937 Generator{MakeRandomSeed()};
    std::shuffle(Candidates.begin(), Candidates.end(), Generator);

    AppCards::PrioritizeIrregularVerbs(Candidates);

    Candidates.resize(static_cast<size_t>(Wanted - Result.size()));

    if (!Candidates.empty() && !AppDatabase::Get().GetCardRepository().AddFormsCards(Candidates))
    {
        qCWarning(LogApp) << "Could not add forms cards for" << TrainingId;

        return {};
    }

    for (const FTCard& Card : Candidates)
    {
        Result.append(QString::fromStdString(Card.Id));
    }

    qCInfo(LogApp) << "Forms training" << TrainingId << "takes" << Result.size() << "words," << Candidates.size()
                   << "of them new";

    return Result;
}

QVariantList DailySessionController::formsTenses(const QString& TrainingId) const
{
    return ExcludeVerbGroups(LoadTenseEntries(TrainingId));
}

QVariantList DailySessionController::LoadTenseEntries(const QString& TrainingId) const
{
    QVariantList Result;

    if (GetFormsTraining(TrainingId.toStdString()) != FormsTrainingConjugation)
    {
        return Result;
    }

    DropStaleFormsCache();

    const std::string Id = TrainingId.toStdString();
    const auto Cached = FormsTenses.find(Id);

    if (Cached != FormsTenses.end() && FormsTensesFresh.count(Id) != 0)
    {
        return Cached->second;
    }

    if (AppReadSources::Capture().has_value())
    {
        formsWordCount(TrainingId);

        return Cached != FormsTenses.end() ? Cached->second : Result;
    }

    Result = BuildTenseEntries(AppCards::ListTenseOffers(), formsWordCount(TrainingId), formsTrainingSize(TrainingId));

    FormsTenses[Id] = Result;
    FormsTensesFresh.insert(Id);

    return Result;
}

QStringList DailySessionController::collectTenseCards(const QString& TrainingId, const QString& Tense) const
{
    QStringList Result;

    const int Wanted = formsTrainingSize(TrainingId);

    FTCardRepository& CardRepository = AppDatabase::Get().GetCardRepository();

    for (const FTenseOffer& Offer : AppCards::ListTenseOffers())
    {
        if (Offer.Tense != Tense.toStdString())
        {
            continue;
        }

        std::vector<std::string> Waiting;

        for (const std::string& CardId : Offer.WaitingCardIds)
        {
            const std::optional<FTCardHandle> Card = CardRepository.LoadFormsCard(CardId);

            if (!Card.has_value() || !AppCards::IsVerbGroupExcluded(**Card))
            {
                Waiting.push_back(CardId);
            }
        }

        std::vector<FTCard> Ready = DropExcludedVerbs(Offer.ReadyCards);

        if (static_cast<int>(Waiting.size() + Ready.size()) < Wanted)
        {
            continue;
        }

        for (const std::string& CardId : Waiting)
        {
            if (Result.size() < Wanted)
            {
                Result.append(QString::fromStdString(CardId));
            }
        }

        AppCards::PrioritizeIrregularVerbs(Ready);

        std::vector<FTCard> Created;

        for (const FTCard& Card : Ready)
        {
            if (Result.size() + static_cast<int>(Created.size()) < Wanted)
            {
                Created.push_back(Card);
            }
        }

        if (Created.empty())
        {
            continue;
        }

        if (!CardRepository.AddFormsCards(Created))
        {
            qCWarning(LogApp) << "Could not add" << Tense << "forms cards";

            return {};
        }

        for (const FTCard& Card : Created)
        {
            Result.append(QString::fromStdString(Card.Id));
        }
    }

    return Result;
}

QVariantList DailySessionController::verbGroups() const
{
    QVariantList Result;

    const std::vector<std::string> Excluded = FTSettings::Get().GetExcludedVerbGroups();

    for (const FTVerbGroup& Group : ListVerbGroups(FTSettings::Get().GetLanguageRules().TargetLanguage))
    {
        QVariantMap Entry;
        Entry[QStringLiteral("key")] = QString::fromStdString(Group.Name);
        Entry[QStringLiteral("label")] = Group.Ending.empty() ? tr("Irregular")
                                                              : QStringLiteral("-") + QString::fromStdString(Group.Ending);
        Entry[QStringLiteral("selected")] = std::find(Excluded.begin(), Excluded.end(), Group.Name) == Excluded.end();

        Result.append(Entry);
    }

    return Result;
}

void DailySessionController::setVerbGroupSelected(const QString& Group, bool bSelected)
{
    const std::string Name = Group.toStdString();
    const std::vector<FTVerbGroup> Groups = ListVerbGroups(FTSettings::Get().GetLanguageRules().TargetLanguage);

    std::vector<std::string> Excluded = FTSettings::Get().GetExcludedVerbGroups();
    const auto Found = std::find(Excluded.begin(), Excluded.end(), Name);

    if (bSelected == (Found == Excluded.end()))
    {
        return;
    }

    if (bSelected)
    {
        Excluded.erase(Found);
    }
    else if (Excluded.size() + 1 >= Groups.size())
    {
        qCInfo(LogSession) << "Verb group" << Group << "stays selected: it is the last one";

        return;
    }
    else
    {
        Excluded.push_back(Name);
    }

    FTSettings::Get().SetExcludedVerbGroups(Excluded);

    qCInfo(LogSession) << "Verb group" << Group << (bSelected ? "selected" : "deselected")
                       << "for conjugation training";

    emit formsCountsChanged();
}

int DailySessionController::GetDueCount() const
{
    return DueCount;
}

int DailySessionController::GetNewWordCount() const
{
    return std::min(PoolCount, GetTrainingWordCount());
}

int DailySessionController::GetPoolCount() const
{
    return PoolCount;
}

int DailySessionController::GetWantedFromTriage() const
{
    return std::max(GetTrainingWordCount() - PoolCount, 0);
}

int DailySessionController::GetDailyGoal() const
{
    return FTSettings::Get().GetIntensiveLearningRules().GetDailyGoal();
}

int DailySessionController::GetWordsLeftForGoal() const
{
    return std::max(GetDailyGoal() - LearnedToday, 0);
}

int DailySessionController::GetLearnedToday() const
{
    return LearnedToday;
}

int DailySessionController::GetReviewedToday() const
{
    return ReviewedToday;
}

int DailySessionController::GetCompletedSessionsToday() const
{
    return CompletedSessionsToday;
}

int DailySessionController::GetTrainingWordCount() const
{
    return FTSettings::Get().GetIntensiveLearningRules().TrainingWordCount;
}

int DailySessionController::GetTotalCount() const
{
    return DueCount + GetNewWordCount();
}

QVariantList DailySessionController::GetReviewTimeline() const
{
    return ReviewTimeline;
}

QVariantList DailySessionController::GetRecentProgress() const
{
    return RecentProgress;
}

QVariantList DailySessionController::GetLadder() const
{
    return Ladder;
}
