#include "SentenceTilesController.h"

#include "core/FCardSelectorBase.h"
#include "core/FTLog.h"
#include "core/FTSentenceCards.h"
#include "core/FTSettings.h"

#include <QJsonArray>

#include <algorithm>
#include <numeric>
#include <random>

namespace
{
    QJsonArray IndicesToJson(const std::vector<int>& Indices)
    {
        QJsonArray Result;

        for (const int Index : Indices)
        {
            Result.append(Index);
        }

        return Result;
    }

    QJsonArray WordsToJson(const std::vector<std::string>& Words)
    {
        QJsonArray Result;

        for (const std::string& Word : Words)
        {
            Result.append(QString::fromStdString(Word));
        }

        return Result;
    }

    std::vector<std::string> WordsFromJson(const QJsonArray& Json)
    {
        std::vector<std::string> Result;
        Result.reserve(static_cast<size_t>(Json.size()));

        for (const QJsonValue& Value : Json)
        {
            Result.push_back(Value.toString().toStdString());
        }

        return Result;
    }

    QString FoldedWord(const std::string& Word)
    {
        return QString::fromStdString(Word).toCaseFolded();
    }

    std::vector<int> IndicesFromJson(const QJsonArray& Json)
    {
        std::vector<int> Result;
        Result.reserve(static_cast<size_t>(Json.size()));

        for (const QJsonValue& Value : Json)
        {
            Result.push_back(Value.toInt(-1));
        }

        return Result;
    }
}

SentenceTilesController::SentenceTilesController(QObject* Parent)
    : ExerciseControllerBase(Parent)
{
}

void SentenceTilesController::SetSentenceSource(FSentenceSource InSentenceSource)
{
    SentenceSource = std::move(InSentenceSource);
}

void SentenceTilesController::SetTypingAllowed(bool bAllowed)
{
    bTypingAllowed = bAllowed;
}

void SentenceTilesController::SetBuildsTranslation(bool bBuilds)
{
    bBuildsTranslation = bBuilds;
}

void SentenceTilesController::SetShowsSource(bool bShows)
{
    bShowsSource = bShows;
}

void SentenceTilesController::SetSwapsWhenSilent(bool bSwaps)
{
    bSwapsWhenSilent = bSwaps;
}

bool SentenceTilesController::IsBuildingTranslation() const
{
    return bSilent ? !bBuildsTranslation : bBuildsTranslation;
}

bool SentenceTilesController::IsShowingSource() const
{
    return bShowsSource || bSilent;
}

QString SentenceTilesController::GetSourceText() const
{
    if (!IsShowingSource())
    {
        return {};
    }

    return IsBuildingTranslation() ? GetAnswer() : GetPrompt();
}

void SentenceTilesController::CheckSound()
{
    if (!bSwapsWhenSilent)
    {
        return;
    }

    const bool bWasSilent = bSilent;
    const bool bWasTypingAllowed = IsTypingAllowed();

    bSilent = !IsSoundOn();

    if (bSilent != bWasSilent)
    {
        const char* Source = !IsShowingSource() ? "from the spoken sentence"
                           : IsBuildingTranslation() ? "from the written sentence" : "from the written translation";

        qCInfo(LogSession) << "Sentence stage:" << (bSilent ? "sound is off," : "sound is on,") << "builds the"
                           << (IsBuildingTranslation() ? "translation" : "sentence") << Source;
    }

    if (IsTypingAllowed() != bWasTypingAllowed)
    {
        emit typingChanged();
    }
}

bool SentenceTilesController::HasDistractors() const
{
    return IsBuildingTranslation() || IsShowingSource();
}

bool SentenceTilesController::SpeakingGivesAnswerAway() const
{
    return IsShowingSource() && !IsBuildingTranslation() && !bAnswered;
}

QString SentenceTilesController::GetTileSentence() const
{
    return IsBuildingTranslation() ? GetPrompt() : GetAnswer();
}

bool SentenceTilesController::IsTypingAllowed() const
{
    return bTypingAllowed && !IsBuildingTranslation();
}

bool SentenceTilesController::IsTyping() const
{
    return IsTypingAllowed() && GetSessionRules().bSentenceTyping;
}

void SentenceTilesController::SetTyping(bool bTyping)
{
    if (!IsTypingAllowed() || IsTyping() == bTyping)
    {
        return;
    }

    qCInfo(LogSession) << "Sentence stage:" << (bTyping ? "typing whole sentences" : "building sentences from tiles");

    GetSessionSettings()->SetSentenceTyping(bTyping);
}

void SentenceTilesController::ApplySessionSettings()
{
    emit typingChanged();
}

void SentenceTilesController::submitTyped(const QString& Given)
{
    if (!Session.has_value() || bAnswered || Session->IsFinished() || Given.trimmed().isEmpty())
    {
        return;
    }

    const bool bCorrect = IsCorrectGrade(CompareSentence(Given.toStdString(), GetAnswer().toStdString(),
                                                         GetComparisonRules()));

    Reveal(bCorrect, Given.trimmed());
}

FTTreeSentence SentenceTilesController::GetCurrentSentence() const
{
    const FTCard* Current = GetCurrentCard();

    if (Current == nullptr || !SentenceSource)
    {
        return {};
    }

    return SentenceSource(*Current);
}

void SentenceTilesController::startSession()
{
    restart();
}

void SentenceTilesController::InitializeSession()
{
    ExerciseControllerBase::InitializeSession();

    CheckSound();

    LastTranslation.clear();

    BuildTiles(PickDistractors());

    if (!IsShowingSource())
    {
        replay();
    }
}

QJsonObject SentenceTilesController::SaveExtraState() const
{
    QJsonObject Json;
    Json["tileOrder"] = IndicesToJson(TileOrder);
    Json["placed"] = IndicesToJson(Placed);
    Json["lastTranslation"] = LastTranslation;
    Json["distractors"] = WordsToJson(Distractors);
    Json["silent"] = bSilent;

    return Json;
}

void SentenceTilesController::RestoreExtraState(const QJsonObject& Json)
{
    LastTranslation = Json["lastTranslation"].toString();
    bSilent = bSwapsWhenSilent && Json["silent"].toBool();

    BuildTiles(HasDistractors() ? WordsFromJson(Json["distractors"].toArray()) : std::vector<std::string>{});

    const std::vector<int> SavedOrder = IndicesFromJson(Json["tileOrder"].toArray());

    if (!std::is_permutation(SavedOrder.begin(), SavedOrder.end(), TileOrder.begin(), TileOrder.end()))
    {
        return;
    }

    TileOrder = SavedOrder;

    for (const int TileIndex : IndicesFromJson(Json["placed"].toArray()))
    {
        const bool bValid = TileIndex >= 0 && TileIndex < static_cast<int>(TileOrder.size())
            && std::find(Placed.begin(), Placed.end(), TileIndex) == Placed.end();

        if (bValid)
        {
            Placed.push_back(TileIndex);
        }
    }
}

void SentenceTilesController::replay()
{
    if (SpeakingGivesAnswerAway())
    {
        qCInfo(LogSpeech) << "Sentence tiles: replay skipped, the spoken sentence is the answer";

        return;
    }

    Speak(GetAnswer());
}

void SentenceTilesController::speakSlowly()
{
    if (SpeakingGivesAnswerAway())
    {
        qCInfo(LogSpeech) << "Sentence tiles: slow speech skipped, the spoken sentence is the answer";

        return;
    }

    ExerciseControllerBase::speakSlowly();
}

QString SentenceTilesController::GetLastTranslation() const
{
    return LastTranslation;
}

std::vector<std::string> SentenceTilesController::PickDistractors() const
{
    if (!HasDistractors() || !Session.has_value() || IsFinished())
    {
        return {};
    }

    const bool bNativeTiles = IsBuildingTranslation();

    std::vector<QString> Taken;

    for (const std::string& Word : SplitSentenceWords(GetTileSentence().toStdString()))
    {
        Taken.push_back(FoldedWord(Word));
    }

    std::vector<std::string> Pool;
    const int CurrentIndex = Session->GetCurrentCardIndex();
    const int CardCount = static_cast<int>(Session->GetCards().size());

    for (int Index = 0; Index < CardCount; ++Index)
    {
        if (Index == CurrentIndex)
        {
            continue;
        }

        const std::string Other = bNativeTiles ? Session->GetAnswerFor(Index)
                                               : Session->GetCards()[static_cast<size_t>(Index)]->TargetWord;

        for (const std::string& Word : SplitSentenceWords(Other))
        {
            const QString Folded = FoldedWord(Word);

            if (std::find(Taken.begin(), Taken.end(), Folded) == Taken.end())
            {
                Taken.push_back(Folded);
                Pool.push_back(Word);
            }
        }
    }

    std::mt19937 Generator{MakeRandomSeed()};
    std::shuffle(Pool.begin(), Pool.end(), Generator);
    Pool.resize(std::min(Pool.size(), static_cast<size_t>(DistractorCount)));

    return Pool;
}

bool SentenceTilesController::IsPlacedAnswerCorrect() const
{
    std::vector<QString> PlacedWords;

    for (const int TileIndex : Placed)
    {
        PlacedWords.push_back(FoldedWord(Words[static_cast<size_t>(TileOrder[static_cast<size_t>(TileIndex)])]));
    }

    std::vector<QString> AnswerWords;

    for (size_t Index = 0; Index < AnswerWordCount; ++Index)
    {
        AnswerWords.push_back(FoldedWord(Words[Index]));
    }

    if (IsBuildingTranslation())
    {
        return std::is_permutation(PlacedWords.begin(), PlacedWords.end(), AnswerWords.begin(), AnswerWords.end());
    }

    return PlacedWords == AnswerWords;
}

void SentenceTilesController::BuildTiles(const std::vector<std::string>& InDistractors)
{
    Words.clear();
    Distractors.clear();
    TileOrder.clear();
    Placed.clear();
    AnswerWordCount = 0;

    const FTCard* Current = GetCurrentCard();

    if (Current == nullptr || IsFinished())
    {
        return;
    }

    if (IsBuildingTranslation())
    {
        Words = SplitSentenceWords(GetPrompt().toStdString());
    }
    else
    {
        Words = SplitSentenceWords(SentenceSource ? GetCurrentSentence().Text : Current->TargetWord);
    }

    AnswerWordCount = Words.size();
    Distractors = InDistractors;
    Words.insert(Words.end(), Distractors.begin(), Distractors.end());

    TileOrder.resize(Words.size());
    std::iota(TileOrder.begin(), TileOrder.end(), 0);

    const bool bCanDiffer = std::adjacent_find(Words.begin(), Words.end(),
                                               std::not_equal_to<>()) != Words.end();

    std::mt19937 Generator{MakeRandomSeed()};

    do
    {
        std::shuffle(TileOrder.begin(), TileOrder.end(), Generator);
    }
    while (bCanDiffer && std::is_sorted(TileOrder.begin(), TileOrder.end()));

    const QStringList StoreShot = qEnvironmentVariable("IKONIKA_STORE_SHOT_SENTENCE").split(QLatin1Char(':'));
    const int PlacedCount = StoreShot.size() > 1 ? std::min(StoreShot[1].toInt(), static_cast<int>(AnswerWordCount) - 1) : 0;

    for (int Word = 0; Word < PlacedCount; ++Word)
    {
        const auto Tile = std::find(TileOrder.begin(), TileOrder.end(), Word);
        Placed.push_back(static_cast<int>(Tile - TileOrder.begin()));
    }

    if (PlacedCount > 0)
    {
        qCInfo(LogSession) << "Store shot: placed the first" << PlacedCount << "of" << AnswerWordCount << "tiles";
    }
}

QString SentenceTilesController::GetPrompt() const
{
    if (SentenceSource)
    {
        return QString::fromStdString(GetCurrentSentence().Translation);
    }

    return Session.has_value() ? QString::fromStdString(Session->GetAnswer()) : QString();
}

QString SentenceTilesController::GetAnswer() const
{
    if (SentenceSource)
    {
        return QString::fromStdString(GetCurrentSentence().Text);
    }

    return Session.has_value() ? QString::fromStdString(Session->GetPrompt()) : QString();
}

bool SentenceTilesController::ShowsTargetLanguage() const
{
    return false;
}

QStringList SentenceTilesController::GetTiles() const
{
    QStringList Result;

    for (const int WordIndex : TileOrder)
    {
        Result.push_back(QString::fromStdString(Words[static_cast<size_t>(WordIndex)]));
    }

    return Result;
}

QVariantList SentenceTilesController::GetPlaced() const
{
    QVariantList Result;

    for (const int TileIndex : Placed)
    {
        Result.push_back(TileIndex);
    }

    return Result;
}

void SentenceTilesController::placeTile(int TileIndex)
{
    if (std::find(Placed.begin(), Placed.end(), TileIndex) != Placed.end())
    {
        return;
    }

    insertTile(TileIndex, static_cast<int>(Placed.size()));
}

void SentenceTilesController::insertTile(int TileIndex, int Position)
{
    if (!Session.has_value() || bAnswered || Session->IsFinished())
    {
        return;
    }

    if (TileIndex < 0 || TileIndex >= static_cast<int>(TileOrder.size()))
    {
        return;
    }

    const auto Found = std::find(Placed.begin(), Placed.end(), TileIndex);

    if (Found != Placed.end())
    {
        Placed.erase(Found);
    }
    else if (Placed.size() >= AnswerWordCount)
    {
        return;
    }

    const int Clamped = std::clamp(Position, 0, static_cast<int>(Placed.size()));
    Placed.insert(Placed.begin() + Clamped, TileIndex);

    emit stateChanged();
}

bool SentenceTilesController::CanSubmit() const
{
    return Session.has_value() && !bAnswered && !Session->IsFinished() && AnswerWordCount > 0
        && Placed.size() == AnswerWordCount;
}

void SentenceTilesController::submit()
{
    if (!CanSubmit())
    {
        return;
    }

    QStringList Given;

    for (const int PlacedIndex : Placed)
    {
        Given.push_back(QString::fromStdString(Words[static_cast<size_t>(TileOrder[static_cast<size_t>(PlacedIndex)])]));
    }

    Reveal(IsPlacedAnswerCorrect(), Given.join(QLatin1Char(' ')));
}

void SentenceTilesController::removeTile(int TileIndex)
{
    if (!Session.has_value() || bAnswered)
    {
        return;
    }

    const auto Found = std::find(Placed.begin(), Placed.end(), TileIndex);

    if (Found == Placed.end())
    {
        return;
    }

    Placed.erase(Found);

    emit stateChanged();
}

void SentenceTilesController::skip()
{
    if (!Session.has_value() || bAnswered || Session->IsFinished())
    {
        return;
    }

    qCDebug(LogSession) << metaObject()->className() << "answer: skipped (don't remember)";

    Reveal(false, QString());
}

void SentenceTilesController::Reveal(bool bCorrect, const QString& Given)
{
    LastCardIndex = Session->GetCurrentCardIndex();
    LastGivenAnswer = Given;
    LastRevealedAnswer = GetAnswer();
    LastTranslation = GetPrompt();

    RecordAnswer(bCorrect);

    qCDebug(LogSession) << metaObject()->className() << "answer:" << (bCorrect ? "correct" : "wrong")
                        << "- given" << LastGivenAnswer << ", expected" << LastRevealedAnswer;

    if (IsShowingSource())
    {
        SpeakAutomatically(LastRevealedAnswer);
    }

    emit stateChanged();
}

void SentenceTilesController::advance()
{
    if (!Session.has_value() || !bAnswered)
    {
        return;
    }

    Session->Advance();
    bAnswered = false;

    LogIfSessionFinished();

    BuildTiles(PickDistractors());

    if (!IsShowingSource())
    {
        replay();
    }

    emit stateChanged();
}
